import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'race_protocol.dart';

enum AncMode { off, anc, transparency, adaptive }

enum HeadTrackingMode { off, headTracked, fixed }

enum EmpSwitchMode { smart, normal }

enum FindMeTarget { left, right, both }

class YfySub {
  static const int checkDevice = 0x09;
  static const int getSettings = 0x0A;
  static const int setConfigLegacy = 0x0B;
  static const int status = 0x0D;
  static const int setSetting = 0x0F;
}

class YfySettingId {
  static const int inEarDetection = 1;
  static const int heySiri = 2;
  static const int popupOff = 3;
  static const int doubleTapL = 4;
  static const int doubleTapR = 5;
  static const int pressSensorL = 6;
  static const int pressSensorR = 7;
  static const int ancFilter = 8;
  static const int ancMode = 9;
  static const int eqPreset = 10;
  static const int gameMode = 11;
  static const int tripleTapL = 12;
  static const int tripleTapR = 13;
  static const int fiveTapL = 14;
  static const int fiveTapR = 15;
  static const int windNoise = 16;
  static const int pressSensitivityL = 17;
  static const int pressSensitivityR = 18;
  static const int pressTiming = 19;
  static const int spatialHeadTracking = 20;
  static const int empMode = 21;
  static const int windNoiseSensitivity = 22;
  static const int caseChime = 23;
  static const int digitalCrown = 24;
  static const int ancButton = 25;
  static const int endCall = 26;
  static const int maxColor = 27;
  static const int adaptiveAnc = 28;
  static const int vividTransparency = 29;
  static const int touchWhileWorn = 30;
  static const int inEarSensitivityL = 31;
  static const int inEarSensitivityR = 32;
  static const int conversationAwareness = 33;
  static const int headGestures = 34;
  static const int leftRightAdapt = 35;
  static const int empMultipoint = 36;
  static const int extendedFlags = 37;
  static const int gyroCalibrate = 100;
  static const int gyroSync = 101;
}

class YfyNvkey {
  static const int chipName = 0x1002;
  static const int appleName = 0x3901;
  static const int chimeVolume = 0xE084;
  static const int ancRuntimeStatus = 0xE1E0;
  static const int a2dpLatency = 0xE440;
  static const int btLeName = 0xF202;
  static const int btDeviceName = 0xF203;
  static const int audioChannel = 0xF2B5;
  static const int appleMode = 0xFB00;
  static const int serialMain = 0xFB01;
  static const int modelNumber = 0xFB02;
  static const int serialLeft = 0xFB17;
  static const int serialRight = 0xFB18;
  static const int popupGate = 0xFC04;
  static const int fwVersion = 0xFC06;

  /// Factory acoustic mic calibration records — read-only protected.
  static const Set<int> protectedCalibrationKeys = {0xE1E5, 0xE1C0};
}

const Map<int, String> tapActionLabels = {
  0: '关闭操作',
  1: '播放 / 暂停',
  2: '下一首',
  3: '上一首',
  4: '唤醒语音助手',
};

const List<String> pressSensorCycleLabels = [
  '唤醒语音助手 (Siri)',
  '降噪 / 通透',
  '降噪 / 关闭 / 通透',
  '关闭 / 通透 / 自适应',
  '关闭 / 自适应 / 降噪',
  '通透 / 自适应 / 降噪',
  '关闭 / 通透',
  '关闭 / 自适应',
  '关闭 / 降噪',
  '通透 / 自适应',
  '自适应 / 降噪',
  '关闭 / 通透 / 自适应 / 降噪',
];

const Map<int, String> ancSceneLabels = {
  1: '交通通勤 (深度降噪)',
  2: '室内均衡 (舒适耳压)',
  3: '冥想轻度 (超低底噪)',
};

const List<String> pressSpeedLabels = ['较快', '默认', '较慢'];
const List<String> holdDurationLabels = ['较短', '默认', '较长'];
const List<String> windSensitivityLabels = ['低灵敏度', '标准', '高灵敏度'];

class BatterySnapshot {
  final int? left;
  final int? right;
  final int? caseBox;
  final int? agent;
  final int? partner;
  final bool leftCharging;
  final bool rightCharging;
  final bool caseCharging;

  const BatterySnapshot({
    this.left,
    this.right,
    this.caseBox,
    this.agent,
    this.partner,
    this.leftCharging = false,
    this.rightCharging = false,
    this.caseCharging = false,
  });
}

BatterySnapshot? parseYfyBattery(Uint8List payload) {
  final isCheck = payload.isNotEmpty && payload[0] == 0x09;
  final isEvent = payload.length >= 6 &&
      payload[0] == 0x0D &&
      (payload[1] == 0x00 || payload[1] == 0x05);
  if (isCheck) {
    if (payload.length < 13 || (payload[2] & 0x04) == 0) return null;
  } else if (!isEvent) {
    return null;
  }
  final offset = isCheck ? 9 : 2;
  final rRaw = payload[offset];
  final lRaw = payload[offset + 1];
  final cRaw = payload[offset + 2];
  final status = payload[offset + 3];

  int? pct(int raw) {
    final v = raw & 0x7F;
    return (v >= 0 && v <= 100) ? v : null;
  }

  final both = (status & 0x7F) == 5;
  final leftPrimary = (status & 0x80) != 0;
  final lVal = (both || leftPrimary) ? pct(lRaw) : null;
  final rVal = (both || !leftPrimary) ? pct(rRaw) : null;
  final cVal = pct(cRaw);

  return BatterySnapshot(
    left: lVal,
    right: rVal,
    caseBox: cVal,
    agent: leftPrimary ? lVal : rVal,
    partner: leftPrimary ? rVal : lVal,
    leftCharging: lVal != null && (lRaw & 0x80) != 0,
    rightCharging: rVal != null && (rRaw & 0x80) != 0,
    caseCharging: cVal != null && (cRaw & 0x80) != 0,
  );
}

AncMode decodeAncMode(int code) {
  switch (code) {
    case 2:
      return AncMode.anc;
    case 3:
      return AncMode.transparency;
    case 4:
      return AncMode.adaptive;
    default:
      return AncMode.off;
  }
}

int encodeAncMode(AncMode mode) {
  switch (mode) {
    case AncMode.anc:
      return 2;
    case AncMode.transparency:
      return 3;
    case AncMode.adaptive:
      return 4;
    case AncMode.off:
      return 1;
  }
}

class YfyCapabilities {
  final int projectId;
  final int chipModel;
  final int caseVersion;
  final int flags1;
  final int flags2;
  final bool useNewProtocol;
  final bool isAirPodsMax;
  final bool batterySupported;
  final bool gameMode;
  final bool windNoise;
  final bool inEarDetection;

  const YfyCapabilities({
    required this.projectId,
    required this.chipModel,
    required this.caseVersion,
    required this.flags1,
    required this.flags2,
    required this.useNewProtocol,
    required this.isAirPodsMax,
    required this.batterySupported,
    required this.gameMode,
    required this.windNoise,
    required this.inEarDetection,
  });
}

YfyCapabilities? parseYfyCheckDevice(Uint8List payload) {
  if (payload.length < 3 || payload[0] != YfySub.checkDevice) return null;
  final projectId = payload[1];
  final flags1 = payload[2];
  final chipModel = payload.length > 5 ? payload[5] : 0;
  final caseVer = payload.length > 6 ? (payload[6] == 0 ? 1 : payload[6]) : 1;
  final flags2 = payload.length > 7 ? payload[7] : 0;
  return YfyCapabilities(
    projectId: projectId,
    chipModel: chipModel,
    caseVersion: caseVer,
    flags1: flags1,
    flags2: flags2,
    useNewProtocol: (flags1 & 0x80) != 0,
    isAirPodsMax: projectId == 0x80 || projectId == 0x81,
    batterySupported: (flags1 & 0x04) != 0,
    gameMode: (flags1 & 0x08) != 0,
    windNoise: (flags1 & 0x20) != 0 && projectId != 50,
    inEarDetection: (flags1 & 0x40) == 0,
  );
}

class YfySettings {
  final Uint8List raw;
  final bool popupEnabled;
  final bool inEarDetection;
  final bool heySiri;
  final int doubleTapL;
  final int doubleTapR;
  final int pressL;
  final int pressR;
  final int tripleTapL;
  final int tripleTapR;
  final int fiveTapL;
  final int fiveTapR;
  final AncMode ancMode;
  final int ancScene;
  final int eqPresetIndex;
  final int eqPresetCount;
  final bool gameMode;
  final bool windNoiseReduction;
  final int windSensitivity;
  final int pressSensitivityL;
  final int pressSensitivityR;
  final int pressSpeed;
  final int holdDuration;
  final HeadTrackingMode headTracking;
  final bool empEnabled;
  final EmpSwitchMode empMode;
  final bool caseChime;
  final int endCallMode;
  final bool adaptiveAnc;
  final bool vividTransparency;
  final bool touchWhileWorn;
  final int inEarSensitivityL;
  final int inEarSensitivityR;
  final bool conversationAwareness;
  final bool headGestures;
  final bool headGestureAcceptShake;
  final bool leftRightAdapt;

  const YfySettings({
    required this.raw,
    required this.popupEnabled,
    required this.inEarDetection,
    required this.heySiri,
    required this.doubleTapL,
    required this.doubleTapR,
    required this.pressL,
    required this.pressR,
    required this.tripleTapL,
    required this.tripleTapR,
    required this.fiveTapL,
    required this.fiveTapR,
    required this.ancMode,
    required this.ancScene,
    required this.eqPresetIndex,
    required this.eqPresetCount,
    required this.gameMode,
    required this.windNoiseReduction,
    required this.windSensitivity,
    required this.pressSensitivityL,
    required this.pressSensitivityR,
    required this.pressSpeed,
    required this.holdDuration,
    required this.headTracking,
    required this.empEnabled,
    required this.empMode,
    required this.caseChime,
    required this.endCallMode,
    required this.adaptiveAnc,
    required this.vividTransparency,
    required this.touchWhileWorn,
    required this.inEarSensitivityL,
    required this.inEarSensitivityR,
    required this.conversationAwareness,
    required this.headGestures,
    required this.headGestureAcceptShake,
    required this.leftRightAdapt,
  });
}

int _byteAt(Uint8List buf, int idx, [int fallback = 0]) {
  if (idx >= buf.length) return fallback;
  final v = buf[idx];
  return v == 0xFF ? fallback : v;
}

YfySettings? parseYfySettings(Uint8List payload) {
  if (payload.length < 10 || payload[0] != YfySub.getSettings) return null;
  final popupFlag = payload[YfySettingId.popupOff];
  if (popupFlag != 0 && popupFlag != 1) return null;

  final ancMode = decodeAncMode(_byteAt(payload, YfySettingId.ancMode, 1));
  final htCode = _byteAt(payload, YfySettingId.spatialHeadTracking, 1);
  final ht = htCode == 2
      ? HeadTrackingMode.headTracked
      : htCode == 3
          ? HeadTrackingMode.fixed
          : HeadTrackingMode.off;

  final eqByte = payload.length > 10 ? payload[10] : 0;
  final eqCount = ((eqByte & 0xF0) >> 4) == 0 ? 3 : ((eqByte & 0xF0) >> 4);
  final eqIdx = eqByte & 0x0F;

  final timing = _byteAt(payload, YfySettingId.pressTiming, 0x11);
  final hgRaw = _byteAt(payload, YfySettingId.headGestures, 0);
  final empStart = _byteAt(payload, YfySettingId.empMultipoint, 2);

  return YfySettings(
    raw: Uint8List.fromList(payload),
    popupEnabled: popupFlag == 0,
    inEarDetection: _byteAt(payload, YfySettingId.inEarDetection, 1) == 1,
    heySiri: _byteAt(payload, YfySettingId.heySiri, 0) == 1,
    doubleTapL: _byteAt(payload, 4, 2),
    doubleTapR: _byteAt(payload, 5, 1),
    pressL: _byteAt(payload, 6, 1),
    pressR: _byteAt(payload, 7, 1),
    tripleTapL: _byteAt(payload, 12, 2),
    tripleTapR: _byteAt(payload, 13, 3),
    fiveTapL: _byteAt(payload, 14, 1),
    fiveTapR: _byteAt(payload, 15, 1),
    ancMode: ancMode,
    ancScene: _byteAt(payload, YfySettingId.ancFilter, 1).clamp(1, 3),
    eqPresetIndex: eqIdx,
    eqPresetCount: eqCount,
    gameMode: _byteAt(payload, YfySettingId.gameMode, 0) == 1,
    windNoiseReduction: _byteAt(payload, YfySettingId.windNoise, 0) == 1,
    windSensitivity: _byteAt(payload, YfySettingId.windNoiseSensitivity, 1).clamp(0, 2),
    pressSensitivityL: _byteAt(payload, YfySettingId.pressSensitivityL, 75).clamp(0, 100),
    pressSensitivityR: _byteAt(payload, YfySettingId.pressSensitivityR, 75).clamp(0, 100),
    pressSpeed: (timing & 0x0F).clamp(0, 2),
    holdDuration: ((timing >> 4) & 0x0F).clamp(0, 2),
    headTracking: ht,
    empEnabled: empStart == 1,
    empMode: _byteAt(payload, YfySettingId.empMode, 0) == 1
        ? EmpSwitchMode.normal
        : EmpSwitchMode.smart,
    caseChime: _byteAt(payload, YfySettingId.caseChime, 1) == 1,
    endCallMode: _byteAt(payload, YfySettingId.endCall, 0) == 1 ? 1 : 0,
    adaptiveAnc: _byteAt(payload, YfySettingId.adaptiveAnc, 0) != 0,
    vividTransparency: _byteAt(payload, YfySettingId.vividTransparency, 0) != 0,
    touchWhileWorn: _byteAt(payload, YfySettingId.touchWhileWorn, 0) == 1,
    inEarSensitivityL: _byteAt(payload, YfySettingId.inEarSensitivityL, 40).clamp(0, 100),
    inEarSensitivityR: _byteAt(payload, YfySettingId.inEarSensitivityR, 40).clamp(0, 100),
    conversationAwareness: _byteAt(payload, YfySettingId.conversationAwareness, 2) == 1,
    headGestures: (hgRaw & 0x10) != 0,
    headGestureAcceptShake: (hgRaw & 0x0F) == 1,
    leftRightAdapt: (_byteAt(payload, YfySettingId.leftRightAdapt, 0) & 1) == 1,
  );
}

String? extractYfyProjectCode(String? versionOrCompany) {
  if (versionOrCompany == null || versionOrCompany.trim().isEmpty) return null;
  final s = versionOrCompany.trim();
  final prefix = RegExp(r'^(S\d{2,4}|F01|H\d{2,3})(?:[_\s-]|$)', caseSensitive: false).firstMatch(s);
  if (prefix != null) return prefix.group(1)!.toUpperCase();

  final dotted = RegExp(r'V?(\d+)\.(\d+)\.(\d+)\.(\d+)', caseSensitive: false).firstMatch(s);
  if (dotted != null) {
    final major = dotted.group(1)!;
    final proj = dotted.group(3)!;
    if (proj == '1') return 'F01';
    if (major == '152' || (proj == '25' && (major == '31' || major == '310'))) {
      return 'H$proj';
    }
    return 'S$proj';
  }
  return null;
}

const Map<String, ({String chip, String modelLabel, String baseDir})> knownFlyccProjects = {
  'S82': (chip: 'AB1563E', modelLabel: '悦虎 1563E Pro3 (AirPods Pro 3 V6 TB)', baseDir: 'tws_fota_bin/'),
  'S62': (chip: 'AB1563E', modelLabel: '悦虎 1563E 六代 (AirPods 4 V2 TB)', baseDir: 'tws_fota_bin/'),
  'S65': (chip: 'AB1562E', modelLabel: '悦虎 1562E 六代', baseDir: 'tws_fota_bin/'),
  'S505': (chip: 'AB1562AE', modelLabel: '悦虎 1562AE 五代 (Pro 2 V5.2 TB)', baseDir: 'tws_fota_bin/'),
  'S705': (chip: 'AB1571AM', modelLabel: '悦虎 1571AM 顶配 (Pro 2 V5.3 TB)', baseDir: 'tws_fota_bin/AB157x/'),
  'S865': (chip: 'AB1571AM', modelLabel: '悦虎 1571AM Pro3 (Pro 3 V7 TB)', baseDir: 'tws_fota_bin/AB157x/'),
  'S605': (chip: 'AB1571AM', modelLabel: '悦虎 1571AM 六代 (AirPods 4 V3 TB)', baseDir: 'tws_fota_bin/AB157x/'),
  'S45': (chip: 'AB1562E', modelLabel: '悦虎 1562E 四代 (AirPods 3 V1E)', baseDir: 'tws_fota_bin/'),
  'S235': (chip: 'AB1562E', modelLabel: '悦虎 1562E 二代 (AirPods 2 V3E)', baseDir: 'tws_fota_bin/'),
  'H25': (chip: 'AB1562AE', modelLabel: '悦虎 1562AE 头戴 Max 双芯版', baseDir: 'tws_fota_bin/'),
  'H230': (chip: 'AB1561M', modelLabel: '悦虎 1561M 头戴 Max USB-C', baseDir: 'headset_fota_bin/'),
  'H20': (chip: 'AB1561M', modelLabel: '悦虎 1561M 头戴 Max', baseDir: 'headset_fota_bin/'),
};

class EarbudDeviceInfo {
  final String chipName;
  final String? projectCode;
  final String modelDisplayName;
  final String? firmwareVersion;
  final String? sdkVersion;
  final List<String> buildInfo;
  final String? bluetoothName;
  final String? modelNumber;
  final String? serialMain;
  final String? serialLeft;
  final String? serialRight;
  final String? fotaCompany;
  final String? fotaModule;
  final String? agentSide;
  final PeerDestination? peer;
  final bool appleModeEnabled;
  final BatterySnapshot battery;

  const EarbudDeviceInfo({
    required this.chipName,
    required this.projectCode,
    required this.modelDisplayName,
    this.firmwareVersion,
    this.sdkVersion,
    this.buildInfo = const [],
    this.bluetoothName,
    this.modelNumber,
    this.serialMain,
    this.serialLeft,
    this.serialRight,
    this.fotaCompany,
    this.fotaModule,
    this.agentSide,
    this.peer,
    this.appleModeEnabled = true,
    this.battery = const BatterySnapshot(),
  });

  bool get is1563E =>
      chipName.toUpperCase().contains('1563') ||
      projectCode == 'S82' ||
      projectCode == 'S62';
}

class YfyController {
  final RaceClient race;
  YfyCapabilities? capabilities;
  Uint8List? _lastRawSettings;
  bool _useNewProtocol = true;
  StreamSubscription<RaceFrame>? _pushSub;

  final StreamController<BatterySnapshot> _batteryCtrl =
      StreamController<BatterySnapshot>.broadcast();
  final StreamController<AncMode> _ancPushCtrl =
      StreamController<AncMode>.broadcast();

  YfyController(this.race) {
    _pushSub = race.onFrame.listen(_handleUnsolicitedFrame);
  }

  Stream<BatterySnapshot> get onBatteryPush => _batteryCtrl.stream;
  Stream<AncMode> get onAncModePush => _ancPushCtrl.stream;

  void _handleUnsolicitedFrame(RaceFrame f) {
    if (f.cmd != RaceCmd.yfyVendor || f.payload.isEmpty) return;
    if (f.payload[0] == YfySub.status) {
      final bat = parseYfyBattery(f.payload);
      if (bat != null && !_batteryCtrl.isClosed) {
        _batteryCtrl.add(bat);
      }
      if (f.payload.length >= 3 && f.payload[1] == 0x08 && f.payload[2] >= 1 && f.payload[2] <= 4) {
        if (!_ancPushCtrl.isClosed) {
          _ancPushCtrl.add(decodeAncMode(f.payload[2]));
        }
      } else if (f.payload.length > 6 &&
          (f.payload[1] == 0x00 || f.payload[1] == 0x05) &&
          f.payload[6] >= 1 &&
          f.payload[6] <= 4) {
        if (!_ancPushCtrl.isClosed) {
          _ancPushCtrl.add(decodeAncMode(f.payload[6]));
        }
      }
    }
  }

  Future<({EarbudDeviceInfo info, YfySettings settings})> handshakeAndReadAll() async {
    BatterySnapshot battery = const BatterySnapshot();

    try {
      final checkPayload = Uint8List.fromList([
        YfySub.checkDevice,
        0x44, 0x45, 0x56, 0x49, 0x43, 0x45,
      ]);
      final checkResp = await race.request(
        buildRaceFrame(RaceCmd.yfyVendor, payload: checkPayload),
        (f) => f.cmd == RaceCmd.yfyVendor && f.payload.isNotEmpty && f.payload[0] == YfySub.checkDevice,
        timeoutMs: 2200,
      );
      capabilities = parseYfyCheckDevice(checkResp.payload);
      if (capabilities != null) {
        _useNewProtocol = capabilities!.useNewProtocol;
      }
      final parsedBat = parseYfyBattery(checkResp.payload);
      if (parsedBat != null) battery = parsedBat;
    } catch (_) {}

    final settings = await readSettings();
    if (settings == null) {
      throw StateError('耳机未响应悦虎 YFY 协议 (0x2100/0x0A)，请确认两只耳机已取出充电仓并关闭后台 FlyCC。');
    }

    if (battery.left == null && battery.right == null && battery.agent == null) {
      battery = await _readFallbackBatteries();
    }

    String? decodeUtf8Trim(Uint8List? b) {
      if (b == null || b.isEmpty) return null;
      final s = utf8.decode(b, allowMalformed: true).replaceAll('\x00', '').trim();
      return s.isEmpty ? null : s;
    }

    final fwNv = decodePrintableAscii(await _safeNvkey(YfyNvkey.fwVersion) ?? Uint8List(0));
    final fotaVer = fwNv ?? await race.getFotaVersion1562();
    final aeInfo = await race.getFotaAeInfo1562();
    final chipDetected = await race.readChipName();
    final sdkVersion = await race.getSdkVersion();
    final buildInfo = await race.getBuildInfo();

    final btName = decodeUtf8Trim(await _safeNvkey(YfyNvkey.btDeviceName)) ??
        decodeUtf8Trim(await _safeNvkey(YfyNvkey.btLeName)) ??
        decodeUtf8Trim(await _safeNvkey(YfyNvkey.appleName));
    final modelNum = decodePrintableAscii(await _safeNvkey(YfyNvkey.modelNumber) ?? Uint8List(0));
    final snMain = decodePrintableAscii(await _safeNvkey(YfyNvkey.serialMain) ?? Uint8List(0));
    final snLeft = decodePrintableAscii(await _safeNvkey(YfyNvkey.serialLeft) ?? Uint8List(0));
    final snRight = decodePrintableAscii(await _safeNvkey(YfyNvkey.serialRight) ?? Uint8List(0));
    final appleModeRaw = await _safeNvkey(YfyNvkey.appleMode);
    final appleModeOn = appleModeRaw == null || appleModeRaw.isEmpty || appleModeRaw[0] != 0;

    final agentSide = await race.getAudioChannel();
    final peer = await race.getPeerDestination();

    final projCode = extractYfyProjectCode(aeInfo?.companyName) ??
        extractYfyProjectCode(fotaVer) ??
        (capabilities?.projectId == 82 ? 'S82' : null);

    final known = projCode != null ? knownFlyccProjects[projCode] : null;
    final resolvedChip = chipDetected ?? known?.chip ?? 'AB1563E';
    final displayModel = known?.modelLabel ??
        (resolvedChip.contains('1563')
            ? '悦虎 1563E Pro3 ($resolvedChip)'
            : '悦虎洛达耳机 ($resolvedChip${projCode != null ? " · $projCode" : ""})');

    final info = EarbudDeviceInfo(
      chipName: resolvedChip,
      projectCode: projCode,
      modelDisplayName: displayModel,
      firmwareVersion: fotaVer,
      sdkVersion: sdkVersion,
      buildInfo: buildInfo,
      bluetoothName: btName,
      modelNumber: modelNum,
      serialMain: snMain,
      serialLeft: snLeft,
      serialRight: snRight,
      fotaCompany: aeInfo?.companyName,
      fotaModule: aeInfo?.moduleName,
      agentSide: agentSide,
      peer: peer,
      appleModeEnabled: appleModeOn,
      battery: battery,
    );

    return (info: info, settings: settings);
  }

  Future<Uint8List?> _safeNvkey(int key) async {
    try {
      return await race.readNvkey(key, timeoutMs: 1400);
    } catch (_) {
      return null;
    }
  }

  Future<BatterySnapshot> _readFallbackBatteries() async {
    int? readRole(int role, RaceFrame f) {
      if (f.payload.length >= 3 && f.payload[0] == 0 && f.payload[1] == role) {
        final v = f.payload[2];
        return (v >= 0 && v <= 100) ? v : null;
      }
      return null;
    }

    int? agent;
    int? partner;
    for (final role in [0, 1]) {
      try {
        final resp = await race.request(
          buildRaceFrame(RaceCmd.twsGetBattery, payload: Uint8List.fromList([role])),
          (f) =>
              f.cmd == RaceCmd.twsGetBattery &&
              f.type == raceTypeIndication &&
              f.payload.length >= 3 &&
              f.payload[1] == role,
          timeoutMs: 1600,
        );
        if (role == 0) agent = readRole(0, resp);
        if (role == 1) partner = readRole(1, resp);
      } catch (_) {}
    }
    return BatterySnapshot(left: agent, right: partner, agent: agent, partner: partner);
  }

  Future<YfySettings?> readSettings() async {
    final resp = await race.request(
      buildRaceFrame(RaceCmd.yfyVendor, payload: Uint8List.fromList([YfySub.getSettings])),
      (f) => f.cmd == RaceCmd.yfyVendor && f.payload.isNotEmpty && f.payload[0] == YfySub.getSettings,
      timeoutMs: 2200,
    );
    final parsed = parseYfySettings(resp.payload);
    if (parsed != null) {
      _lastRawSettings = parsed.raw;
    }
    return parsed;
  }

  Future<bool> setSetting(int settingId, int value) async {
    Uint8List frame;
    if (_useNewProtocol || _lastRawSettings == null) {
      frame = buildRaceFrame(
        RaceCmd.yfyVendor,
        payload: Uint8List.fromList([
          YfySub.setSetting,
          settingId & 0xFF,
          0x00,
          0x00,
          value & 0xFF,
          0x00,
        ]),
      );
    } else {
      final raw = _lastRawSettings!;
      final len = [38, raw.length, settingId + 1].reduce((a, b) => a > b ? a : b);
      final payload = Uint8List(len);
      payload.setRange(0, raw.length, raw);
      payload[0] = YfySub.setConfigLegacy;
      payload[settingId] = value & 0xFF;
      frame = buildRaceFrame(RaceCmd.yfyVendor, payload: payload);
    }

    final resp = await race.request(
      frame,
      (f) => f.cmd == RaceCmd.yfyVendor && f.type == raceTypeResponse,
      timeoutMs: 2000,
    );
    if (_lastRawSettings != null && settingId < _lastRawSettings!.length) {
      _lastRawSettings![settingId] = value & 0xFF;
    }
    return resp.payload.isNotEmpty;
  }

  Future<bool> setAncMode(AncMode mode) =>
      setSetting(YfySettingId.ancMode, encodeAncMode(mode));

  Future<bool> setAncScene(int scene) =>
      setSetting(YfySettingId.ancFilter, scene.clamp(1, 3));

  Future<bool> setInEarDetection(bool enabled) =>
      setSetting(YfySettingId.inEarDetection, enabled ? 1 : 0);

  Future<bool> setGameMode(bool enabled) =>
      setSetting(YfySettingId.gameMode, enabled ? 1 : 0);

  Future<bool> setWindNoise(bool enabled) =>
      setSetting(YfySettingId.windNoise, enabled ? 1 : 0);

  Future<bool> setMultipoint(bool enabled) =>
      setSetting(YfySettingId.empMultipoint, enabled ? 1 : 2);

  Future<bool> setConversationAwareness(bool enabled) =>
      setSetting(YfySettingId.conversationAwareness, enabled ? 1 : 2);

  Future<bool> setAdaptiveAnc(bool enabled) =>
      setSetting(YfySettingId.adaptiveAnc, enabled ? 1 : 0);

  Future<bool> setVividTransparency(bool enabled) =>
      setSetting(YfySettingId.vividTransparency, enabled ? 1 : 0);

  Future<bool> setSpatialMode(HeadTrackingMode mode) {
    final code = mode == HeadTrackingMode.headTracked
        ? 2
        : mode == HeadTrackingMode.fixed
            ? 3
            : 1;
    return setSetting(YfySettingId.spatialHeadTracking, code);
  }

  Future<bool> setIosPopupEnabled(bool enabled) async {
    final ok1 = await setSetting(YfySettingId.popupOff, enabled ? 0 : 1);
    if (enabled) {
      await writeDualNvkeySafe(YfyNvkey.appleMode, Uint8List.fromList([0x01]));
    }
    return ok1;
  }

  Future<bool> triggerFindMe({required bool enable, FindMeTarget target = FindMeTarget.both}) async {
    final targetByte = target == FindMeTarget.left
        ? 0
        : target == FindMeTarget.right
            ? 1
            : 2;
    final payload = Uint8List.fromList([0x00, enable ? 0x01 : 0x00, targetByte]);
    try {
      final resp = await race.request(
        buildRaceFrame(RaceCmd.findMe, payload: payload),
        (f) => f.cmd == RaceCmd.findMe,
        timeoutMs: 1600,
      );
      return resp.payload.isEmpty || resp.payload[0] == 0;
    } catch (_) {
      return false;
    }
  }

  Future<({bool ok, bool partnerSynced})> renameEarbuds(String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty || utf8.encode(trimmed).length > 30) {
      throw ArgumentError('蓝牙名称不能为空且不超过 30 字节');
    }
    final bytes = Uint8List.fromList(utf8.encode(trimmed));
    bool allOk = true;
    bool partnerAll = true;
    for (final key in [YfyNvkey.btDeviceName, YfyNvkey.btLeName, YfyNvkey.appleName]) {
      final res = await writeDualNvkeySafe(key, bytes);
      if (!res.ok) allOk = false;
      if (!res.partnerSynced) partnerAll = false;
    }
    return (ok: allOk, partnerSynced: partnerAll);
  }

  Future<({bool ok, bool partnerSynced})> updateIdentitySerials({
    String? mainSerial,
    String? leftSerial,
    String? rightSerial,
    String? modelNumber,
  }) async {
    bool ok = true;
    bool partnerOk = true;

    Future<void> writeStr(int key, String? val, {int? minLen, int? maxLen}) async {
      if (val == null || val.trim().isEmpty) return;
      final clean = val.trim().toUpperCase();
      if (minLen != null && clean.length < minLen) {
        throw ArgumentError('主序列号长度不能少于 $minLen 位 (推荐 10–12 位)');
      }
      if (maxLen != null && clean.length > maxLen) {
        throw ArgumentError('序列号/型号长度不能超过 $maxLen 位');
      }
      final res = await writeDualNvkeySafe(key, Uint8List.fromList(ascii.encode(clean)));
      if (!res.ok) ok = false;
      if (!res.partnerSynced) partnerOk = false;
    }

    await writeStr(YfyNvkey.serialMain, mainSerial, minLen: 10, maxLen: 12);
    await writeStr(YfyNvkey.serialLeft, leftSerial, maxLen: 18);
    await writeStr(YfyNvkey.serialRight, rightSerial, maxLen: 18);
    await writeStr(YfyNvkey.modelNumber, modelNumber, maxLen: 6);
    await writeDualNvkeySafe(YfyNvkey.appleMode, Uint8List.fromList([0x01]));
    return (ok: ok, partnerSynced: partnerOk);
  }

  Future<int?> readChimeVolumeLevel() async {
    final raw = await _safeNvkey(YfyNvkey.chimeVolume);
    if (raw == null || raw.length < 4) return null;
    if (raw[0] != 0x10 || raw[2] != 0x0F) return null;
    return raw[1].clamp(0, 15);
  }

  Future<({bool ok, bool partnerSynced})> writeChimeVolumeLevel(int level) async {
    final raw = await _safeNvkey(YfyNvkey.chimeVolume);
    if (raw == null || raw.length < 4 || raw[0] != 0x10) {
      throw StateError('当前固件未暴露标准 0xE084 提示音音量表');
    }
    final updated = Uint8List.fromList(raw);
    updated[1] = level.clamp(0, 15);
    return writeDualNvkeySafe(YfyNvkey.chimeVolume, updated);
  }

  Future<({int normalMs, int gameMs})?> readA2dpLatency() async {
    final raw = await _safeNvkey(YfyNvkey.a2dpLatency);
    if (raw == null || raw.length < 9) return null;
    final bd = ByteData.sublistView(raw);
    final normal = bd.getUint16(1, Endian.little);
    final game = bd.getUint16(5, Endian.little);
    if (normal == 0 || normal > 1000 || normal % 5 != 0) return null;
    return (normalMs: normal, gameMs: game);
  }

  Future<({bool ok, bool partnerSynced})> writeA2dpLatency({
    required int normalMs,
    required int gameMs,
  }) async {
    final raw = await _safeNvkey(YfyNvkey.a2dpLatency);
    if (raw == null || raw.length < 9) {
      throw StateError('当前固件不支持 0xE440 A2DP 延迟表调节');
    }
    final snappedNormal = ((normalMs.clamp(80, 200) / 5).round() * 5).clamp(80, 200);
    final snappedGame = ((gameMs.clamp(60, 140) / 5).round() * 5).clamp(60, 140);
    final out = Uint8List.fromList(raw);
    final bd = ByteData.sublistView(out);
    bd.setUint16(1, snappedNormal, Endian.little);
    bd.setUint16(3, snappedNormal, Endian.little);
    bd.setUint16(5, snappedGame, Endian.little);
    return writeDualNvkeySafe(YfyNvkey.a2dpLatency, out);
  }

  Future<({bool ok, bool partnerSynced})> writeDualNvkeySafe(
    int nvkey,
    Uint8List value, {
    bool syncPartner = true,
  }) async {
    if (YfyNvkey.protectedCalibrationKeys.contains(nvkey)) {
      throw StateError(
        '保护提示：NVKEY 0x${nvkey.toRadixString(16).toUpperCase()} 为出厂麦克风声学校准参数，禁止覆写。',
      );
    }
    final ok = await race.writeNvkey(nvkey, value);
    if (!ok) return (ok: false, partnerSynced: false);
    if (!syncPartner) return (ok: true, partnerSynced: false);

    final peer = await race.getPeerDestination();
    if (peer == null) return (ok: true, partnerSynced: false);
    try {
      final pOk = await race.writePeerNvkey(nvkey, value, peer);
      return (ok: true, partnerSynced: pOk);
    } catch (_) {
      return (ok: true, partnerSynced: false);
    }
  }

  Future<void> dispose() async {
    await _pushSub?.cancel();
    await _batteryCtrl.close();
    await _ancPushCtrl.close();
  }
}
