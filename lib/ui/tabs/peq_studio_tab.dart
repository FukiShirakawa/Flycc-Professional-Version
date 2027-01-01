import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../protocol/peq_engine.dart';
import '../../state/studio_controller.dart';
import '../widgets/peq_curve_chart.dart';

class PeqStudioTab extends StatefulWidget {
  final StudioController ctrl;

  const PeqStudioTab({super.key, required this.ctrl});

  @override
  State<PeqStudioTab> createState() => _PeqStudioTabState();
}

class _PeqStudioTabState extends State<PeqStudioTab> {
  bool _showQuickSliders = false;

  void _showImportDialog(BuildContext context) {
    final textCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('粘贴导入调音码 / JSON'),
        content: TextField(
          controller: textCtrl,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: '粘贴 TP1:... 分享调音码或 JSON 内容',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () {
              try {
                widget.ctrl.importEqCode(textCtrl.text);
                Navigator.pop(ctx);
              } catch (e) {
                widget.ctrl.showMessage('导入失败: $e', error: true);
              }
            },
            child: const Text('导入应用'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final selectedIdx = ctrl.selectedBandIndex.clamp(0, ctrl.eqBands.length - 1);
    final band = ctrl.eqBands[selectedIdx];
    final headroom = ctrl.currentHeadroomDb;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        // Top Header & Hardware Unlock Explanation Banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF0EA5E9).withValues(alpha: 0.16),
                const Color(0xFF6366F1).withValues(alpha: 0.14),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              const Icon(Icons.graphic_eq_rounded, color: Color(0xFF22D3EE), size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '1563E Pro3 底层 10 段参量均衡器 (PEQ 解锁版)',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      ctrl.isConnected
                          ? '已绕过官方 FlyCC 界面锁定：直通 RACE 0x0E03 DSP 实时试听 + 双耳闪存断电记忆'
                          : '可先自由绘制频响曲线，连接 1563E Pro3 后一键写入耳机 DSP 永久记忆',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFFCBD5E1)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Interactive Frequency Response Curve Card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF1F2937)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '防削波余量: ${headroom.toStringAsFixed(1)} dB',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF38BDF8)),
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => setState(() => _showQuickSliders = !_showQuickSliders),
                    icon: Icon(_showQuickSliders ? Icons.tune_rounded : Icons.equalizer_rounded, size: 16),
                    label: Text(_showQuickSliders ? '参量精调视图' : '10段推子总览'),
                  ),
                  TextButton(
                    onPressed: ctrl.resetFlatEq,
                    child: const Text('归零 0dB'),
                  ),
                ],
              ),
              SizedBox(
                height: 225,
                width: double.infinity,
                child: PeqCurveChart(
                  bands: ctrl.eqBands,
                  selectedIndex: selectedIdx,
                  headroomDb: headroom,
                  onSelectBand: (idx) {
                    ctrl.selectedBandIndex = idx;
                    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                    ctrl.notifyListeners();
                  },
                  onDragBand: (idx, newFreq, newGain) {
                    final old = ctrl.eqBands[idx];
                    ctrl.updateBand(idx, old.copyWith(freq: newFreq, gain: newGain));
                  },
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '提示：可直接在曲线上按住圆点上下拖动增益 (dB)、左右拖动中心频点 (Hz)',
                style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Either Parametric Band Precision Editor OR 10-Band Vertical Fader Overview
        if (_showQuickSliders)
          _TenBandFaderOverview(ctrl: ctrl)
        else
          _ParametricBandEditor(
            ctrl: ctrl,
            selectedIdx: selectedIdx,
            band: band,
          ),

        const SizedBox(height: 12),

        // Hardware DSP Realtime Sync & Flash NVKEY Slot Persistence Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF1F2937)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.save_rounded, size: 19, color: Color(0xFF34D399)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '写入耳机硬件 DSP (断电记忆 · 跨设备生效)',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                  Switch.adaptive(
                    value: ctrl.liveRealtimePreview,
                    onChanged: (v) {
                      ctrl.liveRealtimePreview = v;
                      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                      ctrl.notifyListeners();
                      if (v) ctrl.pushRealtimeEqNow();
                    },
                  ),
                  const Text('边调边听', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Text('目标硬件槽位：', style: TextStyle(fontSize: 12.5, color: Color(0xFFCBD5E1))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 1, label: Text('槽1')),
                        ButtonSegment(value: 2, label: Text('槽2')),
                        ButtonSegment(value: 3, label: Text('槽3')),
                        ButtonSegment(value: 4, label: Text('槽4')),
                      ],
                      selected: {ctrl.targetFlashSlot},
                      onSelectionChanged: (s) {
                        ctrl.targetFlashSlot = s.first;
                        // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                        ctrl.notifyListeners();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: ctrl.pushRealtimeEqNow,
                      icon: const Icon(Icons.hearing_rounded, size: 18),
                      label: const Text('实时下发试听'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: ctrl.isSavingEqSlot ? null : ctrl.saveEqToEarbudFlash,
                      icon: ctrl.isSavingEqSlot
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.bolt_rounded, size: 18),
                      label: Text(ctrl.isSavingEqSlot ? '正在写入双耳闪存...' : '永久写入双耳 DSP 闪存'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Curated Presets & Share/Import/Export
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF1F2937)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.library_music_rounded, size: 19, color: Color(0xFF38BDF8)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '1563E Pro3 声学靶向预设与导入导出',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                  IconButton(
                    tooltip: '复制调音分享码',
                    onPressed: () {
                      final code = ctrl.exportCurrentEqCode();
                      Clipboard.setData(ClipboardData(text: code));
                      ctrl.showMessage('已复制 TP1 调音码到剪贴板，可分享或备份');
                    },
                    icon: const Icon(Icons.copy_all_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: '粘贴调音码',
                    onPressed: () => _showImportDialog(context),
                    icon: const Icon(Icons.content_paste_go_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: '导入 JSON 文件',
                    onPressed: ctrl.importEqJsonFile,
                    icon: const Icon(Icons.file_open_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: '导出 JSON 文件',
                    onPressed: ctrl.exportEqJsonFile,
                    icon: const Icon(Icons.download_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...curatedEqPresets.map((p) {
                final active = ctrl.activePresetId == p.id;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: active ? const Color(0xFF1E293B) : const Color(0xFF0B1120),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: active ? const Color(0xFF38BDF8) : const Color(0xFF1E293B),
                    ),
                  ),
                  child: ListTile(
                    dense: true,
                    onTap: () => ctrl.selectPreset(p),
                    title: Text(
                      p.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: active ? const Color(0xFF38BDF8) : Colors.white,
                      ),
                    ),
                    subtitle: Text(
                      p.subtitle,
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                    ),
                    trailing: active
                        ? const Icon(Icons.check_circle_rounded, color: Color(0xFF38BDF8))
                        : const Icon(Icons.chevron_right_rounded, color: Color(0xFF475569)),
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }
}

class _ParametricBandEditor extends StatelessWidget {
  final StudioController ctrl;
  final int selectedIdx;
  final EqBand band;

  const _ParametricBandEditor({
    required this.ctrl,
    required this.selectedIdx,
    required this.band,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(ctrl.eqBands.length, (i) {
                final b = ctrl.eqBands[i];
                final active = i == selectedIdx;
                final fLabel = b.freq >= 1000
                    ? '${(b.freq / 1000).toStringAsFixed(b.freq % 1000 == 0 ? 0 : 1)}k'
                    : '${b.freq.round()}';
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    selected: active,
                    label: Text('B${i + 1} · $fLabel'),
                    onSelected: (_) {
                      ctrl.selectedBandIndex = i;
                      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                      ctrl.notifyListeners();
                    },
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '频段 B${selectedIdx + 1} 参量控制',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
              ),
              const Spacer(),
              SegmentedButton<BandFilterType>(
                segments: const [
                  ButtonSegment(value: BandFilterType.lowshelf, label: Text('低架')),
                  ButtonSegment(value: BandFilterType.peaking, label: Text('峰值')),
                  ButtonSegment(value: BandFilterType.highshelf, label: Text('高架')),
                ],
                selected: {band.type},
                onSelectionChanged: (s) =>
                    ctrl.updateBand(selectedIdx, band.copyWith(type: s.first)),
              ),
              const SizedBox(width: 8),
              Switch.adaptive(
                value: band.enabled,
                onChanged: (v) => ctrl.updateBand(selectedIdx, band.copyWith(enabled: v)),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Gain (-12..+12 dB)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('增益 (Gain)', style: TextStyle(fontSize: 12.5, color: Color(0xFFCBD5E1))),
              Text(
                '${band.gain >= 0 ? "+" : ""}${band.gain.toStringAsFixed(1)} dB',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF38BDF8)),
              ),
            ],
          ),
          Slider(
            value: band.gain.clamp(-12.0, 12.0),
            min: -12.0,
            max: 12.0,
            divisions: 240,
            onChanged: (v) => ctrl.updateBand(
              selectedIdx,
              band.copyWith(gain: (v * 10).round() / 10.0),
            ),
          ),

          // Frequency (logarithmic 20..20000 Hz)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('中心频点 (Frequency)', style: TextStyle(fontSize: 12.5, color: Color(0xFFCBD5E1))),
              Text(
                '${band.freq.round()} Hz',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF38BDF8)),
              ),
            ],
          ),
          Slider(
            value: PeqCurveChart.freqToNormX(band.freq),
            min: 0.0,
            max: 1.0,
            onChanged: (nx) => ctrl.updateBand(
              selectedIdx,
              band.copyWith(freq: PeqCurveChart.normXToFreq(nx).roundToDouble()),
            ),
          ),

          // Q Factor (0.30..10.00)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('品质因数带宽 (Q 值 · 越大越窄)', style: TextStyle(fontSize: 12.5, color: Color(0xFFCBD5E1))),
              Text(
                band.q.toStringAsFixed(2),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF38BDF8)),
              ),
            ],
          ),
          Slider(
            value: band.q.clamp(0.3, 10.0),
            min: 0.3,
            max: 10.0,
            divisions: 194,
            onChanged: (v) => ctrl.updateBand(
              selectedIdx,
              band.copyWith(q: (v * 100).round() / 100.0),
            ),
          ),
        ],
      ),
    );
  }
}

class _TenBandFaderOverview extends StatelessWidget {
  final StudioController ctrl;

  const _TenBandFaderOverview({required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: SizedBox(
        height: 220,
        child: Row(
          children: List.generate(ctrl.eqBands.length, (i) {
            final b = ctrl.eqBands[i];
            final fLabel = b.freq >= 1000
                ? '${(b.freq / 1000).toStringAsFixed(b.freq % 1000 == 0 ? 0 : 1)}k'
                : '${b.freq.round()}';
            return Expanded(
              child: Column(
                children: [
                  Text(
                    '${b.gain >= 0 ? "+" : ""}${b.gain.toStringAsFixed(1)}',
                    style: const TextStyle(fontSize: 10, color: Color(0xFF38BDF8)),
                  ),
                  Expanded(
                    child: RotatedBox(
                      quarterTurns: 3,
                      child: Slider(
                        value: b.gain.clamp(-12.0, 12.0),
                        min: -12.0,
                        max: 12.0,
                        onChanged: (v) {
                          ctrl.selectedBandIndex = i;
                          ctrl.updateBand(i, b.copyWith(gain: (v * 10).round() / 10.0));
                        },
                      ),
                    ),
                  ),
                  Text(fLabel, style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8))),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}
