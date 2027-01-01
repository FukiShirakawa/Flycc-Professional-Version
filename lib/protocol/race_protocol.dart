import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'native_transport.dart';

const int raceHead = 0x05;
const int raceHeadFota = 0x15;
const int raceTypeRequest = 0x5A;
const int raceTypeResponse = 0x5B;
const int raceTypeIndication = 0x5D;
const int awsPeerType = 0x05;

class RaceCmd {
  static const int getSdkVersion = 0x0301;
  static const int storagePageProgram = 0x0402;
  static const int storagePageRead = 0x0403;
  static const int storagePartitionErase = 0x0404;
  static const int storageLockUnlock = 0x0430;
  static const int storagePartitionSha256 = 0x0431;
  static const int storageDualErase = 0x0432;
  static const int flashSetProtectBit = 0x0702;
  static const int hostAudioMmiSetEnum = 0x0900;
  static const int hostAudioMmiGetEnum = 0x0901;
  static const int nvkeyRead = 0x0A00;
  static const int nvkeyWrite = 0x0A01;
  static const int nvkeyReclaim = 0x0A03;
  static const int getBattery = 0x0C02;
  static const int getAudioChannel = 0x0CD4;
  static const int twsGetBattery = 0x0CD6;
  static const int relayGetAvaDst = 0x0D00;
  static const int relayPassToDst = 0x0D01;
  static const int dspRealtimePeq = 0x0E03;
  static const int dspRealtimeAnc = 0x0E06;
  static const int fotaPartitionInfo = 0x1C00;
  static const int fotaIntegrityCheck = 0x1C01;
  static const int fotaCommit = 0x1C02;
  static const int fotaStop = 0x1C03;
  static const int fotaQueryState = 0x1C04;
  static const int fotaWriteState = 0x1C06;
  static const int fotaGetVersion = 0x1C07;
  static const int fotaStart = 0x1C08;
  static const int fotaGetAeInfo = 0x1C09;
  static const int fotaStartTransaction = 0x1C0A;
  static const int fotaTwsStartTransaction = 0x1C10;
  static const int fotaTwsCommit = 0x1C11;
  static const int fotaTwsQueryState = 0x1C12;
  static const int fotaTwsWriteState = 0x1C13;
  static const int fotaTwsQueryPartition = 0x1C14;
  static const int getBuildInfo = 0x1E08;
  static const int yfyVendor = 0x2100;
  static const int findMe = 0x2C01;
}

class PeerDestination {
  final int type;
  final int id;

  const PeerDestination({required this.type, required this.id});

  @override
  String toString() => 'Peer(type=$type, id=$id)';
}

class RaceFrame {
  final int head;
  final int type;
  final int cmd;
  final Uint8List payload;
  final Uint8List raw;

  const RaceFrame({
    required this.head,
    required this.type,
    required this.cmd,
    required this.payload,
    required this.raw,
  });
}

class PacketLogEntry {
  final DateTime timestamp;
  final String dir; // "TX" | "RX"
  final int cmd;
  final int type;
  final String hex;

  const PacketLogEntry({
    required this.timestamp,
    required this.dir,
    required this.cmd,
    required this.type,
    required this.hex,
  });
}

Uint8List buildRaceFrame(
  int cmd, {
  Uint8List? payload,
  int type = raceTypeRequest,
  int head = raceHead,
}) {
  final body = payload ?? Uint8List(0);
  final length = 2 + body.length;
  final out = Uint8List(6 + body.length);
  out[0] = head & 0xFF;
  out[1] = type & 0xFF;
  out[2] = length & 0xFF;
  out[3] = (length >> 8) & 0xFF;
  out[4] = cmd & 0xFF;
  out[5] = (cmd >> 8) & 0xFF;
  out.setRange(6, out.length, body);
  return out;
}

Uint8List buildReadNvkeyFrame(int nvkey, {int maxLen = 1000}) {
  final payload = Uint8List.fromList([
    nvkey & 0xFF,
    (nvkey >> 8) & 0xFF,
    maxLen & 0xFF,
    (maxLen >> 8) & 0xFF,
  ]);
  return buildRaceFrame(RaceCmd.nvkeyRead, payload: payload);
}

Uint8List buildWriteNvkeyFrame(int nvkey, Uint8List value) {
  final payload = Uint8List(2 + value.length);
  payload[0] = nvkey & 0xFF;
  payload[1] = (nvkey >> 8) & 0xFF;
  payload.setRange(2, payload.length, value);
  return buildRaceFrame(RaceCmd.nvkeyWrite, payload: payload);
}

Uint8List buildRelayFrame(Uint8List inner, PeerDestination peer) {
  final payload = Uint8List(2 + inner.length);
  payload[0] = peer.type & 0xFF;
  payload[1] = peer.id & 0xFF;
  payload.setRange(2, payload.length, inner);
  return buildRaceFrame(RaceCmd.relayPassToDst, payload: payload);
}

String toHex(Uint8List bytes, {String separator = ''}) {
  final sb = StringBuffer();
  for (int i = 0; i < bytes.length; i++) {
    if (i > 0 && separator.isNotEmpty) sb.write(separator);
    sb.write(bytes[i].toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString();
}

Uint8List fromHex(String hex) {
  final clean = hex.replaceAll(RegExp(r'[\s:,-]+'), '').replaceAll('0x', '').replaceAll('0X', '');
  if (clean.length.isOdd) {
    throw const FormatException('十六进制字符串长度必须为偶数');
  }
  final out = Uint8List(clean.length ~/ 2);
  for (int i = 0; i < out.length; i++) {
    out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

/// Airoha FOTA page CRC-8 (`com.airoha.libutils.CRC8`):
/// Polynomial 0x31, init 0x00, followed by 8-bit bit-reversal (`ByteReverse_Table`).
/// Essential for `0x0402 STORAGE_PAGE_PROGRAM` on AB1563E / AB1562 / AB157x.
final Uint8List _crc8Table = () {
  final table = Uint8List(256);
  for (int i = 0; i < 256; i++) {
    int crc = i;
    for (int bit = 0; bit < 8; bit++) {
      crc = (crc & 0x80) != 0 ? ((crc << 1) ^ 0x31) & 0xFF : (crc << 1) & 0xFF;
    }
    table[i] = crc;
  }
  return table;
}();

const List<int> _nibbleReverse = [
  0, 8, 4, 12, 2, 10, 6, 14, 1, 9, 5, 13, 3, 11, 7, 15,
];

int crc8Airoha(Uint8List data) {
  int crc = 0;
  for (int i = 0; i < data.length; i++) {
    crc = _crc8Table[(crc ^ data[i]) & 0xFF];
  }
  return (_nibbleReverse[crc >> 4] | (_nibbleReverse[crc & 0x0F] << 4)) & 0xFF;
}

/// Stateful streaming RACE frame parser tolerating fragmented RFCOMM/BLE chunks.
class RaceStreamParser {
  final List<int> _buf = [];

  List<RaceFrame> feed(Uint8List chunk) {
    _buf.addAll(chunk);
    final frames = <RaceFrame>[];

    while (_buf.length >= 6) {
      final h = _buf[0];
      final t = _buf[1];
      if ((h != raceHead && h != raceHeadFota) ||
          (t != raceTypeRequest && t != raceTypeResponse && t != raceTypeIndication)) {
        _buf.removeAt(0);
        continue;
      }
      final length = _buf[2] | (_buf[3] << 8);
      if (length < 2 || length > 4096) {
        _buf.removeAt(0);
        continue;
      }
      final total = 4 + length;
      if (_buf.length < total) {
        break;
      }
      final raw = Uint8List.fromList(_buf.sublist(0, total));
      _buf.removeRange(0, total);
      final cmd = raw[4] | (raw[5] << 8);
      frames.add(
        RaceFrame(
          head: raw[0],
          type: raw[1],
          cmd: cmd,
          payload: Uint8List.fromList(raw.sublist(6)),
          raw: raw,
        ),
      );
    }

    if (_buf.length > 8192) {
      _buf.removeRange(0, _buf.length - 4096);
    }
    return frames;
  }

  void reset() => _buf.clear();
}

String? decodePrintableAscii(Uint8List bytes) {
  int end = bytes.length;
  while (end > 0 && (bytes[end - 1] == 0 || bytes[end - 1] == 0xFF)) {
    end--;
  }
  if (end == 0) return null;
  final sb = StringBuffer();
  for (int i = 0; i < end; i++) {
    final b = bytes[i];
    if (b >= 32 && b < 127) sb.writeCharCode(b);
  }
  final s = sb.toString().trim();
  return s.isEmpty ? null : s;
}

List<String> parseNullStrings(Uint8List payload, {bool stripLeadingLen = false}) {
  Uint8List slice = payload;
  if (stripLeadingLen && slice.length >= 2) {
    final prefix = slice[0];
    final rest = slice.sublist(1);
    int trimmed = rest.length;
    while (trimmed > 0 && rest[trimmed - 1] == 0) {
      trimmed--;
    }
    if (prefix == rest.length || prefix == trimmed || prefix == trimmed + 1) {
      slice = rest;
    }
  }
  final out = <String>[];
  int start = 0;
  for (int i = 0; i <= slice.length; i++) {
    if (i == slice.length || slice[i] == 0) {
      if (i > start) {
        final s = utf8.decode(slice.sublist(start, i), allowMalformed: true).trim();
        if (s.isNotEmpty) out.add(s);
      }
      start = i + 1;
    }
  }
  return out;
}

class FotaAeInfo1562 {
  final String? companyName;
  final String? moduleName;

  const FotaAeInfo1562({this.companyName, this.moduleName});
}

String? parseFotaVersion1562Payload(Uint8List payload) {
  if (payload.length < 5 || payload[0] != 0) return null;
  if (payload[1] == 1) {
    final len = payload[3];
    if (len > 0 && 4 + len <= payload.length) {
      return decodePrintableAscii(payload.sublist(4, 4 + len));
    }
  }
  return null;
}

FotaAeInfo1562? parseFotaAeInfo1562Payload(Uint8List payload) {
  if (payload.length < 5 || payload[0] != 0) return null;
  final len = payload[3];
  if (len == 0 || 4 + len > payload.length) return null;
  final info = payload.sublist(4, 4 + len);
  if (info.length > 20) {
    final comp = info.length >= 29
        ? decodePrintableAscii(info.sublist(9, 29))
        : decodePrintableAscii(info.sublist(9));
    final mod = info.length > 29
        ? decodePrintableAscii(info.sublist(29, info.length < 49 ? info.length : 49))
        : null;
    if (comp == null && mod == null) return null;
    return FotaAeInfo1562(companyName: comp, moduleName: mod);
  }
  final mod = decodePrintableAscii(info);
  return mod != null ? FotaAeInfo1562(moduleName: mod) : null;
}

class _RaceWaiter {
  final bool Function(RaceFrame) match;
  final Completer<RaceFrame> completer;
  final Timer timer;

  _RaceWaiter({required this.match, required this.completer, required this.timer});
}

/// Asynchronous serialized RACE protocol client with partner relay (`0x0D01`),
/// NVKEY read/write, chip/channel detection, and live packet logging.
class RaceClient {
  final ByteTransport transport;
  final RaceStreamParser _parser = RaceStreamParser();
  final List<_RaceWaiter> _waiters = [];

  final StreamController<RaceFrame> _frameCtrl = StreamController<RaceFrame>.broadcast();
  final StreamController<PacketLogEntry> _logCtrl = StreamController<PacketLogEntry>.broadcast();

  StreamSubscription<Uint8List>? _dataSub;
  StreamSubscription<String>? _discSub;
  Future<void> _serialQueue = Future.value();

  RaceClient(this.transport) {
    _dataSub = transport.onData.listen((chunk) {
      final frames = _parser.feed(chunk);
      for (final f in frames) {
        _emitLog('RX', f.cmd, f.type, f.raw);
        if (!_frameCtrl.isClosed) _frameCtrl.add(f);
        for (int i = 0; i < _waiters.length; i++) {
          final w = _waiters[i];
          if (w.match(f)) {
            _waiters.removeAt(i);
            w.timer.cancel();
            if (!w.completer.isCompleted) w.completer.complete(f);
            break;
          }
        }
      }
    });
    _discSub = transport.onDisconnect.listen((reason) {
      _failAllWaiters(StateError(reason));
    });
  }

  Stream<RaceFrame> get onFrame => _frameCtrl.stream;
  Stream<PacketLogEntry> get onLog => _logCtrl.stream;

  void _emitLog(String dir, int cmd, int type, Uint8List raw) {
    if (_logCtrl.isClosed) return;
    // Truncate huge 256B page payloads in UI log so scrolling stays snappy
    final shown = raw.length > 48
        ? '${toHex(raw.sublist(0, 14))}...(${raw.length}B)'
        : toHex(raw);
    _logCtrl.add(
      PacketLogEntry(
        timestamp: DateTime.now(),
        dir: dir,
        cmd: cmd,
        type: type,
        hex: shown,
      ),
    );
  }

  void _failAllWaiters(Object error) {
    while (_waiters.isNotEmpty) {
      final w = _waiters.removeLast();
      w.timer.cancel();
      if (!w.completer.isCompleted) {
        w.completer.completeError(error);
      }
    }
  }

  Future<T> _enqueue<T>(Future<T> Function() task) {
    final completer = Completer<T>();
    _serialQueue = _serialQueue.then((_) async {
      try {
        final res = await task();
        completer.complete(res);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<void> sendRaw(Uint8List frame) async {
    if (frame.length >= 6) {
      final cmd = frame[4] | (frame[5] << 8);
      _emitLog('TX', cmd, frame[1], frame);
    }
    await transport.write(frame);
  }

  Future<RaceFrame> request(
    Uint8List frame,
    bool Function(RaceFrame) match, {
    int timeoutMs = 2500,
  }) {
    return _enqueue(() async {
      if (!transport.connected) {
        throw StateError('蓝牙已断开连接');
      }
      final completer = Completer<RaceFrame>();
      late final _RaceWaiter waiter;
      final timer = Timer(Duration(milliseconds: timeoutMs), () {
        _waiters.remove(waiter);
        if (!completer.isCompleted) {
          final cmdHex = frame.length >= 6
              ? '0x${(frame[4] | (frame[5] << 8)).toRadixString(16).toUpperCase().padLeft(4, '0')}'
              : 'RACE';
          completer.completeError(TimeoutException('等待耳机响应超时 ($cmdHex, ${timeoutMs}ms)'));
        }
      });
      waiter = _RaceWaiter(match: match, completer: completer, timer: timer);
      _waiters.add(waiter);
      try {
        await sendRaw(frame);
      } catch (e) {
        _waiters.remove(waiter);
        timer.cancel();
        rethrow;
      }
      return completer.future;
    });
  }

  Future<Uint8List?> readNvkey(int nvkey, {int timeoutMs = 1800}) async {
    final resp = await request(
      buildReadNvkeyFrame(nvkey),
      (f) => f.cmd == RaceCmd.nvkeyRead && f.type == raceTypeResponse,
      timeoutMs: timeoutMs,
    );
    if (resp.payload.length < 2) return null;
    final len = resp.payload[0] | (resp.payload[1] << 8);
    if (len == 0 || resp.payload.length < 2 + len) return Uint8List(0);
    return Uint8List.fromList(resp.payload.sublist(2, 2 + len));
  }

  Future<bool> writeNvkey(int nvkey, Uint8List value, {int timeoutMs = 2200}) async {
    final resp = await request(
      buildWriteNvkeyFrame(nvkey, value),
      (f) => f.cmd == RaceCmd.nvkeyWrite && f.type == raceTypeResponse,
      timeoutMs: timeoutMs,
    );
    return resp.payload.isNotEmpty && resp.payload[0] == 0;
  }

  Future<PeerDestination?> getPeerDestination({int timeoutMs = 1500}) async {
    try {
      final resp = await request(
        buildRaceFrame(RaceCmd.relayGetAvaDst),
        (f) => f.cmd == RaceCmd.relayGetAvaDst && f.type == raceTypeResponse,
        timeoutMs: timeoutMs,
      );
      for (int i = 0; i + 1 < resp.payload.length; i += 2) {
        if (resp.payload[i] == awsPeerType) {
          return PeerDestination(type: resp.payload[i], id: resp.payload[i + 1]);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<RaceFrame> relayRaceFrame(
    Uint8List inner,
    PeerDestination peer, {
    required int expectedInnerCmd,
    int? expectedInnerType,
    int timeoutMs = 5000,
    bool Function(RaceFrame)? matchInner,
  }) async {
    final wrapped = buildRelayFrame(inner, peer);
    final resp = await request(
      wrapped,
      (f) {
        if (f.cmd != RaceCmd.relayPassToDst) return false;
        final p = f.payload;
        if (f.type == raceTypeResponse) {
          return p.length == 1 && p[0] != 0;
        }
        if (f.type != raceTypeIndication || p.length < 8) return false;
        if (p[0] != peer.type || p[1] != peer.id) return false;
        if (p[2] != raceHead && p[2] != raceHeadFota) return false;
        final innerType = p[3];
        if (expectedInnerType != null && innerType != expectedInnerType) return false;
        if (expectedInnerType == null && innerType == raceTypeRequest) return false;
        final innerLen = p[4] | (p[5] << 8);
        if (innerLen < 2 || p.length < 6 + innerLen) return false;
        final innerCmd = p[6] | (p[7] << 8);
        if (innerCmd != expectedInnerCmd) return false;
        if (matchInner != null) {
          final innerRaw = Uint8List.fromList(p.sublist(2, 6 + innerLen));
          final candidate = RaceFrame(
            head: innerRaw[0],
            type: innerType,
            cmd: innerCmd,
            payload: Uint8List.fromList(innerRaw.sublist(6)),
            raw: innerRaw,
          );
          return matchInner(candidate);
        }
        return true;
      },
      timeoutMs: timeoutMs,
    );

    if (resp.type == raceTypeResponse) {
      throw StateError('副耳中继拒绝请求 (status=0x${resp.payload[0].toRadixString(16)})');
    }
    final innerLen = resp.payload[4] | (resp.payload[5] << 8);
    final innerRaw = Uint8List.fromList(resp.payload.sublist(2, 6 + innerLen));
    return RaceFrame(
      head: innerRaw[0],
      type: innerRaw[1],
      cmd: innerRaw[4] | (innerRaw[5] << 8),
      payload: Uint8List.fromList(innerRaw.sublist(6)),
      raw: innerRaw,
    );
  }

  Future<Uint8List?> readPeerNvkey(int nvkey, PeerDestination peer, {int timeoutMs = 2500}) async {
    final inner = await relayRaceFrame(
      buildReadNvkeyFrame(nvkey),
      peer,
      expectedInnerCmd: RaceCmd.nvkeyRead,
      expectedInnerType: raceTypeResponse,
      timeoutMs: timeoutMs,
    );
    if (inner.payload.length < 2) return null;
    final len = inner.payload[0] | (inner.payload[1] << 8);
    if (len == 0 || inner.payload.length < 2 + len) return Uint8List(0);
    return Uint8List.fromList(inner.payload.sublist(2, 2 + len));
  }

  Future<bool> writePeerNvkey(int nvkey, Uint8List value, PeerDestination peer, {int timeoutMs = 3000}) async {
    final inner = await relayRaceFrame(
      buildWriteNvkeyFrame(nvkey, value),
      peer,
      expectedInnerCmd: RaceCmd.nvkeyWrite,
      expectedInnerType: raceTypeResponse,
      timeoutMs: timeoutMs,
    );
    return inner.payload.isNotEmpty && inner.payload[0] == 0;
  }

  Future<String?> getSdkVersion() async {
    try {
      final resp = await request(
        buildRaceFrame(RaceCmd.getSdkVersion),
        (f) => f.cmd == RaceCmd.getSdkVersion,
        timeoutMs: 1500,
      );
      final list = parseNullStrings(resp.payload, stripLeadingLen: true);
      return list.isNotEmpty ? list.first : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<String>> getBuildInfo() async {
    try {
      final resp = await request(
        buildRaceFrame(RaceCmd.getBuildInfo),
        (f) => f.cmd == RaceCmd.getBuildInfo,
        timeoutMs: 1500,
      );
      return parseNullStrings(resp.payload);
    } catch (_) {
      return [];
    }
  }

  Future<String?> readChipName({int timeoutMs = 1500}) async {
    try {
      final raw = await readNvkey(0x1002, timeoutMs: timeoutMs);
      if (raw != null && raw.isNotEmpty) {
        final s = parseNullStrings(raw);
        if (s.isNotEmpty) return s.first;
      }
    } catch (_) {}
    final build = await getBuildInfo();
    final reg = RegExp(r'\b(AB15\w+|MT\d+\w*)\b', caseSensitive: false);
    for (final line in build) {
      final m = reg.firstMatch(line);
      if (m != null) return m.group(0)!.toUpperCase();
    }
    return null;
  }

  Future<String?> getFotaVersion1562({int timeoutMs = 1500}) async {
    try {
      final resp = await request(
        buildRaceFrame(RaceCmd.fotaGetVersion, payload: Uint8List.fromList([0x01, 0xFF])),
        (f) => f.cmd == RaceCmd.fotaGetVersion && f.type == raceTypeIndication,
        timeoutMs: timeoutMs,
      );
      return parseFotaVersion1562Payload(resp.payload);
    } catch (_) {
      return null;
    }
  }

  Future<FotaAeInfo1562?> getFotaAeInfo1562({int timeoutMs = 1500}) async {
    try {
      final resp = await request(
        buildRaceFrame(RaceCmd.fotaGetAeInfo, payload: Uint8List.fromList([0x01, 0xFF])),
        (f) => f.cmd == RaceCmd.fotaGetAeInfo && f.type == raceTypeIndication,
        timeoutMs: timeoutMs,
      );
      return parseFotaAeInfo1562Payload(resp.payload);
    } catch (_) {
      return null;
    }
  }

  /// Determine whether the connected Agent bud is "left" or "right" (`0x0CD4` -> `NVKEY 0xF2B5`).
  Future<String?> getAudioChannel({int timeoutMs = 1500}) async {
    try {
      final resp = await request(
        buildRaceFrame(RaceCmd.getAudioChannel),
        (f) => f.cmd == RaceCmd.getAudioChannel && f.type != raceTypeRequest,
        timeoutMs: timeoutMs,
      );
      if (resp.payload.length >= 2 && resp.payload[0] == 0) {
        if (resp.payload[1] == 1) return 'right';
        if (resp.payload[1] == 0) return 'left';
      }
    } catch (_) {}
    try {
      final nv = await readNvkey(0xF2B5, timeoutMs: timeoutMs);
      if (nv != null && nv.length >= 2) {
        if (nv[1] == 2) return 'right';
        if (nv[1] == 1) return 'left';
      }
    } catch (_) {}
    return null;
  }

  Future<void> close() async {
    _failAllWaiters(StateError('客户端已关闭'));
    await _dataSub?.cancel();
    await _discSub?.cancel();
    await transport.close();
    await _frameCtrl.close();
    await _logCtrl.close();
  }
}
