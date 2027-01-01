import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'race_protocol.dart';

class DiscoveredEarbud {
  final String id;
  final String name;
  final String address;
  final int rssi;
  final String transport; // "spp" | "ble" | "demo"
  final bool bonded;
  final bool hasAirohaUuid;

  const DiscoveredEarbud({
    required this.id,
    required this.name,
    required this.address,
    required this.rssi,
    required this.transport,
    this.bonded = false,
    this.hasAirohaUuid = false,
  });

  factory DiscoveredEarbud.fromMap(Map<dynamic, dynamic> map) {
    return DiscoveredEarbud(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? '未知蓝牙设备').toString(),
      address: (map['address'] ?? map['id'] ?? '').toString(),
      rssi: (map['rssi'] is int) ? map['rssi'] as int : -60,
      transport: (map['transport'] ?? 'auto').toString(),
      bonded: map['bonded'] == true,
      hasAirohaUuid: map['hasAirohaUuid'] == true,
    );
  }
}

class PickedBinaryFile {
  final String name;
  final Uint8List bytes;

  const PickedBinaryFile({required this.name, required this.bytes});
}

abstract class ByteTransport {
  String get kind; // "spp" | "ble" | "demo"
  String get name;
  bool get connected;

  Stream<Uint8List> get onData;
  Stream<String> get onDisconnect;

  Future<void> write(Uint8List data);
  Future<void> close();
}

/// Bridge to Android Kotlin (RFCOMM SPP + BLE GATT) & iOS Swift (CoreBluetooth BLE GATT)
/// plus native system file picker/saver.
class NativeBridge {
  static const MethodChannel _method = MethodChannel('com.tigerpods.studio/native');
  static const EventChannel _events = EventChannel('com.tigerpods.studio/rx_events');

  static Stream<Map<dynamic, dynamic>>? _sharedEvents;

  static Stream<Map<dynamic, dynamic>> get events {
    _sharedEvents ??= _events.receiveBroadcastStream().map((ev) {
      if (ev is Map) return ev;
      return <dynamic, dynamic>{};
    });
    return _sharedEvents!;
  }

  static Future<Map<String, dynamic>> getPlatformInfo() async {
    try {
      final res = await _method.invokeMethod<Map<dynamic, dynamic>>('getPlatformInfo');
      if (res != null) {
        return res.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {}
    return {
      'platform': 'web_or_desktop',
      'supportsSpp': false,
      'supportsBle': false,
    };
  }

  static Future<bool> requestPermissions() async {
    try {
      final ok = await _method.invokeMethod<bool>('requestPermissions');
      return ok ?? false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<DiscoveredEarbud>> getPairedDevices() async {
    final res = await _method.invokeMethod<List<dynamic>>('getPairedDevices');
    if (res == null) return [];
    return res
        .whereType<Map<dynamic, dynamic>>()
        .map(DiscoveredEarbud.fromMap)
        .toList();
  }

  static Future<void> startScan({String mode = 'all'}) async {
    await _method.invokeMethod('startScan', {'mode': mode});
  }

  static Future<void> stopScan() async {
    try {
      await _method.invokeMethod('stopScan');
    } catch (_) {}
  }

  static Future<NativeBluetoothTransport> connect({
    required String id,
    String transport = 'auto',
  }) async {
    final res = await _method.invokeMethod<Map<dynamic, dynamic>>('connect', {
      'id': id,
      'transport': transport,
    });
    if (res == null || res['ok'] != true) {
      throw Exception('蓝牙连接未成功建立');
    }
    final actualKind = (res['transport'] ?? transport).toString();
    final devName = (res['name'] ?? id).toString();
    return NativeBluetoothTransport(
      kind: actualKind,
      name: devName,
      channel: _method,
      eventStream: events,
    );
  }

  static Future<PickedBinaryFile?> pickFile({List<String>? extensions}) async {
    final res = await _method.invokeMethod<Map<dynamic, dynamic>>('pickFile', {
      'extensions': extensions ?? ['bin', 'fota', 'json'],
    });
    if (res == null) return null;
    final raw = res['bytes'];
    Uint8List? bytes;
    if (raw is Uint8List) {
      bytes = raw;
    } else if (raw is List<int>) {
      bytes = Uint8List.fromList(raw);
    }
    if (bytes == null) return null;
    return PickedBinaryFile(
      name: (res['name'] ?? 'firmware.bin').toString(),
      bytes: bytes,
    );
  }

  static Future<bool> saveFile({
    required String name,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
  }) async {
    final res = await _method.invokeMethod<Map<dynamic, dynamic>>('saveFile', {
      'name': name,
      'bytes': bytes,
      'data': bytes,
      'mimeType': mimeType,
    });
    return res?['saved'] == true;
  }
}

class NativeBluetoothTransport implements ByteTransport {
  @override
  final String kind;
  @override
  final String name;

  final MethodChannel channel;
  final StreamController<Uint8List> _dataCtrl = StreamController<Uint8List>.broadcast();
  final StreamController<String> _discCtrl = StreamController<String>.broadcast();
  StreamSubscription<Map<dynamic, dynamic>>? _sub;
  bool _connected = true;

  NativeBluetoothTransport({
    required this.kind,
    required this.name,
    required this.channel,
    required Stream<Map<dynamic, dynamic>> eventStream,
  }) {
    _sub = eventStream.listen((ev) {
      final type = ev['type']?.toString();
      if (type == 'rx') {
        final raw = ev['data'];
        if (raw is Uint8List) {
          _dataCtrl.add(raw);
        } else if (raw is List<int>) {
          _dataCtrl.add(Uint8List.fromList(raw));
        }
      } else if (type == 'disconnected') {
        if (_connected) {
          _connected = false;
          _discCtrl.add((ev['reason'] ?? '蓝牙已断开').toString());
        }
      }
    });
  }

  @override
  bool get connected => _connected;

  @override
  Stream<Uint8List> get onData => _dataCtrl.stream;

  @override
  Stream<String> get onDisconnect => _discCtrl.stream;

  @override
  Future<void> write(Uint8List data) async {
    if (!_connected) {
      throw StateError('蓝牙连接已关闭');
    }
    await channel.invokeMethod('write', {'data': data});
  }

  @override
  Future<void> close() async {
    _connected = false;
    await _sub?.cancel();
    _sub = null;
    try {
      await channel.invokeMethod('disconnect');
    } catch (_) {}
    await _dataCtrl.close();
    await _discCtrl.close();
  }
}

/// Hardware-accurate Airoha AB1563E (悦虎 1563E Pro3 · Project S82 · FW 31.6.82.12)
/// virtual earbud simulator speaking real binary RACE 0x05 frames.
/// Allows testing 10-band PEQ, FOTA flashing, 4MB Flash Dump, and NVKEY edits offline.
class Simulated1563EPro3Transport implements ByteTransport {
  @override
  String get kind => 'demo';

  @override
  final String name;

  bool _connected = true;
  final StreamController<Uint8List> _rxCtrl = StreamController<Uint8List>.broadcast();
  final StreamController<String> _discCtrl = StreamController<String>.broadcast();
  final RaceStreamParser _txParser = RaceStreamParser();

  // Simulated YFY settings array (38 bytes) matching real 1563E Pro3 (S82)
  final Uint8List _yfySettings = Uint8List(38);
  final Map<int, Uint8List> _agentNvkeys = {};
  final Map<int, Uint8List> _partnerNvkeys = {};

  // Simulated FOTA staging partitions (2 MB window @ 0x00200000 inside 4 MB flash)
  static const int fotaPartStart = 0x00200000;
  static const int fotaPartLength = 0x00180000;
  final Map<int, Uint8List> _agentFlashPages = {};
  final Map<int, Uint8List> _partnerFlashPages = {};

  int _activeEqGroup = 1;

  Simulated1563EPro3Transport({
    this.name = '悦虎 1563E Pro3 (S82 虚拟真机)',
  }) {
    _initHardwareState();
  }

  void _initHardwareState() {
    for (int i = 0; i < _yfySettings.length; i++) {
      _yfySettings[i] = 0;
    }
    _yfySettings[0] = 0x0A; // GET_SETTINGS sub-opcode
    _yfySettings[1] = 1; // In-ear detection ON
    _yfySettings[2] = 1; // Hey Siri ON
    _yfySettings[3] = 0; // iOS Popup ON (0 = enabled, 1 = disabled)
    _yfySettings[4] = 2; // Double tap L
    _yfySettings[5] = 1; // Double tap R
    _yfySettings[6] = 1; // Press L: ANC / Transparency
    _yfySettings[7] = 1; // Press R: ANC / Transparency
    _yfySettings[8] = 1; // ANC scene: 1 = Traffic
    _yfySettings[9] = 2; // ANC mode: 2 = ANC On
    _yfySettings[10] = 0x40; // 4 presets, preset 0 active
    _yfySettings[11] = 0; // Game mode OFF
    _yfySettings[12] = 2; // Triple tap L
    _yfySettings[13] = 3; // Triple tap R
    _yfySettings[14] = 1; // Five tap L
    _yfySettings[15] = 1; // Five tap R
    _yfySettings[16] = 1; // Wind noise reduction ON
    _yfySettings[17] = 75; // Press sensitivity L
    _yfySettings[18] = 75; // Press sensitivity R
    _yfySettings[19] = 0x11; // Medium press speed & hold duration
    _yfySettings[20] = 2; // Spatial Head Tracking ON
    _yfySettings[21] = 0; // EMP Smart switch
    _yfySettings[22] = 1; // Wind sensitivity Medium
    _yfySettings[23] = 1; // Case chime ON
    _yfySettings[26] = 0; // End call: Press Once
    _yfySettings[28] = 1; // Adaptive ANC ON
    _yfySettings[29] = 1; // Vivid Transparency ON
    _yfySettings[30] = 1; // Touch while worn ON
    _yfySettings[31] = 40; // In-ear sensitivity L
    _yfySettings[32] = 40; // In-ear sensitivity R
    _yfySettings[33] = 1; // Conversation awareness ON
    _yfySettings[34] = 0x10; // Head gestures ON (nod accept)
    _yfySettings[35] = 1; // Left/Right adapt ON
    _yfySettings[36] = 1; // EMP Multipoint ON (1 = on, 2 = off)
    _yfySettings[37] = 4; // 4 custom EQ slots

    void seedBoth(int key, List<int> bytes) {
      _agentNvkeys[key] = Uint8List.fromList(bytes);
      _partnerNvkeys[key] = Uint8List.fromList(bytes);
    }

    seedBoth(0x1002, ascii.encode('AB1563E\x00'));
    seedBoth(0xFC06, ascii.encode('31.6.82.12'));
    seedBoth(0xFB00, [0x01]); // Apple mode ON
    seedBoth(0xFB01, ascii.encode('GX9K31563E')); // 10-char main serial
    seedBoth(0xFB02, ascii.encode('A3059')); // AirPods Pro model
    seedBoth(0xFB17, ascii.encode('H3KL91563EL0')); // Left serial (12 chars)
    seedBoth(0xFB18, ascii.encode('H3KL91563ER0')); // Right serial (12 chars)
    seedBoth(0xF203, utf8.encode('AirPods Pro'));
    seedBoth(0xF202, utf8.encode('AirPods Pro'));
    seedBoth(0x3901, utf8.encode('AirPods Pro'));
    seedBoth(0xF2B5, [0x00, 0x01]); // Left bud is Agent

    // AB1562/AB1563 PEQ AudioPath NVKEY (0xF233 -> path 0 maps to 0xF234)
    seedBoth(0xF233, [0x01, 0x00, 0x00, 0x00, 0x34, 0xF2]);
    // AB1562/AB1563 PEQ Subset Group table (0xF234: 2 built-in groups 0xF260, 0xF261)
    seedBoth(0xF234, [
      0x02, 0x00,
      0x01, 0x00, 0x00, 0x00, 0x60, 0xF2,
      0x01, 0x00, 0x00, 0x00, 0x61, 0xF2,
    ]);

    // Chime volume NVKEY 0xE084 (level 11 of 15)
    seedBoth(0xE084, [
      0x10, 0x0B, 0x0F, 0x00,
      0x00, 0x07, 0x0D, 0x14,
      0x1B, 0x21, 0x28, 0x2F,
      0x35, 0x3C, 0x43, 0x49,
      0x50, 0x57, 0x5D, 0x64,
    ]);

    // A2DP latency NVKEY 0xE440 (normal 140ms, game 85ms)
    seedBoth(0xE440, [
      0x00,
      0x8C, 0x00,
      0x8C, 0x00,
      0x55, 0x00,
      0x8C, 0x00,
      0xF0, 0x00,
      0xF0, 0x00,
      0xF0, 0x00,
      0xF0, 0x00,
      0xBE, 0x00,
      0x90, 0x01,
    ]);
  }

  @override
  bool get connected => _connected;

  @override
  Stream<Uint8List> get onData => _rxCtrl.stream;

  @override
  Stream<String> get onDisconnect => _discCtrl.stream;

  void _emitFrame(int cmd, Uint8List payload, {int type = raceTypeResponse, int head = raceHead}) {
    if (!_connected) return;
    final frame = buildRaceFrame(cmd, payload: payload, type: type, head: head);
    Future.microtask(() {
      if (_connected && !_rxCtrl.isClosed) {
        _rxCtrl.add(frame);
      }
    });
  }

  @override
  Future<void> write(Uint8List data) async {
    if (!_connected) throw StateError('虚拟耳机已断开');
    final frames = _txParser.feed(data);
    for (final f in frames) {
      _handleFrame(f, isPartner: false);
    }
  }

  void _handleFrame(RaceFrame f, {required bool isPartner}) {
    final nvMap = isPartner ? _partnerNvkeys : _agentNvkeys;
    final flashMap = isPartner ? _partnerFlashPages : _agentFlashPages;

    void sendReply(int cmd, List<int> payload, {int type = raceTypeResponse}) {
      final inner = buildRaceFrame(cmd, payload: Uint8List.fromList(payload), type: type);
      if (isPartner) {
        // Wrap in 0x0D01 Indication from AWS peer (type=5, id=6)
        final wrapped = Uint8List(2 + inner.length);
        wrapped[0] = awsPeerType;
        wrapped[1] = 0x06;
        wrapped.setRange(2, wrapped.length, inner);
        _emitFrame(RaceCmd.relayPassToDst, wrapped, type: raceTypeIndication);
      } else {
        _emitFrame(cmd, Uint8List.fromList(payload), type: type);
      }
    }

    switch (f.cmd) {
      case RaceCmd.relayGetAvaDst:
        sendReply(RaceCmd.relayGetAvaDst, [awsPeerType, 0x06]);
        break;

      case RaceCmd.relayPassToDst:
        if (f.payload.length >= 8) {
          // ACK the relay request first, then process inner frame on partner
          final innerBytes = f.payload.sublist(2);
          final innerFrames = RaceStreamParser().feed(innerBytes);
          for (final inf in innerFrames) {
            _handleFrame(inf, isPartner: true);
          }
        } else {
          sendReply(RaceCmd.relayPassToDst, [0x01]);
        }
        break;

      case RaceCmd.yfyVendor:
        if (f.payload.isEmpty) break;
        final sub = f.payload[0];
        if (sub == 0x09) {
          // CHECK_DEVICE response: projectId=82 (S82), flags1=0xBF (new proto + battery + game + fiveTap + wind + siri),
          // chipModel=0x63, caseVer=2, flags2=0x1F (pressSens + timing + emp + windSens + popup),
          // R=96%, L=98%, Case=85% charging (0x80 | 85), status=0x85 (left primary + pair=5)
          sendReply(RaceCmd.yfyVendor, [
            0x09, 82, 0xBF, 0x00, 0x00, 0x63, 0x02, 0x1F, 0x00,
            96, 98, 0x80 | 85, 0x85,
          ]);
        } else if (sub == 0x0A) {
          sendReply(RaceCmd.yfyVendor, _yfySettings.toList());
        } else if (sub == 0x0F && f.payload.length >= 5) {
          final id = f.payload[1];
          final val = f.payload[4];
          if (id > 0 && id < _yfySettings.length) {
            _yfySettings[id] = val;
          }
          sendReply(RaceCmd.yfyVendor, [0x0F, id, 0x00]);
        } else if (sub == 0x0B && f.payload.length >= 10) {
          for (int i = 1; i < f.payload.length && i < _yfySettings.length; i++) {
            _yfySettings[i] = f.payload[i];
          }
          sendReply(RaceCmd.yfyVendor, [0x0B, 0x00]);
        }
        break;

      case RaceCmd.nvkeyRead:
        if (f.payload.length >= 2) {
          final key = f.payload[0] | (f.payload[1] << 8);
          final val = nvMap[key] ?? Uint8List(0);
          final out = Uint8List(2 + val.length);
          out[0] = val.length & 0xFF;
          out[1] = (val.length >> 8) & 0xFF;
          out.setRange(2, out.length, val);
          sendReply(RaceCmd.nvkeyRead, out);
        }
        break;

      case RaceCmd.nvkeyWrite:
        if (f.payload.length >= 2) {
          final key = f.payload[0] | (f.payload[1] << 8);
          nvMap[key] = Uint8List.fromList(f.payload.sublist(2));
          sendReply(RaceCmd.nvkeyWrite, [0x00]);
        }
        break;

      case RaceCmd.getSdkVersion:
        sendReply(RaceCmd.getSdkVersion, ascii.encode('\x14IoT_SDK_AB1563E_v3.6.2\x00'));
        break;

      case RaceCmd.getBuildInfo:
        sendReply(
          RaceCmd.getBuildInfo,
          ascii.encode('AB1563E_S82_PRO3\x00YFY_TIGER_2026_11\x00'),
        );
        break;

      case RaceCmd.getAudioChannel:
        sendReply(RaceCmd.getAudioChannel, [0x00, isPartner ? 0x01 : 0x00]);
        break;

      case RaceCmd.twsGetBattery:
        final role = f.payload.isNotEmpty ? f.payload[0] : 0;
        sendReply(RaceCmd.twsGetBattery, [0x00]);
        sendReply(
          RaceCmd.twsGetBattery,
          [0x00, role, role == 0 ? 98 : 96],
          type: raceTypeIndication,
        );
        break;

      case RaceCmd.fotaGetVersion:
        final ver = ascii.encode('31.6.82.12');
        sendReply(
          RaceCmd.fotaGetVersion,
          [0x00, 0x01, 0xFF, ver.length, ...ver],
          type: raceTypeIndication,
        );
        break;

      case RaceCmd.fotaGetAeInfo:
        final info = Uint8List(49);
        final comp = ascii.encode('S82_cc pro3');
        final mod = ascii.encode(isPartner ? 'AB1563E_PRO3_R' : 'AB1563E_PRO3_L');
        info.setRange(9, 9 + comp.length, comp);
        info.setRange(29, 29 + mod.length, mod);
        sendReply(
          RaceCmd.fotaGetAeInfo,
          [0x00, 0x01, 0xFF, info.length, ...info],
          type: raceTypeIndication,
        );
        break;

      case RaceCmd.dspRealtimePeq:
      case RaceCmd.dspRealtimeAnc:
      case RaceCmd.findMe:
        sendReply(f.cmd, [0x00]);
        break;

      case RaceCmd.hostAudioMmiSetEnum:
        if (f.payload.length >= 3) {
          _activeEqGroup = f.payload[2];
        }
        sendReply(RaceCmd.hostAudioMmiSetEnum, [0x00, 0x00, 0x00]);
        break;

      case RaceCmd.hostAudioMmiGetEnum:
        sendReply(RaceCmd.hostAudioMmiGetEnum, [0x00, 0x00, 0x00, _activeEqGroup]);
        break;

      case RaceCmd.storagePageRead:
        // Request layout: [storageType, pageCount(1), addr LE32]
        int addr = 0;
        int storage = 0;
        if (f.payload.length >= 6) {
          storage = f.payload[0];
          final bd = ByteData.sublistView(f.payload);
          addr = bd.getUint32(2, Endian.little);
        }
        final page = flashMap[addr] ?? _synthesizeFlashPage(addr);
        final resp = Uint8List(8 + 256);
        resp[0] = 0x00; // status OK
        resp[1] = storage;
        resp[2] = 0x00;
        resp[3] = 0x01;
        ByteData.sublistView(resp).setUint32(4, addr, Endian.little);
        resp.setRange(8, 8 + 256, page);
        sendReply(RaceCmd.storagePageRead, resp);
        break;

      case RaceCmd.fotaPartitionInfo:
        // 13-byte libfota1562 response: [status=0, count=1, rcpt=0, partId=0, storage=0, addr LE32, len LE32]
        final p = Uint8List(13);
        p[0] = 0x00;
        p[1] = 0x01;
        p[2] = isPartner ? 0x01 : 0x00;
        p[3] = 0x00;
        p[4] = 0x00;
        final bd = ByteData.sublistView(p);
        bd.setUint32(5, fotaPartStart, Endian.little);
        bd.setUint32(9, fotaPartLength, Endian.little);
        sendReply(RaceCmd.fotaPartitionInfo, p, type: raceTypeIndication);
        break;

      case RaceCmd.fotaStart:
      case RaceCmd.fotaStartTransaction:
      case RaceCmd.storageLockUnlock:
      case RaceCmd.fotaWriteState:
        sendReply(f.cmd, [0x00], type: raceTypeIndication);
        break;

      case RaceCmd.storagePartitionErase:
        // [count=1, rcpt, storage, addr LE32, len LE32]
        int addr = 0;
        if (f.payload.length >= 11) {
          addr = ByteData.sublistView(f.payload).getUint32(3, Endian.little);
          for (int off = 0; off < 4096; off += 256) {
            flashMap.remove(addr + off);
          }
        }
        final er = Uint8List(8);
        er[0] = 0x00;
        ByteData.sublistView(er).setUint32(4, addr, Endian.little);
        sendReply(RaceCmd.storagePartitionErase, er, type: raceTypeIndication);
        break;

      case RaceCmd.storagePageProgram:
        // [storage, pageCount, {crc8, addr LE32, 256B} * count]
        if (f.payload.length >= 2 + 261) {
          final storage = f.payload[0];
          final count = f.payload[1];
          int firstAddr = 0;
          bool crcValid = true;
          for (int i = 0; i < count; i++) {
            final base = 2 + i * 261;
            if (base + 261 > f.payload.length) break;
            final crc = f.payload[base];
            final addr = ByteData.sublistView(f.payload).getUint32(base + 1, Endian.little);
            if (i == 0) firstAddr = addr;
            final pageData = Uint8List.fromList(f.payload.sublist(base + 5, base + 261));
            if (crc8Airoha(pageData) != crc) {
              crcValid = false;
              break;
            }
            flashMap[addr] = pageData;
          }
          final pr = Uint8List(7);
          pr[0] = crcValid ? 0x00 : 0x0A;
          pr[1] = storage;
          pr[2] = crcValid ? count : 0;
          ByteData.sublistView(pr).setUint32(3, firstAddr, Endian.little);
          sendReply(RaceCmd.storagePageProgram, pr, type: raceTypeResponse);
        }
        break;

      case RaceCmd.fotaIntegrityCheck:
        sendReply(RaceCmd.fotaIntegrityCheck, [0x00, 0x01, 0x00], type: raceTypeIndication);
        break;

      case RaceCmd.fotaCommit:
      case RaceCmd.fotaTwsCommit:
        sendReply(f.cmd, [0x00], type: raceTypeResponse);
        break;

      default:
        sendReply(f.cmd, [0x00]);
    }
  }

  Uint8List _synthesizeFlashPage(int addr) {
    final page = Uint8List(256);
    if (addr == 0) {
      final header = ascii.encode('AIROHA_AB1563E_4MB_FLASH_PTBL_S82_PRO3');
      page.setRange(0, header.length, header);
    } else if (addr >= 0x001A6000 && addr < 0x00242000) {
      final rofs = ascii.encode('ROFS_VP_CHIME_48KHZ_PAGE_0x${addr.toRadixString(16).toUpperCase()}');
      page.setRange(0, rofs.length, rofs);
    } else {
      for (int i = 0; i < 256; i++) {
        page[i] = ((addr >> 8) + i) & 0xFF;
      }
    }
    return page;
  }

  @override
  Future<void> close() async {
    _connected = false;
    await _rxCtrl.close();
    await _discCtrl.close();
  }
}
