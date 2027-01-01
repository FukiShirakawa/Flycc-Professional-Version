import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tigerpods_studio/main.dart';
import 'package:tigerpods_studio/protocol/fota_flasher.dart';
import 'package:tigerpods_studio/protocol/fota_package.dart';
import 'package:tigerpods_studio/protocol/native_transport.dart';
import 'package:tigerpods_studio/protocol/peq_engine.dart';
import 'package:tigerpods_studio/protocol/race_protocol.dart';
import 'package:tigerpods_studio/protocol/yfy_controller.dart';

Uint8List _buildSyntheticFota({
  required String version,
  required String chip,
  bool corruptHeader = false,
}) {
  final buf = Uint8List(0x2200)..fillRange(0, 0x2200, 0xFF);
  final bd = ByteData.sublistView(buf);
  int w = 0x100;

  void putTlv(int type, List<int> val) {
    bd.setUint16(w, type, Endian.little);
    bd.setUint16(w + 2, val.length, Endian.little);
    buf.setRange(w + 4, w + 4 + val.length, val);
    w += 4 + val.length;
  }

  putTlv(0x0011, [0x01, 0x00]);
  putTlv(0x0013, [...ascii.encode(version), 0x00]);
  putTlv(0x0020, [...ascii.encode(chip), 0x00]);
  final mover = Uint8List(16);
  ByteData.sublistView(mover)
    ..setUint32(0, 1, Endian.little)
    ..setUint32(4, 0x1000, Endian.little)
    ..setUint32(8, 0x1000, Endian.little)
    ..setUint32(12, 0x1A6000, Endian.little);
  putTlv(0x0012, mover);

  for (int i = 0x1000; i < buf.length; i++) {
    buf[i] = (i * 19 + 7) & 0xFF;
  }
  final valid = updateCustomFotaHeader(buf);
  if (corruptHeader) {
    valid[0] ^= 0xFF;
  }
  return valid;
}

void main() {
  group('Airoha RACE Protocol & CRC8 Golden Tests', () {
    test('crc8Airoha matches hardware FlyCC bit-reversed golden vectors', () {
      expect(crc8Airoha(Uint8List.fromList([0x01, 0x02, 0x03])), equals(0x33));
      final page = Uint8List(256)..fillRange(0, 256, 0xFF);
      final headerSha = fromHex('c6c2bfd3d0e8e21353fa39f443974e5431c7ba1f05cee44eb363d764fa15f298');
      page.setRange(0, headerSha.length, headerSha);
      expect(crc8Airoha(page), equals(0x0D));
    });

    test('RaceStreamParser reassembles fragmented chunks and skips noise', () {
      final parser = RaceStreamParser();
      final f1 = buildRaceFrame(RaceCmd.getSdkVersion, payload: Uint8List.fromList([0xAA, 0xBB]));
      final f2 = buildRaceFrame(
        RaceCmd.fotaStart,
        payload: Uint8List.fromList([0x01]),
        head: raceHeadFota,
      );
      final stream = Uint8List.fromList([0x99, 0x00, ...f1, ...f2]);

      final part1 = parser.feed(stream.sublist(0, 5));
      expect(part1, isEmpty);
      final part2 = parser.feed(stream.sublist(5));
      expect(part2.length, equals(2));
      expect(part2[0].cmd, equals(RaceCmd.getSdkVersion));
      expect(part2[0].payload, equals(Uint8List.fromList([0xAA, 0xBB])));
      expect(part2[1].head, equals(raceHeadFota));
      expect(part2[1].cmd, equals(RaceCmd.fotaStart));
    });
  });

  group('1563E Pro3 YFY Handshake, 10-Band PEQ & NVKEY Safety', () {
    test('handshakes 1563E Pro3 (S82), persists 10-band PEQ to dual buds, and protects mic calibration', () async {
      final sim = Simulated1563EPro3Transport();
      final race = RaceClient(sim);
      final yfy = YfyController(race);
      final peq = PeqController(race);

      final res = await yfy.handshakeAndReadAll();
      expect(res.info.chipName, equals('AB1563E'));
      expect(res.info.projectCode, equals('S82'));
      expect(res.info.is1563E, isTrue);
      expect(res.info.battery.left, equals(98));
      expect(res.info.battery.right, equals(96));
      expect(res.settings.ancMode, equals(AncMode.anc));

      // Switch ANC mode to Transparency
      await yfy.setAncMode(AncMode.transparency);
      final updated = await yfy.readSettings();
      expect(updated?.ancMode, equals(AncMode.transparency));

      // Test 10-band PEQ realtime + dual-bud Flash slot 1 save (auto-probing 0xF233 -> 0xF234/0xF27C)
      final bands = createBandsFromPreset(curatedEqPresets.first);
      expect(computeHeadroomDb(bands), lessThanOrEqualTo(0.0));
      expect(await peq.applyRealtime(bands), isTrue);

      final saveRes = await peq.saveToFlashSlot(
        slot: 1,
        bands: bands,
        chipHint: res.info.chipName,
      );
      expect(saveRes.ok, isTrue);
      expect(saveRes.partnerSynced, isTrue);
      expect(saveRes.usedFamily, equals(PeqChipFamily.ab1562And1563));
      expect(saveRes.groupIndex, equals(3));

      // Share code round-trip
      final code = encodeEqShareCode(bands, name: 'Harman1563E');
      final decoded = decodeEqShareCode(code);
      expect(decoded.name, equals('Harman1563E'));
      expect(decoded.bands.length, equals(10));
      expect(decoded.bands[0].gain, closeTo(bands[0].gain, 0.01));

      // Factory mic calibration NVKEY 0xE1E5 must be blocked
      expect(
        () => yfy.writeDualNvkeySafe(0xE1E5, Uint8List.fromList([0x00])),
        throwsStateError,
      );

      await yfy.dispose();
      await race.close();
    });
  });

  group('Custom OTA Firmware Repacker, Safety Gates & AB1563E Dual-Bud Flasher', () {
    test('repairs custom FOTA SHA-256 header, blocks cross-chip AB1571 on AB1563E, and flashes S82 dual buds', () async {
      final sim = Simulated1563EPro3Transport();
      final race = RaceClient(sim);

      // 1. Corrupted custom FOTA package fails verification until repaired
      final corrupted = _buildSyntheticFota(
        version: 'V31.6.82.99.MOD',
        chip: 'AB1563E',
        corruptHeader: true,
      );
      final badInfo = inspectFotaPackage(corrupted);
      expect(badInfo.sha256Valid, isFalse);

      final repaired = updateCustomFotaHeader(corrupted, customVersion: 'V31.6.82.99.ULTRA_MOD');
      final goodInfo = inspectFotaPackage(repaired);
      expect(goodInfo.sha256Valid, isTrue);
      expect(goodInfo.version, equals('V31.6.82.99.ULTRA_MOD'));
      expect(goodInfo.targetProject, equals('S82'));
      expect(goodInfo.chipFamily, equals(AirohaChipFamily.ab1562));

      // 2. Cross-chipset AB1571AM firmware must be rejected on AB1563E hardware
      final wrongChip = _buildSyntheticFota(version: 'V310.1.865.10', chip: 'AB1571AM');
      await expectLater(
        AirohaFotaFlasher.stageFirmware(
          race: race,
          primaryBytes: wrongChip,
          options: FotaFlashPlanOptions(
            deviceProject: 'S82',
            deviceChip: 'AB1563E',
            batteryAgent: 90,
            batteryPartner: 90,
            allowCustomProjectOverride: true,
            onProgress: (_) {},
          ),
        ),
        throwsStateError,
      );

      // 3. Valid custom 1563E Pro3 firmware flashes both Agent & Partner and commits cleanly
      final stages = <String>[];
      final staged = await AirohaFotaFlasher.stageFirmware(
        race: race,
        primaryBytes: repaired,
        options: FotaFlashPlanOptions(
          deviceProject: 'S82',
          deviceChip: 'AB1563E',
          batteryAgent: 95,
          batteryPartner: 92,
          onProgress: (p) => stages.add(p.stage),
        ),
      );
      expect(stages, contains('integrity-check'));
      expect(stages.last, equals('ready-to-commit'));
      await staged.commit();
      expect(stages.last, equals('complete'));

      // 4. Read-only Flash Dumper reads 2 KB region cleanly
      final dumped = await FlashDumper.dumpRegion(
        race,
        startAddr: 0x001A6000,
        length: 2048,
        onProgress: (_) {},
      );
      expect(dumped.length, equals(2048));

      await race.close();
    });
  });

  testWidgets('App shell renders all four 1563E Pro3 studio tabs cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const FlyccProApp());
    await tester.pumpAndSettle();

    expect(find.text('Flycc Professional Version'), findsOneWidget);
    expect(find.text('耳机控制'), findsOneWidget);
    expect(find.text('10段 PEQ'), findsOneWidget);
    expect(find.text('自制 OTA'), findsOneWidget);
    expect(find.text('底层实验室'), findsOneWidget);
  });
}
