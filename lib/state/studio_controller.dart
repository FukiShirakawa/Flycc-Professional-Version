import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../protocol/fota_flasher.dart';
import '../protocol/fota_package.dart';
import '../protocol/native_transport.dart';
import '../protocol/peq_engine.dart';
import '../protocol/race_protocol.dart';
import '../protocol/yfy_controller.dart';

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
  bool get isDemoSession => race?.transport.kind == 'demo';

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

  /// Launch hardware-accurate 1563E Pro3 (`AB1563E · S82`) simulator session.
  Future<void> connectDemo1563EPro3() async {
    if (isConnecting) return;
    isConnecting = true;
    clearBanner();
    notifyListeners();
    try {
      final sim = Simulated1563EPro3Transport();
      await _attachTransport(sim);
      showMessage('已进入 1563E Pro3 (洛达 AB1563E · S82) 虚拟真机模式，可完整体验自定义 PEQ 与自制 OTA 刷机流程');
    } catch (e) {
      showMessage('启动虚拟真机失败: $e', error: true);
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
    }

    return YfySettings(
      raw: raw,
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
      windNoiseReduction: windNoiseReduction,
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
      adaptiveAnc: adaptiveAnc,
      vividTransparency: vividTransparency,
      touchWhileWorn: s.touchWhileWorn,
      inEarSensitivityL: s.inEarSensitivityL,
      inEarSensitivityR: s.inEarSensitivityR,
      conversationAwareness: conversationAwareness,
      headGestures: s.headGestures,
      headGestureAcceptShake: s.headGestureAcceptShake,
      leftRightAdapt: s.leftRightAdapt,
    );
  }

  Future<void> updateYfySetting(int settingId, int value, {String? label}) async {
    final ctrl = yfy;
    if (ctrl == null) return;
    final prev = settings;

    // 1. Optimistic update so toggle switches animate immediately on tap
    if (settings != null) {
      settings = _withOptimisticSetting(settings!, settingId, value);
      notifyListeners();
    }

    try {
      await ctrl.setSetting(settingId, value);
      // 2. Delay readback slightly; preserve newly toggled state for extended 1563E bits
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
      // 3. Roll back only if the BLE/SPP command actually failed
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

  void selectPreset(EqPreset preset) {
    activePresetId = preset.id;
    eqBands = createBandsFromPreset(preset);
    notifyListeners();
    _scheduleRealtimeEq();
  }

  void updateBand(int index, EqBand updated) {
    if (index < 0 || index >= eqBands.length) return;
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
      showMessage('请先连接耳机或开启 1563E 虚拟真机后再试听 DSP 实时音效', error: true);
      return;
    }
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
      final res = await peq!.saveToFlashSlot(
        slot: targetFlashSlot,
        bands: eqBands,
        chipHint: deviceInfo?.chipName,
        activate: true,
      );
      if (res.ok) {
        activeHardwareEqGroup = res.groupIndex;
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

  void importEqCode(String code) {
    final parsed = decodeEqShareCode(code);
    eqBands = parsed.bands;
    activePresetId = 'custom';
    notifyListeners();
    _scheduleRealtimeEq();
    showMessage('已导入音效预设「${parsed.name}」');
  }

  Future<void> exportEqJsonFile() async {
    final map = {
      'app': 'TigerPods Studio (悦虎工坊 Pro)',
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
  /// for immediate demo/testing when user wants to test custom OTA repacking or virtual flashing.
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

    // TLV 0x0011: LZMA compression (0x01, 0x00)
    putTlv(0x0011, [0x01, 0x00]);
    // TLV 0x0013: version string
    putTlv(0x0013, [...ascii.encode('V31.6.82.18.CUSTOM_PRO3'), 0x00]);
    // TLV 0x0020: target chip AB1563E
    putTlv(0x0020, [...ascii.encode('AB1563E'), 0x00]);
    // TLV 0x0021: target board S82
    putTlv(0x0021, [...ascii.encode('S82_PRO3_TB'), 0x00]);
    // TLV 0x0012: 2 movers (CM4 @ 0x14000 + ROFS chimes @ 0x1A6000)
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

    // Fill payload data in 0x1000..0x3000
    for (int i = 0x1000; i < buf.length; i++) {
      buf[i] = (i * 37 + 0x5A) & 0xFF;
    }

    final signed = updateCustomFotaHeader(buf);
    loadPrimaryFirmwareBytes('S82_AB1563E_V31.6.82.18_CUSTOM_fota.bin', signed);
  }

  /// Recalculate header SHA-256 & optionally modify TLV `0x0013` version string on loaded custom `.bin`.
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