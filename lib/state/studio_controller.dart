import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../protocol/fota_flasher.dart';
import '../protocol/fota_package.dart';
import '../protocol/native_transport.dart';
import '../protocol/peq_engine.dart';
import '../protocol/race_protocol.dart';
import '../protocol/yfy_controller.dart';

class SlotEqRecord {
  final String name;
  final String tp1Code;
  final List<EqBand> bands;

  const SlotEqRecord({
    required this.name,
    required this.tp1Code,
    required this.bands,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'tp1Code': tp1Code,
        'bands': bands.map((b) => b.toJson()).toList(),
      };
}

class StudioEqPresetItem {
  final String id;
  final String name;
  final String subtitle;
  final bool isCustom;
  final EqPreset? builtIn;
  final List<EqBand>? customBands;

  const StudioEqPresetItem({
    required this.id,
    required this.name,
    required this.subtitle,
    this.isCustom = false,
    this.builtIn,
    this.customBands,
  });
}

class StudioController extends ChangeNotifier {
  // Platform & Bluetooth scan state
  String platformName = 'android';
  bool supportsSpp = true;
  bool supportsBle = true;
  bool isScanning = false;
  bool isConnecting = false;
  String preferredTransport = 'auto'; // "auto" | "spp" | "ble"
  final List<DiscoveredEarbud> discoveredDevices = [];
  StreamSubscription<Map<dynamic, dynamic>>? _nativeEventSub;

  // Active RACE / YFY / PEQ session
  RaceClient? race;
  YfyController? yfy;
  PeqController? peq;
  EarbudDeviceInfo? deviceInfo;
  YfySettings? settings;
  int? chimeVolumeLevel;
  int? a2dpNormalMs;
  int? a2dpGameMs;
  int? activeHardwareEqGroup;

  StreamSubscription<BatterySnapshot>? _batSub;
  StreamSubscription<AncMode>? _ancSub;
  StreamSubscription<PacketLogEntry>? _logSub;
  StreamSubscription<String>? _discSub;

  final List<PacketLogEntry> packetLogs = [];
  String? statusBanner;
  bool statusIsError = false;
  Timer? _bannerTimer;

  // 10-Band Parametric EQ state
  List<EqBand> eqBands = createBandsFromPreset(curatedEqPresets.first);
  String activePresetId = curatedEqPresets.first.id;
  final Set<String> _deletedPresetIds = {};
  final List<StudioEqPresetItem> _customPresets = [];
  int _customPresetCounter = 0;

  // PEQ 退出自动回滚快照：未点击“永久写入双耳 DSP”前，退出软件自动恢复到试听前 EQ
  List<EqBand>? _eqSnapshotBeforePreview;
  bool _hasUncommittedEqPreview = false;

  // 耳机控制页（图七）待提交修改：仅在有修改时显示右上角“确定”按钮
  final Map<int, int> _pendingSettings = {};
  AncMode? _pendingAncMode;
  HeadTrackingMode? _pendingSpatialMode;

  bool get hasPendingControls =>
      _pendingSettings.isNotEmpty ||
      _pendingAncMode != null ||
      _pendingSpatialMode != null;

  /// 根据已连接耳机芯片自动识别是否支持真实空间音频（陀螺仪头部追踪）
  bool get supportsSpatialAudio {
    final info = deviceInfo;
    if (info == null) return false;
    final chip = info.chipName.toUpperCase();
    // 1563E / 1562E 无硬件陀螺仪，隐藏空间音频与头部动作功能
    if (chip.contains('1563E') || (chip.contains('1562E') && !chip.contains('1562AE'))) {
      return false;
    }
    return true;
  }

  /// 是否支持头部动作接听/拒接来电（依赖陀螺仪）
  bool get supportsHeadGestures => supportsSpatialAudio;

  /// 当前固件是否返回一拖二开关字节（Setting 36，需要设置包长度 > 36）
  bool get supportsEmpMultipoint {
    final info = deviceInfo;
    if (info != null && info.chipName.toUpperCase().contains('1563E')) {
      return false;
    }
    return (settings?.raw.length ?? 0) > YfySettingId.empMultipoint;
  }

  /// 1563E 原厂不支持对话感知，仅对其他机型（如 1571AM 等）显示
  bool get supportsConversationAwareness {
    final info = deviceInfo;
    if (info == null) return false;
    final chip = info.chipName.toUpperCase();
    if (chip.contains('1563E')) return false;
    return (settings?.raw.length ?? 0) > YfySettingId.conversationAwareness;
  }

  // 硬件槽位记录（槽1~槽4 写入了哪种 EQ 及 TP1 码），随自定义预设一起持久化
  final Map<int, SlotEqRecord> _slotRecords = {};
  String? pendingJumpPresetId;

  File _storeFile() {
    try {
      final androidFiles = Directory('/data/user/0/com.tigerpods.studio/files');
      if (androidFiles.existsSync()) {
        return File('${androidFiles.path}/flycc_pro_store_v1.json');
      }
    } catch (_) {}
    return File('${Directory.systemTemp.path}/flycc_pro_store_v1.json');
  }

  Future<void> _saveLocalStore() async {
    try {
      final payload = {
        'customPresetCounter': _customPresetCounter,
        'deletedPresetIds': _deletedPresetIds.toList(),
        'customPresets': _customPresets
            .map((p) => {
                  'id': p.id,
                  'name': p.name,
                  'subtitle': p.subtitle,
                  'tp1Code': encodeEqShareCode(p.customBands ?? eqBands, name: p.name),
                })
            .toList(),
        'slotRecords': _slotRecords.map(
          (k, v) => MapEntry(k.toString(), {
            'name': v.name,
            'tp1Code': v.tp1Code,
          }),
        ),
      };
      await _storeFile().writeAsString(jsonEncode(payload), flush: true);
    } catch (_) {}
  }

  Future<void> loadLocalStore() async {
    try {
      final file = _storeFile();
      if (!await file.exists()) return;
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) return;

      _customPresetCounter = (raw['customPresetCounter'] as num?)?.toInt() ?? 0;

      _deletedPresetIds.clear();
      final del = raw['deletedPresetIds'];
      if (del is List) {
        for (final item in del) {
          if (item is String) _deletedPresetIds.add(item);
        }
      }

      _customPresets.clear();
      final cps = raw['customPresets'];
      if (cps is List) {
        for (final item in cps) {
          if (item is Map) {
            final tp1 = item['tp1Code']?.toString();
            if (tp1 != null && tp1.isNotEmpty) {
              try {
                final parsed = decodeEqShareCode(tp1);
                _customPresets.add(StudioEqPresetItem(
                  id: item['id']?.toString() ?? 'custom_${_customPresets.length}',
                  name: item['name']?.toString() ?? parsed.name,
                  subtitle: item['subtitle']?.toString() ?? '导入的自定义 10 段 PEQ 预设',
                  isCustom: true,
                  customBands: List<EqBand>.from(parsed.bands),
                ));
              } catch (_) {}
            }
          }
        }
      }

      _slotRecords.clear();
      final slotsRaw = raw['slotRecords'];
      if (slotsRaw is Map) {
        slotsRaw.forEach((k, v) {
          final slot = int.tryParse(k.toString());
          if (slot != null && v is Map) {
            final tp1 = v['tp1Code']?.toString();
            if (tp1 != null && tp1.isNotEmpty) {
              try {
                final parsed = decodeEqShareCode(tp1);
                _slotRecords[slot] = SlotEqRecord(
                  name: v['name']?.toString() ?? '其他',
                  tp1Code: tp1,
                  bands: List<EqBand>.from(parsed.bands),
                );
              } catch (_) {}
            }
          }
        });
      }
      notifyListeners();
    } catch (_) {}
  }

  bool _bandsMatch(List<EqBand> a, List<EqBand> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if ((a[i].freq - b[i].freq).abs() > 2.0) return false;
      if ((a[i].gain - b[i].gain).abs() > 0.15) return false;
      if ((a[i].q - b[i].q).abs() > 0.05) return false;
      if (a[i].enabled != b[i].enabled) return false;
    }
    return true;
  }

  StudioEqPresetItem? matchPresetForBands(List<EqBand> bands) {
    for (final p in visiblePresets) {
      final pBands = p.builtIn != null ? createBandsFromPreset(p.builtIn!) : p.customBands;
      if (pBands != null && _bandsMatch(bands, pBands)) {
        return p;
      }
    }
    return null;
  }

  SlotEqRecord? getSlotRecord(int slot) => _slotRecords[slot];

  StudioEqPresetItem? getSlotMatchedPreset(int slot) {
    final rec = _slotRecords[slot];
    if (rec == null) return null;
    return matchPresetForBands(rec.bands);
  }

  String getSlotDisplayLabel(int slot) {
    final rec = _slotRecords[slot];
    if (rec == null) return '未记录';
    final matched = matchPresetForBands(rec.bands);
    return matched != null ? matched.name : '其他';
  }

  String getSlotTp1Code(int slot) {
    final rec = _slotRecords[slot];
    if (rec == null) return encodeEqShareCode(eqBands, name: '槽位$slot');
    return rec.tp1Code;
  }

  void requestJumpToPreset(String presetId) {
    pendingJumpPresetId = presetId;
    notifyListeners();
  }

  Future<void> switchHardwareEqSlot(int slot) async {
    targetFlashSlot = slot;
    final rec = _slotRecords[slot];
    if (rec == null) {
      showMessage('槽位 #$slot 暂无本地记录，写入一次预设后可快捷切换');
      notifyListeners();
      return;
    }
    eqBands = List<EqBand>.from(rec.bands);
    final matched = matchPresetForBands(rec.bands);
    activePresetId = matched?.id ?? 'custom';
    notifyListeners();

    if (peq != null && isConnected) {
      try {
        final ok = await peq!.applyRealtime(eqBands);
        showMessage(
          ok
              ? '已切换至槽位 #$slot（${matched?.name ?? "其他"}）'
              : '槽位 #$slot 切换失败：耳机拒绝实时 EQ 帧',
          error: !ok,
        );
      } catch (e) {
        showMessage('切换槽位失败: $e', error: true);
      }
    } else {
      showMessage('已选中槽位 #$slot（${matched?.name ?? "其他"}）');
    }
  }

  List<StudioEqPresetItem> get visiblePresets {
    final list = <StudioEqPresetItem>[];
    for (final p in curatedEqPresets) {
      if (!_deletedPresetIds.contains(p.id)) {
        list.add(StudioEqPresetItem(
          id: p.id,
          name: p.name,
          subtitle: p.subtitle,
          builtIn: p,
        ));
      }
    }
    list.addAll(_customPresets);
    return list;
  }

  String nextCustomPresetName() {
    return '自定义预设${_customPresetCounter + 1}';
  }
  int selectedBandIndex = 0;
  int targetFlashSlot = 1; // 1..4
  bool liveRealtimePreview = true;
  bool isSavingEqSlot = false;
  Timer? _realtimeDebounce;

  // Custom OTA Firmware & Flash Dumper state
  String? primaryFwName;
  Uint8List? primaryFwBytes;
  FotaPackageInfo? primaryFwInfo;

  String? secondaryFwName;
  Uint8List? secondaryFwBytes;
  FotaPackageInfo? secondaryFwInfo;

  bool developerCustomOverride = false;
  bool singleUnitMode = false;
  bool isFlashing = false;
  FotaFlashProgress? flashProgress;
  Future<void> Function()? pendingCommitFn;
  CancellationToken? _flashCancel;

  // Official FlyCC OTA base-package state
  bool isCheckingOfficialOta = false;
  bool isDownloadingOfficialOta = false;
  double officialDownloadProgress = 0.0;
  OfficialOtaCheckResult? officialOtaResult;

  // Flash Dumper state
  bool isDumping = false;
  bool dumpPartnerBud = false;
  DumpProgress? dumpProgress;
  Uint8List? lastDumpBytes;
  String? lastDumpFilename;
  CancellationToken? _dumpCancel;

  StudioController() {
    _initPlatform();
  }

  bool get isConnected => race != null && race!.transport.connected && settings != null;

  double get currentHeadroomDb => computeHeadroomDb(eqBands);

  Future<void> _initPlatform() async {
    final info = await NativeBridge.getPlatformInfo();
    platformName = (info['platform'] ?? 'android').toString();
    supportsSpp = info['supportsSpp'] == true;
    supportsBle = info['supportsBle'] == true;
    if (!supportsSpp && supportsBle) {
      preferredTransport = 'ble';
    }

    _nativeEventSub = NativeBridge.events.listen((ev) {
      if (ev['type'] == 'deviceFound') {
        final dev = DiscoveredEarbud.fromMap(ev);
        final idx = discoveredDevices.indexWhere((d) => d.id == dev.id && d.transport == dev.transport);
        if (idx >= 0) {
          discoveredDevices[idx] = dev;
        } else {
          discoveredDevices.add(dev);
        }
        discoveredDevices.sort((a, b) {
          if (a.hasAirohaUuid != b.hasAirohaUuid) return a.hasAirohaUuid ? -1 : 1;
          if (a.bonded != b.bonded) return a.bonded ? -1 : 1;
          return b.rssi.compareTo(a.rssi);
        });
        notifyListeners();
      }
    });
    notifyListeners();
  }

  void showMessage(
    String msg, {
    bool error = false,
    Duration duration = const Duration(seconds: 2),
  }) {
    _bannerTimer?.cancel();
    statusBanner = msg;
    statusIsError = error;
    notifyListeners();

    _bannerTimer = Timer(duration, () {
      clearBanner();
    });
  }

  void clearBanner() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    if (statusBanner == null) return;
    statusBanner = null;
    notifyListeners();
  }

  void setPreferredTransport(String transport) {
    if (preferredTransport == transport) return;
    preferredTransport = transport;
    notifyListeners();
  }

  Future<void> refreshPairedAndScan() async {
    try {
      final granted = await NativeBridge.requestPermissions();
      if (!granted) {
        showMessage('请授予蓝牙与附近设备权限后再扫描耳机', error: true);
        return;
      }
      discoveredDevices.clear();
      final paired = await NativeBridge.getPairedDevices();
      discoveredDevices.addAll(paired);
      isScanning = true;
      notifyListeners();

      await NativeBridge.startScan(mode: preferredTransport == 'auto' ? 'all' : preferredTransport);
      Future.delayed(const Duration(seconds: 8), () {
        if (isScanning) {
          stopScan();
        }
      });
    } catch (e) {
      isScanning = false;
      showMessage('扫描蓝牙设备出错: $e', error: true);
    }
  }

  Future<void> stopScan() async {
    isScanning = false;
    await NativeBridge.stopScan();
    notifyListeners();
  }

  Future<void> connectRealDevice(DiscoveredEarbud earbud) async {
    if (isConnecting) return;
    await stopScan();
    isConnecting = true;
    clearBanner();
    notifyListeners();

    try {
      final mode = preferredTransport == 'auto' ? earbud.transport : preferredTransport;
      final transport = await NativeBridge.connect(
        id: earbud.id,
        transport: mode.isEmpty ? 'auto' : mode,
      );
      await _attachTransport(transport);
      showMessage('已连接 ${deviceInfo?.modelDisplayName ?? earbud.name} (${transport.kind.toUpperCase()})');
    } catch (e) {
      showMessage('$e', error: true);
    } finally {
      isConnecting = false;
      notifyListeners();
    }
  }

  Future<void> _attachTransport(ByteTransport transport) async {
    await disconnect(silent: true);
    final client = RaceClient(transport);
    final yfyCtrl = YfyController(client);
    final peqCtrl = PeqController(client);

    _logSub = client.onLog.listen((entry) {
      packetLogs.insert(0, entry);
      if (packetLogs.length > 250) {
        packetLogs.removeRange(250, packetLogs.length);
      }
      notifyListeners();
    });

    _discSub = transport.onDisconnect.listen((reason) {
      showMessage('蓝牙连接已断开: $reason', error: true);
      disconnect(silent: true);
    });

    final state = await yfyCtrl.handshakeAndReadAll();
    race = client;
    yfy = yfyCtrl;
    peq = peqCtrl;
    deviceInfo = state.info;
    settings = state.settings;

    _batSub = yfyCtrl.onBatteryPush.listen((bat) {
      if (deviceInfo != null) {
        deviceInfo = EarbudDeviceInfo(
          chipName: deviceInfo!.chipName,
          projectCode: deviceInfo!.projectCode,
          modelDisplayName: deviceInfo!.modelDisplayName,
          firmwareVersion: deviceInfo!.firmwareVersion,
          sdkVersion: deviceInfo!.sdkVersion,
          buildInfo: deviceInfo!.buildInfo,
          bluetoothName: deviceInfo!.bluetoothName,
          modelNumber: deviceInfo!.modelNumber,
          serialMain: deviceInfo!.serialMain,
          serialLeft: deviceInfo!.serialLeft,
          serialRight: deviceInfo!.serialRight,
          fotaCompany: deviceInfo!.fotaCompany,
          fotaModule: deviceInfo!.fotaModule,
          agentSide: deviceInfo!.agentSide,
          peer: deviceInfo!.peer,
          appleModeEnabled: deviceInfo!.appleModeEnabled,
          battery: bat,
        );
        notifyListeners();
      }
    });

    _ancSub = yfyCtrl.onAncModePush.listen((mode) async {
      final refreshed = await yfyCtrl.readSettings();
      if (refreshed != null) {
        settings = refreshed;
        notifyListeners();
      }
    });

    // Load optional NVKEY Pro settings (chime volume 0xE084, A2DP latency 0xE440, active EQ group)
    chimeVolumeLevel = await yfyCtrl.readChimeVolumeLevel();
    final lat = await yfyCtrl.readA2dpLatency();
    a2dpNormalMs = lat?.normalMs;
    a2dpGameMs = lat?.gameMs;
    activeHardwareEqGroup = await peqCtrl.getHardwareGroupIndex();
    notifyListeners();
  }

  Future<void> disconnect({bool silent = false}) async {
    _realtimeDebounce?.cancel();
    await _batSub?.cancel();
    await _ancSub?.cancel();
    await _logSub?.cancel();
    await _discSub?.cancel();
    _batSub = null;
    _ancSub = null;
    _logSub = null;
    _discSub = null;

    await yfy?.dispose();
    await race?.close();
    yfy = null;
    peq = null;
    race = null;
    deviceInfo = null;
    settings = null;
    chimeVolumeLevel = null;
    a2dpNormalMs = null;
    a2dpGameMs = null;
    activeHardwareEqGroup = null;
    pendingCommitFn = null;
    _pendingSettings.clear();
    _pendingAncMode = null;
    _pendingSpatialMode = null;
    _eqSnapshotBeforePreview = null;
    _hasUncommittedEqPreview = false;
    if (!silent) {
      showMessage('已断开耳机连接');
    } else {
      notifyListeners();
    }
  }

  Future<void> refreshDeviceState() async {
    if (yfy == null) return;
    try {
      final state = await yfy!.handshakeAndReadAll();
      deviceInfo = state.info;
      settings = state.settings;
      chimeVolumeLevel = await yfy!.readChimeVolumeLevel();
      final lat = await yfy!.readA2dpLatency();
      a2dpNormalMs = lat?.normalMs;
      a2dpGameMs = lat?.gameMs;
      activeHardwareEqGroup = await peq?.getHardwareGroupIndex();
      notifyListeners();
    } catch (e) {
      showMessage('刷新设备状态失败: $e', error: true);
    }
  }

  // ---------------------------------------------------------------------------
  // FlyCC Controls & Settings mutations
  // ---------------------------------------------------------------------------

  YfySettings _withOptimisticSetting(YfySettings s, int settingId, int value) {
    final raw = Uint8List.fromList(s.raw);
    if (settingId < raw.length) {
      raw[settingId] = value & 0xFF;
    }

    bool conversationAwareness = s.conversationAwareness;
    bool adaptiveAnc = s.adaptiveAnc;
    bool vividTransparency = s.vividTransparency;
    bool windNoiseReduction = s.windNoiseReduction;
    int windSensitivity = s.windSensitivity;
    int ancScene = s.ancScene;
    bool empEnabled = s.empEnabled;
    EmpSwitchMode empMode = s.empMode;
    bool gameMode = s.gameMode;
    int pressL = s.pressL;
    int pressR = s.pressR;
    int doubleTapL = s.doubleTapL;
    int doubleTapR = s.doubleTapR;
    int tripleTapL = s.tripleTapL;
    int tripleTapR = s.tripleTapR;
    int pressSensitivityL = s.pressSensitivityL;
    int pressSensitivityR = s.pressSensitivityR;
    bool inEarDetection = s.inEarDetection;
    int inEarSensitivityL = s.inEarSensitivityL;
    int inEarSensitivityR = s.inEarSensitivityR;
    bool touchWhileWorn = s.touchWhileWorn;
    bool headGestures = s.headGestures;
    bool caseChime = s.caseChime;
    bool heySiri = s.heySiri;

    switch (settingId) {
      case YfySettingId.conversationAwareness:
        conversationAwareness = value == 1;
        break;
      case YfySettingId.adaptiveAnc:
        adaptiveAnc = value == 1;
        break;
      case YfySettingId.vividTransparency:
        vividTransparency = value == 1;
        break;
      case YfySettingId.windNoise:
        windNoiseReduction = value == 1;
        break;
      case YfySettingId.windNoiseSensitivity:
        windSensitivity = value;
        break;
      case YfySettingId.ancFilter:
        ancScene = value;
        break;
      case YfySettingId.empMultipoint:
        empEnabled = value == 1;
        break;
      case YfySettingId.empMode:
        empMode = value == 1 ? EmpSwitchMode.normal : EmpSwitchMode.smart;
        break;
      case YfySettingId.gameMode:
        gameMode = value == 1;
        break;
      case YfySettingId.pressSensorL:
        pressL = value;
        break;
      case YfySettingId.pressSensorR:
        pressR = value;
        break;
      case YfySettingId.doubleTapL:
        doubleTapL = value;
        break;
      case YfySettingId.doubleTapR:
        doubleTapR = value;
        break;
      case YfySettingId.tripleTapL:
        tripleTapL = value;
        break;
      case YfySettingId.tripleTapR:
        tripleTapR = value;
        break;
      case YfySettingId.pressSensitivityL:
        pressSensitivityL = value;
        break;
      case YfySettingId.pressSensitivityR:
        pressSensitivityR = value;
        break;
      case YfySettingId.inEarDetection:
        inEarDetection = value == 1;
        break;
      case YfySettingId.inEarSensitivityL:
        inEarSensitivityL = value;
        break;
      case YfySettingId.inEarSensitivityR:
        inEarSensitivityR = value;
        break;
      case YfySettingId.touchWhileWorn:
        touchWhileWorn = value == 1;
        break;
      case YfySettingId.headGestures:
        headGestures = value != 0;
        break;
      case YfySettingId.caseChime:
        caseChime = value == 1;
        break;
      case YfySettingId.heySiri:
        heySiri = value == 1;
        break;
    }

    return YfySettings(
      raw: raw,
      popupEnabled: s.popupEnabled,
      inEarDetection: inEarDetection,
      heySiri: heySiri,
      doubleTapL: doubleTapL,
      doubleTapR: doubleTapR,
      pressL: pressL,
      pressR: pressR,
      tripleTapL: tripleTapL,
      tripleTapR: tripleTapR,
      fiveTapL: s.fiveTapL,
      fiveTapR: s.fiveTapR,
      ancMode: s.ancMode,
      ancScene: ancScene,
      eqPresetIndex: s.eqPresetIndex,
      eqPresetCount: s.eqPresetCount,
      gameMode: gameMode,
      windNoiseReduction: windNoiseReduction,
      windSensitivity: windSensitivity,
      pressSensitivityL: pressSensitivityL,
      pressSensitivityR: pressSensitivityR,
      pressSpeed: s.pressSpeed,
      holdDuration: s.holdDuration,
      headTracking: s.headTracking,
      empEnabled: empEnabled,
      empMode: empMode,
      caseChime: caseChime,
      endCallMode: s.endCallMode,
      adaptiveAnc: adaptiveAnc,
      vividTransparency: vividTransparency,
      touchWhileWorn: touchWhileWorn,
      inEarSensitivityL: inEarSensitivityL,
      inEarSensitivityR: inEarSensitivityR,
      conversationAwareness: conversationAwareness,
      headGestures: headGestures,
      headGestureAcceptShake: s.headGestureAcceptShake,
      leftRightAdapt: s.leftRightAdapt,
    );
  }

  YfySettings _withOptimisticAnc(YfySettings s, AncMode mode) {
    return YfySettings(
      raw: s.raw,
      popupEnabled: s.popupEnabled,
      inEarDetection: s.inEarDetection,
      heySiri: s.heySiri,
      doubleTapL: s.doubleTapL,
      doubleTapR: s.doubleTapR,
      pressL: s.pressL,
      pressR: s.pressR,
      tripleTapL: s.tripleTapL,
      tripleTapR: s.tripleTapR,
      fiveTapL: s.fiveTapL,
      fiveTapR: s.fiveTapR,
      ancMode: mode,
      ancScene: s.ancScene,
      eqPresetIndex: s.eqPresetIndex,
      eqPresetCount: s.eqPresetCount,
      gameMode: s.gameMode,
      windNoiseReduction: s.windNoiseReduction,
      windSensitivity: s.windSensitivity,
      pressSensitivityL: s.pressSensitivityL,
      pressSensitivityR: s.pressSensitivityR,
      pressSpeed: s.pressSpeed,
      holdDuration: s.holdDuration,
      headTracking: s.headTracking,
      empEnabled: s.empEnabled,
      empMode: s.empMode,
      caseChime: s.caseChime,
      endCallMode: s.endCallMode,
      adaptiveAnc: s.adaptiveAnc,
      vividTransparency: s.vividTransparency,
      touchWhileWorn: s.touchWhileWorn,
      inEarSensitivityL: s.inEarSensitivityL,
      inEarSensitivityR: s.inEarSensitivityR,
      conversationAwareness: s.conversationAwareness,
      headGestures: s.headGestures,
      headGestureAcceptShake: s.headGestureAcceptShake,
      leftRightAdapt: s.leftRightAdapt,
    );
  }

  YfySettings _withOptimisticSpatial(YfySettings s, HeadTrackingMode mode) {
    return YfySettings(
      raw: s.raw,
      popupEnabled: s.popupEnabled,
      inEarDetection: s.inEarDetection,
      heySiri: s.heySiri,
      doubleTapL: s.doubleTapL,
      doubleTapR: s.doubleTapR,
      pressL: s.pressL,
      pressR: s.pressR,
      tripleTapL: s.tripleTapL,
      tripleTapR: s.tripleTapR,
      fiveTapL: s.fiveTapL,
      fiveTapR: s.fiveTapR,
      ancMode: s.ancMode,
      ancScene: s.ancScene,
      eqPresetIndex: s.eqPresetIndex,
      eqPresetCount: s.eqPresetCount,
      gameMode: s.gameMode,
      windNoiseReduction: s.windNoiseReduction,
      windSensitivity: s.windSensitivity,
      pressSensitivityL: s.pressSensitivityL,
      pressSensitivityR: s.pressSensitivityR,
      pressSpeed: s.pressSpeed,
      holdDuration: s.holdDuration,
      headTracking: mode,
      empEnabled: s.empEnabled,
      empMode: s.empMode,
      caseChime: s.caseChime,
      endCallMode: s.endCallMode,
      adaptiveAnc: s.adaptiveAnc,
      vividTransparency: s.vividTransparency,
      touchWhileWorn: s.touchWhileWorn,
      inEarSensitivityL: s.inEarSensitivityL,
      inEarSensitivityR: s.inEarSensitivityR,
      conversationAwareness: s.conversationAwareness,
      headGestures: s.headGestures,
      headGestureAcceptShake: s.headGestureAcceptShake,
      leftRightAdapt: s.leftRightAdapt,
    );
  }

  /// 图七延迟生效：暂存单项设置改动并立即刷新 UI 动画，等待点击右上角“确定”后下发耳机
  void stageYfySetting(int settingId, int value) {
    _pendingSettings[settingId] = value;
    if (settings != null) {
      settings = _withOptimisticSetting(settings!, settingId, value);
    }
    notifyListeners();
  }

  /// 图七延迟生效：暂存降噪模式
  void stageAncMode(AncMode mode) {
    _pendingAncMode = mode;
    if (settings != null) {
      settings = _withOptimisticAnc(settings!, mode);
    }
    notifyListeners();
  }

  /// 图七延迟生效：暂存空间音频模式
  void stageSpatialMode(HeadTrackingMode mode) {
    _pendingSpatialMode = mode;
    if (settings != null) {
      settings = _withOptimisticSpatial(settings!, mode);
    }
    notifyListeners();
  }

  /// 点击右上角“确定”按钮后，批量下发所有待提交设置并提示“修改成功”
  Future<void> commitPendingControls() async {
    final ctrl = yfy;
    if (ctrl == null) {
      showMessage('请先连接耳机', error: true);
      return;
    }
    final ancToApply = _pendingAncMode;
    final spatialToApply = _pendingSpatialMode;
    final entries = Map<int, int>.from(_pendingSettings);

    _pendingAncMode = null;
    _pendingSpatialMode = null;
    _pendingSettings.clear();
    notifyListeners();

    try {
      if (ancToApply != null) {
        await ctrl.setAncMode(ancToApply);
        await Future.delayed(const Duration(milliseconds: 90));
      }
      if (spatialToApply != null) {
        await ctrl.setSpatialMode(spatialToApply);
        await Future.delayed(const Duration(milliseconds: 90));
      }
      final hadEmpToggle = entries.containsKey(YfySettingId.empMultipoint);
      final targetEmpVal = entries[YfySettingId.empMultipoint];
      bool empWarning = false;
      String? empWarnMsg;

      final failedKeys = <int>[];
      for (final e in entries.entries) {
        final ok = await ctrl.setSetting(e.key, e.value);
        if (!ok) failedKeys.add(e.key);
        await Future.delayed(const Duration(milliseconds: 140));
      }
      await Future.delayed(const Duration(milliseconds: 220));
      var updated = await ctrl.readSettings();

      // 一拖二 (Setting 36) 兼容回读校验：部分固件关闭用 0 而不是 2
      if (hadEmpToggle && targetEmpVal != null && updated != null) {
        final rawLen = updated.raw.length;
        if (rawLen <= YfySettingId.empMultipoint) {
          empWarning = true;
          empWarnMsg = '当前耳机固件未返回一拖二状态字节 (raw长度 $rawLen < 37)，已发送指令但无法回读确认';
        } else {
          final wantEnabled = targetEmpVal == 1;
          if (updated.empEnabled != wantEnabled && !wantEnabled) {
            // 关闭时用 2 未生效，自动回退尝试 0
            await ctrl.setSetting(YfySettingId.empMultipoint, 0);
            await Future.delayed(const Duration(milliseconds: 220));
            final retryRead = await ctrl.readSettings();
            if (retryRead != null) updated = retryRead;
          }
          if (updated.empEnabled != wantEnabled) {
            empWarning = true;
            empWarnMsg = '耳机未响应一拖二${wantEnabled ? "开启" : "关闭"}指令 (当前回读字节: ${updated.raw[YfySettingId.empMultipoint]})';
          }
        }
      }

      if (updated != null) {
        // 完全以耳机实际回读状态为准，确保切降噪/重进页面后开关显示真实状态
        settings = updated;
      }
      if (empWarning && empWarnMsg != null) {
        showMessage(empWarnMsg, error: true);
      } else if (failedKeys.isNotEmpty) {
        showMessage('部分设置未生效，耳机拒绝了指令 (${failedKeys.join(", ")})', error: true);
      } else {
        showMessage('修改成功');
      }
      notifyListeners();
    } catch (e) {
      showMessage('修改失败: $e', error: true);
      notifyListeners();
    }
  }

  Future<void> updateYfySetting(int settingId, int value, {String? label}) async {
    final ctrl = yfy;
    if (ctrl == null) return;
    final prev = settings;

    if (settings != null) {
      settings = _withOptimisticSetting(settings!, settingId, value);
      notifyListeners();
    }

    try {
      await ctrl.setSetting(settingId, value);
      await Future.delayed(const Duration(milliseconds: 220));
      final updated = await ctrl.readSettings();
      if (updated != null) {
        final isExtendedToggle = settingId == YfySettingId.conversationAwareness ||
            settingId == YfySettingId.adaptiveAnc ||
            settingId == YfySettingId.vividTransparency;
        settings = isExtendedToggle
            ? _withOptimisticSetting(updated, settingId, value)
            : updated;
      }
      if (label != null) showMessage('已应用: $label');
      notifyListeners();
    } catch (e) {
      settings = prev;
      showMessage('设置失败: $e', error: true);
      notifyListeners();
    }
  }

  Future<void> setAncMode(AncMode mode) async {
    if (yfy == null) return;
    try {
      await yfy!.setAncMode(mode);
      final updated = await yfy!.readSettings();
      if (updated != null) settings = updated;
      notifyListeners();
    } catch (e) {
      showMessage('切换噪声控制失败: $e', error: true);
    }
  }

  Future<void> setIosPopup(bool enabled) async {
    if (yfy == null) return;
    try {
      await yfy!.setIosPopupEnabled(enabled);
      await refreshDeviceState();
      showMessage(enabled ? '已解锁并开启 iOS 原生弹窗 (0xFB00 + Setting 3)' : '已关闭 iOS 弹窗');
    } catch (e) {
      showMessage('设置弹窗开关失败: $e', error: true);
    }
  }

  Future<void> setChimeVolume(int level) async {
    if (yfy == null) return;
    try {
      final res = await yfy!.writeChimeVolumeLevel(level);
      chimeVolumeLevel = level;
      showMessage(
        '提示音音量已设为 $level / 15 (${res.partnerSynced ? "双耳已同步" : "仅当前单耳"})',
      );
    } catch (e) {
      showMessage('写入提示音音量失败: $e', error: true);
    }
  }

  Future<void> setA2dpLatency(int normalMs, int gameMs) async {
    if (yfy == null) return;
    try {
      final res = await yfy!.writeA2dpLatency(normalMs: normalMs, gameMs: gameMs);
      final readBack = await yfy!.readA2dpLatency();
      a2dpNormalMs = readBack?.normalMs ?? normalMs;
      a2dpGameMs = readBack?.gameMs ?? gameMs;
      showMessage(
        'A2DP 缓冲区延迟已写入: 普通 ${a2dpNormalMs}ms / 游戏 ${a2dpGameMs}ms (${res.partnerSynced ? "双耳同步" : "主耳生效"})',
      );
    } catch (e) {
      showMessage('调节 A2DP 延迟失败: $e', error: true);
    }
  }

  // ---------------------------------------------------------------------------
  // 10-Band Parametric EQ actions
  // ---------------------------------------------------------------------------

  void _captureEqSnapshotIfNeeded() {
    if (!_hasUncommittedEqPreview) {
      _eqSnapshotBeforePreview = List<EqBand>.from(eqBands);
      _hasUncommittedEqPreview = true;
    }
  }

  /// 退出软件时若存在未点击“永久写入双耳 DSP”的试听 EQ，自动恢复为修改前 EQ
  Future<void> revertUncommittedEqOnExit() async {
    if (!_hasUncommittedEqPreview || _eqSnapshotBeforePreview == null) return;
    if (peq == null || !isConnected) return;
    final snap = List<EqBand>.from(_eqSnapshotBeforePreview!);
    _hasUncommittedEqPreview = false;
    try {
      await peq?.applyRealtime(snap);
      eqBands = snap;
      notifyListeners();
    } catch (_) {}
  }

  void selectPreset(EqPreset preset) {
    _captureEqSnapshotIfNeeded();
    activePresetId = preset.id;
    eqBands = createBandsFromPreset(preset);
    notifyListeners();
    _scheduleRealtimeEq();
  }

  void selectPresetItem(StudioEqPresetItem item) {
    if (item.builtIn != null) {
      selectPreset(item.builtIn!);
      return;
    }
    if (item.customBands != null) {
      _captureEqSnapshotIfNeeded();
      activePresetId = item.id;
      eqBands = List<EqBand>.from(item.customBands!);
      notifyListeners();
      _scheduleRealtimeEq();
    }
  }

  void deletePreset(StudioEqPresetItem item) {
    if (item.isCustom) {
      _customPresets.removeWhere((p) => p.id == item.id);
    } else {
      _deletedPresetIds.add(item.id);
    }
    if (activePresetId == item.id) {
      final remaining = visiblePresets;
      activePresetId = remaining.isNotEmpty ? remaining.first.id : 'custom';
    }
    _saveLocalStore();
    showMessage('已删除预设「${item.name}」');
    notifyListeners();
  }

  void updateBand(int index, EqBand updated) {
    if (index < 0 || index >= eqBands.length) return;
    _captureEqSnapshotIfNeeded();
    activePresetId = 'custom';
    final copy = List<EqBand>.from(eqBands);
    copy[index] = updated;
    eqBands = copy;
    notifyListeners();
    _scheduleRealtimeEq();
  }

  void resetFlatEq() {
    selectPreset(curatedEqPresets.firstWhere((p) => p.id == 'flat'));
  }

  void _scheduleRealtimeEq() {
    if (!liveRealtimePreview || peq == null || !isConnected) return;
    _realtimeDebounce?.cancel();
    _realtimeDebounce = Timer(const Duration(milliseconds: 110), () async {
      try {
        await peq?.applyRealtime(eqBands);
      } catch (_) {}
    });
  }

  Future<void> pushRealtimeEqNow() async {
    if (peq == null || !isConnected) {
      showMessage('请先连接耳机后再试听 DSP 实时音效', error: true);
      return;
    }
    _captureEqSnapshotIfNeeded();
    try {
      final ok = await peq!.applyRealtime(eqBands);
      showMessage(ok ? '已实时下发 10 段 PEQ 系数至洛达 DSP (0x0E03)' : '耳机拒绝了实时 PEQ 帧', error: !ok);
    } catch (e) {
      showMessage('实时下发 EQ 失败: $e', error: true);
    }
  }

  Future<void> saveEqToEarbudFlash() async {
    if (peq == null || !isConnected) {
      showMessage('请先连接耳机后再写入硬件闪存槽位', error: true);
      return;
    }
    isSavingEqSlot = true;
    notifyListeners();
    try {
      // 立即下发 10 段 PEQ 到耳机 DSP 试听
      await peq!.applyRealtime(eqBands);
      final res = await peq!.saveToFlashSlot(
        slot: targetFlashSlot,
        bands: eqBands,
        chipHint: deviceInfo?.chipName,
        activate: true,
      );
      if (res.ok) {
        activeHardwareEqGroup = res.groupIndex;
        // 已永久写入，清除“待回滚试听”标记
        _hasUncommittedEqPreview = false;
        _eqSnapshotBeforePreview = List<EqBand>.from(eqBands);
        final matchedPreset = matchPresetForBands(eqBands);
        final slotName = matchedPreset?.name ?? '其他';
        _slotRecords[targetFlashSlot] = SlotEqRecord(
          name: slotName,
          tp1Code: encodeEqShareCode(eqBands, name: slotName == '其他' ? '槽位$targetFlashSlot' : slotName),
          bands: List<EqBand>.from(eqBands),
        );
        _saveLocalStore();
        final tableLabel = res.usedFamily == PeqChipFamily.ab1562And1563
            ? 'AB1563E/1562 表 (0xF234/0xF27C)'
            : 'AB157x 表 (0xE402/0xE42C)';
        showMessage(
          '已永久写入耳机闪存槽位 #$targetFlashSlot [组 ${res.groupIndex}] · $tableLabel · ${res.partnerSynced ? "左右双耳同步记忆" : "单耳已写入"}',
        );
      } else {
        showMessage('写入耳机闪存失败，耳机拒绝了 NVKEY 写入', error: true);
      }
    } catch (e) {
      showMessage('保存自定义 EQ 到耳机失败: $e', error: true);
    } finally {
      isSavingEqSlot = false;
      notifyListeners();
    }
  }

  String exportCurrentEqCode({String name = '1563E自定义PEQ'}) {
    return encodeEqShareCode(eqBands, name: name);
  }

  void importEqCode(String code, {String? customName}) {
    final parsed = decodeEqShareCode(code);
    final trimmed = customName?.trim() ?? '';
    final finalName = trimmed.isNotEmpty
        ? trimmed
        : () {
            _customPresetCounter += 1;
            return '自定义预设$_customPresetCounter';
          }();
    final newId = 'custom_${DateTime.now().microsecondsSinceEpoch}';
    final entry = StudioEqPresetItem(
      id: newId,
      name: finalName,
      subtitle: '导入的自定义 10 段 PEQ 预设',
      isCustom: true,
      customBands: List<EqBand>.from(parsed.bands),
    );
    _captureEqSnapshotIfNeeded();
    _customPresets.add(entry);
    eqBands = List<EqBand>.from(parsed.bands);
    activePresetId = newId;
    notifyListeners();
    _scheduleRealtimeEq();
    _saveLocalStore();
    showMessage('已导入音效预设「$finalName」');
  }

  Future<void> exportEqJsonFile() async {
    final map = {
      'app': 'Flycc Professional Version',
      'target': deviceInfo?.chipName ?? 'AB1563E',
      'headroomDb': double.parse(currentHeadroomDb.toStringAsFixed(2)),
      'bands': eqBands.map((b) => b.toJson()).toList(),
    };
    final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(map)));
    try {
      final saved = await NativeBridge.saveFile(
        name: '1563E_Pro3_Custom_PEQ.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (saved) showMessage('已导出 10 段 PEQ JSON 预设文件');
    } catch (e) {
      showMessage('导出文件失败: $e', error: true);
    }
  }

  Future<void> importEqJsonFile() async {
    try {
      final picked = await NativeBridge.pickFile(extensions: ['json']);
      if (picked == null) return;
      final content = utf8.decode(picked.bytes);
      importEqCode(content);
    } catch (e) {
      showMessage('读取 EQ 预设文件失败: $e', error: true);
    }
  }

  // ---------------------------------------------------------------------------
  // Custom OTA Firmware, Header Repacker, Official Base-Package & Dumper
  // ---------------------------------------------------------------------------

  Future<void> pickPrimaryFirmwareFile() async {
    try {
      final picked = await NativeBridge.pickFile(extensions: ['bin', 'fota']);
      if (picked == null) return;
      loadPrimaryFirmwareBytes(picked.name, picked.bytes);
    } catch (e) {
      showMessage('读取固件包失败: $e', error: true);
    }
  }

  void loadPrimaryFirmwareBytes(String name, Uint8List bytes) {
    try {
      final info = inspectFotaPackage(bytes, filename: name);
      primaryFwName = name;
      primaryFwBytes = bytes;
      primaryFwInfo = info;
      pendingCommitFn = null;
      showMessage(
        '已载入固件: $name (${(bytes.length / 1024).toStringAsFixed(1)} KB · SHA-256 ${info.sha256Valid ? "校验通过" : "待重算修复"})',
        error: !info.sha256Valid,
      );
    } catch (e) {
      showMessage('解析 FOTA 固件包失败: $e', error: true);
    }
  }

  Future<void> pickSecondaryFirmwareFile() async {
    try {
      final picked = await NativeBridge.pickFile(extensions: ['bin', 'fota']);
      if (picked == null) return;
      final info = inspectFotaPackage(picked.bytes, filename: picked.name);
      secondaryFwName = picked.name;
      secondaryFwBytes = picked.bytes;
      secondaryFwInfo = info;
      pendingCommitFn = null;
      showMessage('已载入第二只声道固件包: ${picked.name}');
    } catch (e) {
      showMessage('解析副耳固件包失败: $e', error: true);
    }
  }

  void clearSecondaryFirmware() {
    secondaryFwName = null;
    secondaryFwBytes = null;
    secondaryFwInfo = null;
    notifyListeners();
  }

  /// Generate a clean synthetic 1563E Pro3 (`S82 · AB1563E`) custom FOTA test image
  /// for immediate testing of custom OTA repacking.
  void loadDemo1563ECustomFirmware() {
    final buf = Uint8List(0x3000)..fillRange(0, 0x3000, 0xFF);
    final bd = ByteData.sublistView(buf);
    int w = 0x100;

    void putTlv(int type, List<int> val) {
      bd.setUint16(w, type, Endian.little);
      bd.setUint16(w + 2, val.length, Endian.little);
      buf.setRange(w + 4, w + 4 + val.length, val);
      w += 4 + val.length;
    }

    putTlv(0x0011, [0x01, 0x00]);
    putTlv(0x0013, [...ascii.encode('V31.6.82.18.CUSTOM_PRO3'), 0x00]);
    putTlv(0x0020, [...ascii.encode('AB1563E'), 0x00]);
    putTlv(0x0021, [...ascii.encode('S82_PRO3_TB'), 0x00]);
    final moverBytes = Uint8List(4 + 24);
    ByteData.sublistView(moverBytes)
      ..setUint32(0, 2, Endian.little)
      ..setUint32(4, 0x00001000, Endian.little)
      ..setUint32(8, 0x00001000, Endian.little)
      ..setUint32(12, 0x00014000, Endian.little)
      ..setUint32(16, 0x00002000, Endian.little)
      ..setUint32(20, 0x00001000, Endian.little)
      ..setUint32(24, 0x001A6000, Endian.little);
    putTlv(0x0012, moverBytes);

    for (int i = 0x1000; i < buf.length; i++) {
      buf[i] = (i * 37 + 0x5A) & 0xFF;
    }

    final signed = updateCustomFotaHeader(buf);
    loadPrimaryFirmwareBytes('S82_AB1563E_V31.6.82.18_CUSTOM_fota.bin', signed);
  }

  Future<void> repairAndPatchCustomFirmware({String? newVersion, bool exportToDisk = false}) async {
    if (primaryFwBytes == null) {
      showMessage('请先载入需要处理的本地 FOTA .bin 固件包', error: true);
      return;
    }
    try {
      final patched = updateCustomFotaHeader(primaryFwBytes!, customVersion: newVersion);
      final baseName = (primaryFwName ?? 'custom_1563e_fota.bin').replaceAll(RegExp(r'\.bin$', caseSensitive: false), '');
      final outName = '${baseName}_repacked.bin';
      loadPrimaryFirmwareBytes(outName, patched);

      if (exportToDisk) {
        final saved = await NativeBridge.saveFile(name: outName, bytes: patched);
        if (saved) {
          showMessage('已重算 SHA-256 校验头并导出自制固件: $outName');
        }
      } else {
        showMessage('已重算并修复自制固件 32 字节 SHA-256 头部摘要！现在可直接刷入。');
      }
    } catch (e) {
      showMessage('修复自制固件包头失败: $e', error: true);
    }
  }

  Future<void> startFirmwareStaging({bool autoCommit = false}) async {
    if (race == null || !isConnected) {
      showMessage('请先连接耳机后再执行 OTA 刷写', error: true);
      return;
    }
    if (primaryFwBytes == null) {
      showMessage('请先选择要刷入的本地 .bin 固件包', error: true);
      return;
    }
    if (isFlashing) return;

    isFlashing = true;
    pendingCommitFn = null;
    _flashCancel = CancellationToken();
    notifyListeners();

    try {
      final bat = deviceInfo?.battery;
      final res = await AirohaFotaFlasher.stageFirmware(
        race: race!,
        primaryBytes: primaryFwBytes!,
        primaryFilename: primaryFwName,
        secondaryBytes: secondaryFwBytes,
        secondaryFilename: secondaryFwName,
        options: FotaFlashPlanOptions(
          deviceProject: deviceInfo?.projectCode,
          deviceChip: deviceInfo?.chipName,
          agentSide: deviceInfo?.agentSide,
          batteryAgent: bat?.agent ?? bat?.left,
          batteryPartner: bat?.partner ?? bat?.right,
          minBatteryPercent: 25,
          allowCustomProjectOverride: developerCustomOverride,
          singleUnitOnly: singleUnitMode,
          cancelToken: _flashCancel,
          onProgress: (p) {
            flashProgress = p;
            notifyListeners();
          },
        ),
      );

      if (autoCommit) {
        await res.commit();
        pendingCommitFn = null;
        showMessage('自制 OTA 固件已成功刷入并提交重启！');
      } else {
        pendingCommitFn = res.commit;
        showMessage('双耳暂存区写入与硬件 SHA-256 校验 100% 通过！点击「立即提交激活新固件」完成重启切换。');
      }
    } catch (e) {
      showMessage('刷入中止: $e', error: true);
    } finally {
      isFlashing = false;
      notifyListeners();
    }
  }

  Future<void> confirmPendingCommit() async {
    final fn = pendingCommitFn;
    if (fn == null) return;
    isFlashing = true;
    notifyListeners();
    try {
      await fn();
      pendingCommitFn = null;
      showMessage('已提交激活指令！请将双耳放入充电仓关盖静置 30 秒后重新连接。');
    } catch (e) {
      showMessage('提交激活失败: $e', error: true);
    } finally {
      isFlashing = false;
      notifyListeners();
    }
  }

  void cancelFlashing() {
    _flashCancel?.cancel();
  }

  Future<void> checkOfficialBaseFirmware({required String project, required String version}) async {
    isCheckingOfficialOta = true;
    officialOtaResult = null;
    notifyListeners();
    try {
      final known = knownFlyccProjects[project];
      final res = await FlyccOfficialOtaClient.checkOfficialFirmware(
        version: version,
        project: project,
        chip: known?.chip ?? deviceInfo?.chipName ?? 'AB1563E',
        company: deviceInfo?.fotaCompany,
        module: deviceInfo?.fotaModule,
      );
      officialOtaResult = res;
      if (res.files.isEmpty) {
        showMessage('官方服务器暂未返回 $project ($version) 的更新包');
      } else {
        showMessage('查询成功：发现 $project 官方底包 ${res.latestVersion ?? res.files.first.filename}');
      }
    } catch (e) {
      showMessage('查询云飞扬官方底包失败: $e', error: true);
    } finally {
      isCheckingOfficialOta = false;
      notifyListeners();
    }
  }

  Future<void> downloadOfficialFile(OfficialOtaFileEntry entry, {required bool loadIntoFlasher}) async {
    isDownloadingOfficialOta = true;
    officialDownloadProgress = 0.0;
    notifyListeners();
    try {
      final bytes = await FlyccOfficialOtaClient.downloadFirmwareFile(
        entry.downloadUrl,
        onProgress: (loaded, total) {
          if (total > 0) {
            officialDownloadProgress = loaded / total;
            notifyListeners();
          }
        },
      );
      if (loadIntoFlasher) {
        if (entry.role == 'right' && primaryFwBytes != null) {
          secondaryFwName = entry.filename;
          secondaryFwBytes = bytes;
          secondaryFwInfo = inspectFotaPackage(bytes, filename: entry.filename);
          showMessage('已将官方右耳包载入副耳刷机槽: ${entry.filename}');
        } else {
          loadPrimaryFirmwareBytes(entry.filename, bytes);
        }
      } else {
        final saved = await NativeBridge.saveFile(name: entry.filename, bytes: bytes);
        if (saved) {
          showMessage('已保存官方原厂底包: ${entry.filename}，可用于解包修改制作自制固件');
        }
      }
    } catch (e) {
      showMessage('下载官方底包失败: $e', error: true);
    } finally {
      isDownloadingOfficialOta = false;
      notifyListeners();
    }
  }

  Future<void> runFlashDump({required int startAddr, required int length, required String labelId}) async {
    if (race == null || !isConnected) {
      showMessage('请先连接耳机后再提取原机固件分区', error: true);
      return;
    }
    if (isDumping) return;
    isDumping = true;
    dumpProgress = null;
    _dumpCancel = CancellationToken();
    notifyListeners();

    try {
      PeerDestination? peer;
      if (dumpPartnerBud) {
        peer = await race!.getPeerDestination();
        if (peer == null) {
          throw StateError('未检测到副耳组队在线，无法提取副耳 Flash');
        }
      }
      final bytes = await FlashDumper.dumpRegion(
        race!,
        startAddr: startAddr,
        length: length,
        partnerPeer: peer,
        cancelToken: _dumpCancel,
        onProgress: (p) {
          dumpProgress = p;
          notifyListeners();
        },
      );
      final proj = deviceInfo?.projectCode ?? 'S82';
      final chip = deviceInfo?.chipName ?? 'AB1563E';
      final sideTag = dumpPartnerBud ? 'partner' : 'agent';
      lastDumpBytes = bytes;
      lastDumpFilename = '${proj}_${chip}_${sideTag}_${labelId}_dump.bin';
      showMessage('提取成功！已读取 ${(bytes.length / 1024).toStringAsFixed(0)} KB，点击「导出保存 .bin」即可落盘备份。');
    } catch (e) {
      showMessage('提取 Flash 失败: $e', error: true);
    } finally {
      isDumping = false;
      notifyListeners();
    }
  }

  void cancelDump() {
    _dumpCancel?.cancel();
  }

  Future<void> saveLastDumpToFile() async {
    if (lastDumpBytes == null || lastDumpFilename == null) return;
    try {
      final saved = await NativeBridge.saveFile(
        name: lastDumpFilename!,
        bytes: lastDumpBytes!,
      );
      if (saved) showMessage('原机备份镜像已导出: $lastDumpFilename');
    } catch (e) {
      showMessage('保存备份镜像失败: $e', error: true);
    }
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _bannerTimer?.cancel();
    _nativeEventSub?.cancel();
    _realtimeDebounce?.cancel();
    disconnect(silent: true);
    super.dispose();
  }
}