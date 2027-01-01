import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'race_protocol.dart';

enum BandFilterType { peaking, lowshelf, highshelf }

class EqBand {
  final double freq; // 20..20000 Hz
  final double gain; // -12..+12 dB
  final double q; // 0.3..10.0
  final BandFilterType type;
  final bool enabled;

  const EqBand({
    required this.freq,
    required this.gain,
    required this.q,
    this.type = BandFilterType.peaking,
    this.enabled = true,
  });

  EqBand copyWith({
    double? freq,
    double? gain,
    double? q,
    BandFilterType? type,
    bool? enabled,
  }) {
    return EqBand(
      freq: freq ?? this.freq,
      gain: gain ?? this.gain,
      q: q ?? this.q,
      type: type ?? this.type,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'freq': freq,
        'gain': gain,
        'q': q,
        'type': type.name,
        'enabled': enabled,
      };

  factory EqBand.fromJson(Map<String, dynamic> json) {
    final tStr = (json['type'] ?? 'peaking').toString();
    final filterType = BandFilterType.values.firstWhere(
      (e) => e.name == tStr,
      orElse: () => BandFilterType.peaking,
    );
    return EqBand(
      freq: (json['freq'] as num?)?.toDouble().clamp(20.0, 20000.0) ?? 1000.0,
      gain: (json['gain'] as num?)?.toDouble().clamp(-12.0, 12.0) ?? 0.0,
      q: (json['q'] as num?)?.toDouble().clamp(0.3, 10.0) ?? 1.41,
      type: filterType,
      enabled: json['enabled'] != false,
    );
  }
}

class EqPreset {
  final String id;
  final String name;
  final String subtitle;
  final List<double> gains;
  final List<double>? customFreqs;
  final List<double>? customQs;

  const EqPreset({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.gains,
    this.customFreqs,
    this.customQs,
  });
}

const List<double> defaultEqFrequencies = [
  32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000,
];

/// Curated presets tailored for Huaqiangbei 1563E Pro3 & audiophile targets.
const List<EqPreset> curatedEqPresets = [
  EqPreset(
    id: '1563e-pro3-harman',
    name: '1563E Pro3 原装哈曼校准',
    subtitle: '针对悦虎 1563E 低频轰头收敛 64-250Hz，提亮 2kHz 人声密度与空气感',
    gains: [1.5, -1.5, -2.5, -2.0, 0.0, 1.0, 2.2, 1.5, 1.0, 1.8],
    customQs: [1.0, 1.3, 1.4, 1.5, 1.41, 1.41, 1.3, 1.41, 1.41, 0.9],
  ),
  EqPreset(
    id: 'flat',
    name: '原声直通 (Flat 0dB)',
    subtitle: '零染色参考级平直频响曲线',
    gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  ),
  EqPreset(
    id: 'airpods-pro-retail',
    name: 'AirPods Pro 原厂靶向',
    subtitle: '贴近果味原装均衡三频与自然声场',
    gains: [2.0, 1.5, 0.5, -1.0, -0.5, 0.5, 1.5, 1.0, 0.5, 1.0],
  ),
  EqPreset(
    id: 'clean-bass',
    name: '去闷净低频 (华强北救星)',
    subtitle: '消除悦虎腔体驻波浑浊感，中高频保持原汁原味',
    gains: [-1.0, -2.5, -3.5, -3.0, -1.0, 0.0, 0.5, 0.5, 0.0, 0.0],
  ),
  EqPreset(
    id: 'bass-boost',
    name: '深潜超重低音',
    subtitle: '32Hz–125Hz 下潜强化，适合电音 Hip-Hop 与鼓点',
    gains: [5.5, 4.5, 2.5, 0.0, -1.0, 0.0, 0.5, 1.0, 1.0, 0.5],
  ),
  EqPreset(
    id: 'vocal-clear',
    name: '人声贴耳毒音',
    subtitle: '突出 1kHz–4kHz 歌手齿音与气息细节',
    gains: [-2.0, -1.5, -0.5, 0.5, 2.0, 3.2, 3.6, 2.0, 0.8, 0.0],
  ),
  EqPreset(
    id: 'v-shape',
    name: '流行两头翘 (V-Shape)',
    subtitle: '高低频双向延展，听感抓耳鲜活',
    gains: [4.5, 3.5, 1.5, -1.5, -2.0, -1.0, 1.5, 3.0, 4.0, 3.0],
  ),
  EqPreset(
    id: 'acg-female',
    name: 'ACG 女声清丽',
    subtitle: '弦乐与高频泛音晶莹通透，压制中低频掩蔽',
    gains: [0.5, 0.0, -1.5, -1.0, 0.5, 2.0, 3.0, 3.2, 2.5, 2.0],
  ),
  EqPreset(
    id: 'treble-smooth',
    name: '耐听温润防刺耳',
    subtitle: '柔化 4kHz–8kHz 齿音毛刺，久听不累',
    gains: [1.5, 2.0, 1.5, 1.0, 0.0, -0.5, -1.5, -2.8, -2.2, -1.5],
  ),
  EqPreset(
    id: 'fps-gaming',
    name: 'FPS 听声辨位竞技',
    subtitle: '压低爆炸轰鸣，放大脚步声与换弹方位频段',
    gains: [-3.0, -2.0, -0.5, -1.0, 0.5, 2.0, 3.5, 4.0, 2.5, 0.5],
  ),
  EqPreset(
    id: 'cinema',
    name: '影院全景声场',
    subtitle: '极低频氛围烘托 + 对白清晰度双增强',
    gains: [4.5, 3.2, 1.0, -1.2, 0.0, 1.5, 2.5, 1.8, 1.0, 0.8],
  ),
  EqPreset(
    id: 'podcast',
    name: '播客 / 有声书专享',
    subtitle: '大幅滤除低频底噪，纯粹聚焦语音频段',
    gains: [-6.0, -5.0, -2.5, 0.0, 1.5, 3.0, 3.5, 2.0, -1.0, -3.0],
  ),
];

List<EqBand> createBandsFromPreset(EqPreset preset) {
  return List<EqBand>.generate(10, (idx) {
    final freq = preset.customFreqs != null && idx < preset.customFreqs!.length
        ? preset.customFreqs![idx]
        : defaultEqFrequencies[idx];
    final q = preset.customQs != null && idx < preset.customQs!.length
        ? preset.customQs![idx]
        : (idx == 0 || idx == 9 ? 1.0 : 1.41);
    final gain = idx < preset.gains.length ? preset.gains[idx] : 0.0;
    return EqBand(
      freq: freq,
      gain: gain,
      q: q,
      type: BandFilterType.peaking,
      enabled: true,
    );
  });
}

class Biquad {
  final double b0;
  final double b1;
  final double b2;
  final double a1;
  final double a2;

  const Biquad({
    required this.b0,
    required this.b1,
    required this.b2,
    required this.a1,
    required this.a2,
  });
}

/// RBJ Audio EQ Cookbook biquad filter matching FlyCC `libnative-peq.so` `band_pass`.
Biquad designBiquad(EqBand band, int sampleRate) {
  if (!band.enabled || band.gain.abs() < 0.001) {
    return const Biquad(b0: 1, b1: 0, b2: 0, a1: 0, a2: 0);
  }
  final freq = band.freq.clamp(10.0, sampleRate * 0.45);
  final q = band.q.clamp(0.1, 20.0);
  final w0 = (2.0 * math.pi * freq) / sampleRate;
  final cosW0 = math.cos(w0);
  final sinW0 = math.sin(w0);
  final a = math.pow(10.0, band.gain / 40.0).toDouble();
  final alpha = sinW0 / (2.0 * q);

  double b0, b1, b2, a0, a1, a2;

  if (band.type == BandFilterType.lowshelf) {
    final twoSqrtAAlpha = 2.0 * math.sqrt(a) * alpha;
    b0 = a * ((a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha);
    b1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cosW0);
    b2 = a * ((a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha);
    a0 = (a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha;
    a1 = -2.0 * ((a - 1.0) + (a + 1.0) * cosW0);
    a2 = (a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha;
  } else if (band.type == BandFilterType.highshelf) {
    final twoSqrtAAlpha = 2.0 * math.sqrt(a) * alpha;
    b0 = a * ((a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha);
    b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cosW0);
    b2 = a * ((a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha);
    a0 = (a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha;
    a1 = 2.0 * ((a - 1.0) - (a + 1.0) * cosW0);
    a2 = (a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha;
  } else {
    b0 = 1.0 + alpha * a;
    b1 = -2.0 * cosW0;
    b2 = 1.0 - alpha * a;
    a0 = 1.0 + alpha / a;
    a1 = -2.0 * cosW0;
    a2 = 1.0 - alpha / a;
  }

  return Biquad(
    b0: b0 / a0,
    b1: b1 / a0,
    b2: b2 / a0,
    a1: a1 / a0,
    a2: a2 / a0,
  );
}

List<double> sectionResponseDb(
  List<Biquad> sections,
  List<double> frequencies,
  int sampleRate,
) {
  return frequencies.map((f) {
    final w = (2.0 * math.pi * f) / sampleRate;
    final cos1 = math.cos(w);
    final sin1 = math.sin(w);
    final cos2 = math.cos(2.0 * w);
    final sin2 = math.sin(2.0 * w);

    double magSq = 1.0;
    for (final q in sections) {
      final numRe = q.b0 + q.b1 * cos1 + q.b2 * cos2;
      final numIm = -(q.b1 * sin1 + q.b2 * sin2);
      final denRe = 1.0 + q.a1 * cos1 + q.a2 * cos2;
      final denIm = -(q.a1 * sin1 + q.a2 * sin2);
      final denMagSq = denRe * denRe + denIm * denIm;
      if (denMagSq > 1e-18) {
        magSq *= (numRe * numRe + numIm * numIm) / denMagSq;
      }
    }
    return 10.0 * (math.log(math.max(1e-12, magSq)) / math.ln10);
  }).toList();
}

List<double> computeFrequencyResponse(
  List<EqBand> bands,
  List<double> frequencies, {
  int sampleRate = 48000,
}) {
  final sections = bands
      .where((b) => b.enabled)
      .map((b) => designBiquad(b, sampleRate))
      .toList();
  return sectionResponseDb(sections, frequencies, sampleRate);
}

final List<double> _peakGrid = List<double>.generate(
  160,
  (i) => 20.0 * math.pow(1000.0, i / 159.0),
);

/// Anti-clipping automatic digital headroom in dB so positive boosts never distort on Airoha DSP.
double computeHeadroomDb(List<EqBand> bands) {
  if (!bands.any((b) => b.enabled && b.gain > 0)) return 0.0;
  final centers = bands.where((b) => b.enabled).map((b) => b.freq).toList();
  final probeFreqs = [..._peakGrid, ...centers];
  double maxPeak = 0.0;
  for (final sr in const [44100, 48000]) {
    final curve = computeFrequencyResponse(bands, probeFreqs, sampleRate: sr);
    for (final v in curve) {
      if (v > maxPeak) maxPeak = v;
    }
  }
  return math.min(0.0, -maxPeak);
}

int _toFixed32(double val, int fracBits) {
  final scaled = (val * math.pow(2.0, fracBits)).truncate();
  if (scaled < -0x80000000) return -0x80000000;
  if (scaled > 0x7FFFFFFF) return 0x7FFFFFFF;
  return scaled;
}

/// Pack biquad sections into Airoha DSP fixed-point coefficient array (`10 * N + 3` int16 shorts LE).
/// Matches `libnative-peq.so` (`b0 Q31, b1 Q30, b2 Q31, +a1 Q30, +a2 Q31`, masterGain `Q26`).
Uint8List packAirohaCoefShorts(
  List<EqBand> bands,
  int sampleRate, {
  double? masterGainDb,
}) {
  final sections = bands
      .where((b) => b.enabled)
      .map((b) => designBiquad(b, sampleRate))
      .toList();
  final count = sections.length;
  final shortCount = count * 10 + 3;
  final out = Uint8List(shortCount * 2);
  final bd = ByteData.sublistView(out);

  final gainDb = masterGainDb ?? computeHeadroomDb(bands);
  final linearGain = math.pow(10.0, gainDb / 20.0).toDouble();

  int pos = 0;
  void writeShort(int s) {
    bd.setInt16(pos, s, Endian.little);
    pos += 2;
  }

  void writeFixed32HiLo(int fixed) {
    final u = fixed & 0xFFFFFFFF;
    int hi = (u >> 16) & 0xFFFF;
    int lo = u & 0xFFFF;
    if (hi > 0x7FFF) hi -= 0x10000;
    if (lo > 0x7FFF) lo -= 0x10000;
    writeShort(hi);
    writeShort(lo);
  }

  writeShort(count);
  double totalNumeratorScale = 1.0;
  for (final bq in sections) {
    final scale = [
      1.0,
      bq.b0.abs() / 0.999999,
      bq.b1.abs() / 1.999998,
      bq.b2.abs() / 0.999999,
    ].reduce(math.max);
    totalNumeratorScale *= scale;
    writeFixed32HiLo(_toFixed32(bq.b0 / scale, 31));
    writeFixed32HiLo(_toFixed32(bq.b1 / scale, 30));
    writeFixed32HiLo(_toFixed32(bq.b2 / scale, 31));
    writeFixed32HiLo(_toFixed32(bq.a1, 30));
    writeFixed32HiLo(_toFixed32(bq.a2, 31));
  }
  writeFixed32HiLo(_toFixed32(linearGain * totalNumeratorScale, 26));
  return out;
}

/// Build dual-rate (44.1 kHz id=1 + 48 kHz id=2) PEQ coefficient payload
/// for both `RACE 0x0E03 (DSP_REALTIME_PEQ)` and NVKEY flash persistence.
Uint8List buildSavePeqCoefPayload(
  List<EqBand> bands, {
  double? masterGainDb,
}) {
  const rates = [
    (id: 1, hz: 44100),
    (id: 2, hz: 48000),
  ];
  final blocks = <Uint8List>[];
  int totalLen = 4;
  for (final r in rates) {
    final coefBytes = packAirohaCoefShorts(bands, r.hz, masterGainDb: masterGainDb);
    final block = Uint8List(4 + coefBytes.length);
    final bd = ByteData.sublistView(block);
    bd.setUint16(0, r.id, Endian.little);
    bd.setUint16(2, coefBytes.length ~/ 2, Endian.little);
    block.setRange(4, block.length, coefBytes);
    blocks.add(block);
    totalLen += block.length;
  }
  final out = Uint8List(totalLen);
  ByteData.sublistView(out).setUint16(0, blocks.length, Endian.little);
  int offset = 4;
  for (final b in blocks) {
    out.setRange(offset, offset + b.length, b);
    offset += b.length;
  }
  return out;
}

Uint8List buildRealtimePeqFrame(List<EqBand> bands, {double? masterGainDb}) {
  final coefs = buildSavePeqCoefPayload(bands, masterGainDb: masterGainDb);
  final payload = Uint8List(1 + coefs.length);
  payload[0] = 0x00; // phase 0
  payload.setRange(1, payload.length, coefs);
  return buildRaceFrame(RaceCmd.dspRealtimePeq, payload: payload);
}

enum PeqChipFamily { ab1562And1563, ab157x }

class PeqNvkeyMap {
  final int audioPath;
  final int groupBase;
  final int coefBase;
  final int customCoefBase;

  const PeqNvkeyMap({
    required this.audioPath,
    required this.groupBase,
    required this.coefBase,
    required this.customCoefBase,
  });
}

/// AB1562 / AB1563E NVKEY PEQ map (`0xF233` -> `0xF234` -> `0xF27C..0xF27F`).
const PeqNvkeyMap peqNvkeyAb1562 = PeqNvkeyMap(
  audioPath: 0xF233,
  groupBase: 0xF234,
  coefBase: 0xF260,
  customCoefBase: 0xF27C,
);

/// AB157x / AB158x / AB1568_V3 NVKEY PEQ map (`0xE401` -> `0xE402` -> `0xE42C..0xE42F`).
const PeqNvkeyMap peqNvkeyAb157x = PeqNvkeyMap(
  audioPath: 0xE401,
  groupBase: 0xE402,
  coefBase: 0xE410,
  customCoefBase: 0xE42C,
);

int parsePeqAudioPathSubsetKey(Uint8List? raw, int fallbackGroupBase) {
  if (raw == null || raw.isEmpty) return fallbackGroupBase;
  if (raw.length < 2) return fallbackGroupBase;
  final bd = ByteData.sublistView(raw);
  final numPaths = bd.getUint16(0, Endian.little);
  if (2 + 4 * numPaths > raw.length) return fallbackGroupBase;
  for (int i = 0; i < numPaths; i++) {
    final off = 2 + i * 4;
    final pathId = bd.getUint16(off, Endian.little);
    final subsetKey = bd.getUint16(off + 2, Endian.little);
    if (pathId == 0 && subsetKey != 0) return subsetKey;
  }
  return fallbackGroupBase;
}

({Uint8List bytes, int groupIndex, bool added}) upsertPeqSubsetNvkey(
  Uint8List? existing,
  int targetCoefNvkey,
) {
  final keyLo = targetCoefNvkey & 0xFF;
  final keyHi = (targetCoefNvkey >> 8) & 0xFF;
  final isBlank = existing == null ||
      existing.length < 2 ||
      existing.every((b) => b == 0);

  if (isBlank) {
    return (
      bytes: Uint8List.fromList([0x01, 0x00, 0x01, 0x00, 0x00, 0x00, keyLo, keyHi]),
      groupIndex: 1,
      added: true,
    );
  }

  final bd = ByteData.sublistView(existing);
  final numSets = bd.getUint16(0, Endian.little);
  int pos = 2;
  for (int group = 1; group <= numSets; group++) {
    if (pos + 2 > existing.length) break;
    final phases = bd.getUint16(pos, Endian.little);
    pos += 2;
    if (pos + 4 * phases > existing.length) break;
    for (int p = 0; p < phases; p++) {
      final coefKey = bd.getUint16(pos + 4 * p + 2, Endian.little);
      if (coefKey == (targetCoefNvkey & 0xFFFF)) {
        return (bytes: Uint8List.fromList(existing), groupIndex: group, added: false);
      }
    }
    pos += 4 * phases;
  }

  final next = Uint8List(existing.length + 6);
  next.setRange(0, existing.length, existing);
  ByteData.sublistView(next).setUint16(0, numSets + 1, Endian.little);
  next.setRange(existing.length, next.length, [0x01, 0x00, 0x00, 0x00, keyLo, keyHi]);
  return (bytes: next, groupIndex: numSets + 1, added: true);
}

/// Shareable compact EQ code (`TP1:...`) & JSON export/import.
String encodeEqShareCode(List<EqBand> bands, {String name = '自定义1563E曲线'}) {
  final map = {
    'v': 1,
    'name': name,
    'bands': bands.map((b) => b.toJson()).toList(),
  };
  final raw = utf8.encode(jsonEncode(map));
  return 'TP1:${base64Url.encode(raw)}';
}

({String name, List<EqBand> bands}) decodeEqShareCode(String text) {
  final trimmed = text.trim();
  String jsonStr;
  if (trimmed.startsWith('TP1:')) {
    final b64 = trimmed.substring(4);
    final padded = base64Url.normalize(b64);
    jsonStr = utf8.decode(base64Url.decode(padded));
  } else {
    jsonStr = trimmed;
  }
  final decoded = jsonDecode(jsonStr);
  if (decoded is! Map<String, dynamic> || decoded['bands'] is! List) {
    throw const FormatException('无效的 EQ 预设格式');
  }
  final list = (decoded['bands'] as List)
      .whereType<Map<String, dynamic>>()
      .map(EqBand.fromJson)
      .toList();
  if (list.isEmpty) {
    throw const FormatException('EQ 频段列表为空');
  }
  while (list.length < 10) {
    list.add(
      EqBand(
        freq: defaultEqFrequencies[list.length],
        gain: 0.0,
        q: 1.41,
        enabled: false,
      ),
    );
  }
  return (
    name: (decoded['name'] ?? '导入自定义音效').toString(),
    bands: list.take(10).toList(),
  );
}

class SavePeqSlotResult {
  final bool ok;
  final int? groupIndex;
  final bool activated;
  final bool partnerSynced;
  final PeqChipFamily usedFamily;

  const SavePeqSlotResult({
    required this.ok,
    required this.groupIndex,
    required this.activated,
    required this.partnerSynced,
    required this.usedFamily,
  });
}

/// Hardware PEQ controller with live `0x0E03` DSP preview & dual-bud NVKEY flash persistence.
/// Specifically auto-probes `0xF233` (AB1562/1563E) and `0xE401` (AB157x/new SDK) so
/// 1563E Pro3 earbuds unlock full persistent custom EQ regardless of firmware SDK branch!
class PeqController {
  final RaceClient race;
  PeqChipFamily? _cachedFamily;

  PeqController(this.race);

  /// Probe live NVKEY tables on the connected earbud (`0xF233` vs `0xE401`) so AB1563E
  /// always targets the exact PEQ table compiled into its firmware!
  Future<PeqChipFamily> probeHardwarePeqFamily({String? chipHint}) async {
    if (_cachedFamily != null) return _cachedFamily!;

    try {
      final f233 = await race.readNvkey(peqNvkeyAb1562.audioPath, timeoutMs: 1200);
      if (f233 != null && f233.length >= 6) {
        _cachedFamily = PeqChipFamily.ab1562And1563;
        return _cachedFamily!;
      }
    } catch (_) {}

    try {
      final e401 = await race.readNvkey(peqNvkeyAb157x.audioPath, timeoutMs: 1200);
      if (e401 != null && e401.length >= 6) {
        _cachedFamily = PeqChipFamily.ab157x;
        return _cachedFamily!;
      }
    } catch (_) {}

    if (chipHint != null && RegExp(r'AB15(62|63|61|5\d)', caseSensitive: false).hasMatch(chipHint)) {
      _cachedFamily = PeqChipFamily.ab1562And1563;
    } else {
      _cachedFamily = PeqChipFamily.ab157x;
    }
    return _cachedFamily!;
  }

  /// Apply 10-band Parametric EQ live to the Airoha DSP (`RACE 0x0E03`) while music plays.
  Future<bool> applyRealtime(List<EqBand> bands, {double? masterGainDb}) async {
    final frame = buildRealtimePeqFrame(bands, masterGainDb: masterGainDb);
    final resp = await race.request(
      frame,
      (f) => f.cmd == RaceCmd.dspRealtimePeq && f.type == raceTypeResponse,
      timeoutMs: 2000,
    );
    return resp.payload.isNotEmpty && resp.payload[0] == 0;
  }

  /// Persist custom EQ curve into Flash NVKEY slot (1..4) on BOTH Agent & Partner buds,
  /// register it in the A2DP PEQ subset group table (`0xF234` or `0xE402`), and activate it (`0x0900`).
  Future<SavePeqSlotResult> saveToFlashSlot({
    required int slot,
    required List<EqBand> bands,
    double? masterGainDb,
    String? chipHint,
    bool activate = true,
  }) async {
    if (slot < 1 || slot > 4) {
      throw ArgumentError('自定义 EQ 硬件槽位必须为 1..4');
    }

    // Apply realtime immediately first so user hears it right away
    try {
      await applyRealtime(bands, masterGainDb: masterGainDb);
    } catch (_) {}

    final family = await probeHardwarePeqFamily(chipHint: chipHint);
    final map = family == PeqChipFamily.ab1562And1563 ? peqNvkeyAb1562 : peqNvkeyAb157x;
    final targetCoefNvkey = map.customCoefBase + (slot - 1);
    final coefPayload = buildSavePeqCoefPayload(bands, masterGainDb: masterGainDb);

    final pathRaw = await race.readNvkey(map.audioPath);
    final subsetNvkey = parsePeqAudioPathSubsetKey(pathRaw, map.groupBase);
    final existingSubset = await race.readNvkey(subsetNvkey);
    final upserted = upsertPeqSubsetNvkey(existingSubset, targetCoefNvkey);

    final agentOk = await race.writeNvkey(targetCoefNvkey, coefPayload);
    if (!agentOk) {
      return SavePeqSlotResult(
        ok: false,
        groupIndex: null,
        activated: false,
        partnerSynced: false,
        usedFamily: family,
      );
    }

    if (upserted.added) {
      final subsetOk = await race.writeNvkey(subsetNvkey, upserted.bytes);
      if (!subsetOk) {
        return SavePeqSlotResult(
          ok: false,
          groupIndex: null,
          activated: false,
          partnerSynced: false,
          usedFamily: family,
        );
      }
    }

    bool partnerSynced = false;
    final peer = await race.getPeerDestination();
    if (peer != null) {
      try {
        final pCoefOk = await race.writePeerNvkey(targetCoefNvkey, coefPayload, peer);
        bool pSubOk = true;
        if (upserted.added) {
          pSubOk = await race.writePeerNvkey(subsetNvkey, upserted.bytes, peer);
        }
        partnerSynced = pCoefOk && pSubOk;
      } catch (_) {
        partnerSynced = false;
      }
    }

    bool activatedOk = false;
    if (activate) {
      try {
        activatedOk = await setHardwareGroupIndex(upserted.groupIndex);
      } catch (_) {}
    }

    return SavePeqSlotResult(
      ok: true,
      groupIndex: upserted.groupIndex,
      activated: activatedOk,
      partnerSynced: partnerSynced,
      usedFamily: family,
    );
  }

  Future<bool> setHardwareGroupIndex(int groupIndex) async {
    final payload = Uint8List.fromList([0x00, 0x00, groupIndex & 0xFF]);
    final resp = await race.request(
      buildRaceFrame(RaceCmd.hostAudioMmiSetEnum, payload: payload),
      (f) => f.cmd == RaceCmd.hostAudioMmiSetEnum,
      timeoutMs: 1500,
    );
    return resp.payload.length >= 3 && resp.payload[2] == 0;
  }

  Future<int?> getHardwareGroupIndex() async {
    try {
      final resp = await race.request(
        buildRaceFrame(RaceCmd.hostAudioMmiGetEnum, payload: Uint8List.fromList([0x00, 0x00])),
        (f) => f.cmd == RaceCmd.hostAudioMmiGetEnum && f.type == raceTypeResponse,
        timeoutMs: 1500,
      );
      if (resp.payload.length >= 4 &&
          (resp.payload[0] | (resp.payload[1] << 8)) == 0 &&
          resp.payload[2] == 0) {
        return resp.payload[3];
      }
    } catch (_) {}
    return null;
  }
}
