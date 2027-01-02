import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../protocol/peq_engine.dart';
import '../../state/studio_controller.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/peq_curve_chart.dart';

class PeqStudioTab extends StatefulWidget {
  final StudioController ctrl;

  const PeqStudioTab({super.key, required this.ctrl});

  @override
  State<PeqStudioTab> createState() => _PeqStudioTabState();
}

class _PeqStudioTabState extends State<PeqStudioTab> {
  bool _showQuickSliders = false;
  final Map<String, GlobalKey> _presetKeys = {};

  GlobalKey _keyForPreset(String id) {
    return _presetKeys.putIfAbsent(id, () => GlobalKey());
  }

  void _scrollToPreset(String id) {
    final key = _presetKeys[id];
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        alignment: 0.25,
      );
    }
  }

  void _showSlotTp1Popup(BuildContext context, int slot, String tp1Code) {
    showLiquidGlassDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '槽位 #$slot · TP1 调音码',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1C1C1E),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F2F7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                tp1Code,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontFamily: 'monospace',
                  color: Color(0xFF1C1C1E),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('关闭'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: tp1Code));
                    widget.ctrl.showMessage('已复制槽位 #$slot 的 TP1 调音码');
                    Navigator.pop(ctx);
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('复制 TP1 码'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showImportDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final textCtrl = TextEditingController();
    final defaultName = widget.ctrl.nextCustomPresetName();
    showLiquidGlassDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '粘贴导入调音码 / JSON',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1C1C1E),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: '预设名称（选填）',
                hintText: '留空自动命名为「$defaultName」',
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.9),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: textCtrl,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: '粘贴 TP1:... 分享调音码或 JSON 内容',
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.9),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    try {
                      widget.ctrl.importEqCode(
                        textCtrl.text,
                        customName: nameCtrl.text,
                      );
                      Navigator.pop(ctx);
                    } catch (e) {
                      widget.ctrl.showMessage('导入失败: $e', error: true);
                    }
                  },
                  child: const Text('导入应用'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeletePreset(BuildContext context, StudioEqPresetItem item) {
    showLiquidGlassDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '删除预设',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1C1C1E),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '确定要删除预设「${item.name}」吗？',
              style: const TextStyle(fontSize: 14, color: Color(0xFF3A3A3C)),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFF3B30),
                  ),
                  onPressed: () {
                    widget.ctrl.deletePreset(item);
                    Navigator.pop(ctx);
                  },
                  child: const Text('确认删除'),
                ),
              ],
            ),
          ],
        ),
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 118),
      children: [
        // Top Header & Hardware Unlock Explanation Banner
        LiquidGlassCard(
          tintColor: const Color(0xFFF0F7FF),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF007AFF), Color(0xFF5856D6)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Air Pods Pro 底层 10 段参量均衡器（PEQ）',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1C1C1E),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      ctrl.isConnected
                          ? '已绕过官方锁定：直通 RACE 0x0E03 DSP 实时试听 + 双耳闪存断电记忆'
                          : '可先自由绘制频响曲线，连接 1563E Pro3 后一键写入耳机 DSP 永久记忆',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF6C6C70)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Interactive Frequency Response Curve Card
        LiquidGlassCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF007AFF).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '防削波余量: ${headroom.toStringAsFixed(1)} dB',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF007AFF),
                      ),
                    ),
                  ),
                  const Spacer(),
                  LiquidPressEffect(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() => _showQuickSliders = !_showQuickSliders),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Row(
                        children: [
                          Icon(
                            _showQuickSliders ? Icons.tune_rounded : Icons.equalizer_rounded,
                            size: 16,
                            color: const Color(0xFF007AFF),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _showQuickSliders ? '参量精调' : '10段推子',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF007AFF),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  LiquidPressEffect(
                    borderRadius: BorderRadius.circular(999),
                    onTap: ctrl.resetFlatEq,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Text(
                        '归零 0dB',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF6C6C70),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                height: 225,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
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
              const SizedBox(height: 8),
              const Text(
                '提示：可直接在曲线上按住圆点上下拖动增益 (dB)、左右拖动中心频点 (Hz)',
                style: TextStyle(fontSize: 11, color: Color(0xFF8E8E93)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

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
        LiquidGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.save_rounded, size: 19, color: Color(0xFF34C759)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '写入耳机硬件 DSP (断电记忆 · 跨设备生效)',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1C1C1E),
                      ),
                    ),
                  ),
                  LiquidGlassSwitch(
                    value: ctrl.liveRealtimePreview,
                    onChanged: (v) {
                      ctrl.liveRealtimePreview = v;
                      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                      ctrl.notifyListeners();
                      if (v) ctrl.pushRealtimeEqNow();
                    },
                  ),
                  const Text('边调边听', style: TextStyle(fontSize: 12, color: Color(0xFF6C6C70))),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Text(
                    '目标硬件槽位',
                    style: TextStyle(fontSize: 13, color: Color(0xFF3A3A3C)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Row(
                      children: List.generate(4, (i) {
                        final slot = i + 1;
                        final active = ctrl.targetFlashSlot == slot;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
                            child: LiquidPressEffect(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                ctrl.targetFlashSlot = slot;
                                // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                                ctrl.notifyListeners();
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: active
                                      ? const Color(0xFF007AFF)
                                      : const Color(0xFFF2F2F7),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Center(
                                  child: Text(
                                    '槽$slot',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                      color: active ? Colors.white : const Color(0xFF3A3A3C),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Builder(
                builder: (ctx) {
                  final slot = ctrl.targetFlashSlot;
                  final hw = ctrl.getHardwareSlot(slot);
                  final matched = ctrl.getSlotMatchedPreset(slot);
                  final hasData = hw != null && !hw.isEmpty;
                  final display = !ctrl.isConnected
                      ? '未连接耳机（连接后自动读取硬件槽位）'
                      : hw == null
                          ? (ctrl.isReadingHardwareSlots ? '正在读取耳机硬件槽位...' : '点击右侧刷新读取耳机槽位')
                          : hw.isEmpty
                              ? '空槽位'
                              : (matched?.name ?? '未知');
                  final codeToShow = hw?.tp1Code ?? ctrl.getSlotTp1Code(slot);
                  return LiquidPressEffect(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      if (!ctrl.isConnected) return;
                      if (hw == null) {
                        ctrl.refreshHardwareEqSlots();
                        return;
                      }
                      if (matched != null) {
                        _scrollToPreset(matched.id);
                      } else if (hasData) {
                        _showSlotTp1Popup(ctx, slot, codeToShow);
                      }
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F2F7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            matched != null
                                ? Icons.library_music_rounded
                                : hasData
                                    ? Icons.code_rounded
                                    : Icons.info_outline_rounded,
                            size: 15,
                            color: const Color(0xFF007AFF),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '当前槽$slot：$display',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF3A3A3C),
                              ),
                            ),
                          ),
                          if (ctrl.isConnected && ctrl.isReadingHardwareSlots)
                            const SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(strokeWidth: 1.8),
                            )
                          else if (matched != null || hasData)
                            Icon(
                              matched != null
                                  ? Icons.arrow_downward_rounded
                                  : Icons.unfold_more_rounded,
                              size: 15,
                              color: const Color(0xFF007AFF),
                            )
                          else if (ctrl.isConnected)
                            GestureDetector(
                              onTap: ctrl.refreshHardwareEqSlots,
                              child: const Icon(
                                Icons.refresh_rounded,
                                size: 16,
                                color: Color(0xFF007AFF),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: LiquidPressEffect(
                      onTap: ctrl.pushRealtimeEqNow,
                      child: AbsorbPointer(
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {},
                            icon: const Icon(Icons.hearing_rounded, size: 17),
                            label: const Text('实时试听'),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: LiquidPressEffect(
                      onTap: ctrl.isSavingEqSlot ? null : ctrl.saveEqToEarbudFlash,
                      child: AbsorbPointer(
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: ctrl.isSavingEqSlot ? null : () {},
                            icon: ctrl.isSavingEqSlot
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.bolt_rounded, size: 18),
                            label: Text(ctrl.isSavingEqSlot ? '正在写入双耳闪存...' : '永久写入双耳 DSP'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Curated Presets & Share/Import/Export
        LiquidGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.library_music_rounded, size: 19, color: Color(0xFF007AFF)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '1563E Pro3 声学靶向预设',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1C1C1E),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '复制调音分享码',
                    onPressed: () {
                      final code = ctrl.exportCurrentEqCode();
                      Clipboard.setData(ClipboardData(text: code));
                      ctrl.showMessage('已复制 TP1 调音码到剪贴板');
                    },
                    icon: const Icon(Icons.copy_all_rounded, size: 20, color: Color(0xFF007AFF)),
                  ),
                  IconButton(
                    tooltip: '粘贴调音码',
                    onPressed: () => _showImportDialog(context),
                    icon: const Icon(Icons.content_paste_go_rounded, size: 20, color: Color(0xFF007AFF)),
                  ),
                  IconButton(
                    tooltip: '导入 JSON 文件',
                    onPressed: ctrl.importEqJsonFile,
                    icon: const Icon(Icons.file_open_rounded, size: 20, color: Color(0xFF007AFF)),
                  ),
                  IconButton(
                    tooltip: '导出 JSON 文件',
                    onPressed: ctrl.exportEqJsonFile,
                    icon: const Icon(Icons.download_rounded, size: 20, color: Color(0xFF007AFF)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...ctrl.visiblePresets.map((p) {
                final active = ctrl.activePresetId == p.id;
                return Padding(
                  key: _keyForPreset(p.id),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: LiquidPressEffect(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => ctrl.selectPresetItem(p),
                    onLongPress: () => _confirmDeletePreset(context, p),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFF007AFF).withValues(alpha: 0.1)
                            : const Color(0xFFF2F2F7),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: active
                              ? const Color(0xFF007AFF).withValues(alpha: 0.45)
                              : Colors.transparent,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.name,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: active
                                        ? const Color(0xFF007AFF)
                                        : const Color(0xFF1C1C1E),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  p.subtitle,
                                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF8E8E93)),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            active ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
                            color: active ? const Color(0xFF007AFF) : const Color(0xFFC7C7CC),
                          ),
                        ],
                      ),
                    ),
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
    return LiquidGlassCard(
      padding: const EdgeInsets.all(14),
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
                  child: LiquidPressEffect(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      ctrl.selectedBandIndex = i;
                      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                      ctrl.notifyListeners();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      decoration: BoxDecoration(
                        color: active ? const Color(0xFF007AFF) : const Color(0xFFF2F2F7),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'B${i + 1} · $fLabel',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                          color: active ? Colors.white : const Color(0xFF3A3A3C),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '频段 B${selectedIdx + 1}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1C1C1E),
                ),
              ),
              const Spacer(),
              ...BandFilterType.values.map((t) {
                final label = t == BandFilterType.lowshelf
                    ? '低架'
                    : t == BandFilterType.highshelf
                        ? '高架'
                        : '峰值';
                final active = band.type == t;
                return Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: LiquidPressEffect(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => ctrl.updateBand(selectedIdx, band.copyWith(type: t)),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFF007AFF).withValues(alpha: 0.14)
                            : const Color(0xFFF2F2F7),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                          color: active ? const Color(0xFF007AFF) : const Color(0xFF6C6C70),
                        ),
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(width: 6),
              LiquidGlassSwitch(
                value: band.enabled,
                onChanged: (v) => ctrl.updateBand(selectedIdx, band.copyWith(enabled: v)),
              ),
            ],
          ),
          const SizedBox(height: 8),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('增益 (Gain)', style: TextStyle(fontSize: 12.5, color: Color(0xFF3A3A3C))),
              Text(
                '${band.gain >= 0 ? "+" : ""}${band.gain.toStringAsFixed(1)} dB',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF007AFF)),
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

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('中心频点 (Frequency)', style: TextStyle(fontSize: 12.5, color: Color(0xFF3A3A3C))),
              Text(
                '${band.freq.round()} Hz',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF007AFF)),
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

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('品质因数带宽 (Q 值)', style: TextStyle(fontSize: 12.5, color: Color(0xFF3A3A3C))),
              Text(
                band.q.toStringAsFixed(2),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF007AFF)),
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
    return LiquidGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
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
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF007AFF)),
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
                  Text(fLabel, style: const TextStyle(fontSize: 10, color: Color(0xFF8E8E93))),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}