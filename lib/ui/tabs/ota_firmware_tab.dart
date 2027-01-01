import 'package:material_ui/material_ui.dart';

import '../../protocol/fota_flasher.dart';
import '../../protocol/fota_package.dart';
import '../../protocol/yfy_controller.dart';
import '../../state/studio_controller.dart';
import '../widgets/liquid_glass.dart';

class OtaFirmwareTab extends StatefulWidget {
  final StudioController ctrl;

  const OtaFirmwareTab({super.key, required this.ctrl});

  @override
  State<OtaFirmwareTab> createState() => _OtaFirmwareTabState();
}

class _OtaFirmwareTabState extends State<OtaFirmwareTab> {
  String _selectedFlyccProject = 'S82';
  final TextEditingController _flyccVerCtrl = TextEditingController(text: '31.6.82.8');
  final TextEditingController _customVerPatchCtrl = TextEditingController();
  final TextEditingController _customDumpAddrCtrl = TextEditingController(text: '0x1A6000');
  final TextEditingController _customDumpLenCtrl = TextEditingController(text: '0x1000');

  @override
  void dispose() {
    _flyccVerCtrl.dispose();
    _customVerPatchCtrl.dispose();
    _customDumpAddrCtrl.dispose();
    _customDumpLenCtrl.dispose();
    super.dispose();
  }

  InputDecoration _iosInput(String label, {String? helper}) {
    return InputDecoration(
      labelText: label,
      helperText: helper,
      isDense: true,
      filled: true,
      fillColor: const Color(0xFFF2F2F7),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  void _openHeaderPatchDialog(BuildContext context) {
    final pkg = widget.ctrl.primaryFwInfo;
    _customVerPatchCtrl.text = pkg?.version ?? 'V31.6.82.18.CUSTOM';
    showLiquidGlassDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '自制 FOTA 包头 SHA-256 重算与版本号编辑',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1C1C1E),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              '当你修改了洛达 FOTA .bin 偏移 0x100 之后的分区负载后，必须重算前 32 字节 SHA-256 摘要，耳机端 0x1C01 完整性校验才会放行。',
              style: TextStyle(fontSize: 12.5, height: 1.45, color: Color(0xFF6C6C70)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _customVerPatchCtrl,
              decoration: _iosInput(
                'TLV 0x0013 固件版本标识',
                helper: '保留板型代号（如 31.6.82.xx）可自动通过板型门禁',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.ctrl.repairAndPatchCustomFirmware(
                      newVersion: _customVerPatchCtrl.text,
                      exportToDisk: false,
                    );
                  },
                  child: const Text('仅重算'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.ctrl.repairAndPatchCustomFirmware(
                      newVersion: _customVerPatchCtrl.text,
                      exportToDisk: true,
                    );
                  },
                  child: const Text('重算并导出'),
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
    final pkg = ctrl.primaryFwInfo;
    final pkg2 = ctrl.secondaryFwInfo;
    final presets = getDumpPresetsForChip(ctrl.deviceInfo?.chipName, ctrl.deviceInfo?.projectCode);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 118),
      children: [
        // Section 1: Custom Local OTA Firmware Flasher & Modding Helper
        LiquidGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.system_update_alt_rounded, color: Color(0xFF007AFF), size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '自制 OTA 固件刷入工作台',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
                    ),
                  ),
                  LiquidPressEffect(
                    borderRadius: BorderRadius.circular(999),
                    onTap: ctrl.isFlashing ? null : ctrl.loadDemo1563ECustomFirmware,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF007AFF).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.science_rounded, size: 14, color: Color(0xFF007AFF)),
                          SizedBox(width: 4),
                          Text(
                            '示例包',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF007AFF)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                '支持洛达 AB1563E (libfota1562 双耳中继同步 / 左右分包 L+R) 与 AB1571AM (MCSync)，先写入暂存区完成硬件 0x1C01 SHA-256 校验后再激活重启。',
                style: TextStyle(fontSize: 12, height: 1.45, color: Color(0xFF8E8E93)),
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: LiquidPressEffect(
                      onTap: ctrl.isFlashing ? null : ctrl.pickPrimaryFirmwareFile,
                      child: AbsorbPointer(
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF007AFF).withValues(alpha: 0.12),
                              foregroundColor: const Color(0xFF007AFF),
                            ),
                            onPressed: ctrl.isFlashing ? null : () {},
                            icon: const Icon(Icons.folder_open_rounded, size: 18),
                            label: Text(pkg == null ? '选择主包 (.bin)' : '更换主包'),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LiquidPressEffect(
                      onTap: ctrl.isFlashing
                          ? null
                          : (pkg2 == null ? ctrl.pickSecondaryFirmwareFile : ctrl.clearSecondaryFirmware),
                      child: AbsorbPointer(
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: ctrl.isFlashing ? null : () {},
                            icon: Icon(pkg2 == null ? Icons.add_rounded : Icons.clear_rounded, size: 18),
                            label: Text(pkg2 == null ? '右耳分包 (_R)' : '移除副耳包'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              if (pkg != null) ...[
                const SizedBox(height: 14),
                _FotaInspectorBox(
                  title: ctrl.primaryFwName ?? 'primary.bin',
                  info: pkg,
                  onOpenRepacker: () => _openHeaderPatchDialog(context),
                ),
              ],
              if (pkg2 != null) ...[
                const SizedBox(height: 10),
                _FotaInspectorBox(
                  title: '第二声道包: ${ctrl.secondaryFwName ?? "partner.bin"}',
                  info: pkg2,
                ),
              ],

              const SizedBox(height: 10),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '自制固件开发者模式 (允许自定义版本号跨代刷入)',
                  style: TextStyle(fontSize: 13.5, color: Color(0xFF1C1C1E)),
                ),
                subtitle: const Text(
                  '保持芯片架构锁与电量/SHA-256 保护，放行自定义 TLV 版本号',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF8E8E93)),
                ),
                value: ctrl.developerCustomOverride,
                onChanged: ctrl.isFlashing
                    ? null
                    : (v) {
                        ctrl.developerCustomOverride = v;
                        // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                        ctrl.notifyListeners();
                      },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '单机 / 单耳恢复模式 (仅刷当前直连单耳)',
                  style: TextStyle(fontSize: 13.5, color: Color(0xFF1C1C1E)),
                ),
                subtitle: const Text(
                  '默认关闭（推荐双耳同时取出同步刷入）',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF8E8E93)),
                ),
                value: ctrl.singleUnitMode,
                onChanged: ctrl.isFlashing
                    ? null
                    : (v) {
                        ctrl.singleUnitMode = v;
                        // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                        ctrl.notifyListeners();
                      },
              ),

              if (ctrl.flashProgress != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F2F7),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              ctrl.flashProgress!.message,
                              style: const TextStyle(fontSize: 12.5, color: Color(0xFF1C1C1E)),
                            ),
                          ),
                          Text(
                            '${ctrl.flashProgress!.percent}%',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF007AFF),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (ctrl.flashProgress!.percent / 100.0).clamp(0.0, 1.0),
                          minHeight: 7,
                          backgroundColor: const Color(0xFFD1D1D6),
                          valueColor: const AlwaysStoppedAnimation(Color(0xFF007AFF)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 14),
              if (ctrl.pendingCommitFn != null)
                LiquidPressEffect(
                  onTap: ctrl.isFlashing ? null : ctrl.confirmPendingCommit,
                  child: AbsorbPointer(
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF34C759),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: ctrl.isFlashing ? null : () {},
                        icon: const Icon(Icons.verified_rounded),
                        label: const Text('校验已通过 · 立即提交激活新固件'),
                      ),
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    if (ctrl.isFlashing)
                      Expanded(
                        child: LiquidPressEffect(
                          onTap: ctrl.cancelFlashing,
                          child: AbsorbPointer(
                            child: SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () {},
                                icon: const Icon(Icons.cancel_outlined, color: Color(0xFFFF3B30)),
                                label: const Text('安全中止写入', style: TextStyle(color: Color(0xFFFF3B30))),
                              ),
                            ),
                          ),
                        ),
                      )
                    else ...[
                      Expanded(
                        child: LiquidPressEffect(
                          onTap: pkg == null ? null : () => _openHeaderPatchDialog(context),
                          child: AbsorbPointer(
                            child: SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: pkg == null ? null : () {},
                                icon: const Icon(Icons.build_circle_outlined, size: 17),
                                label: const Text('重算 / 改版号'),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: LiquidPressEffect(
                          onTap: pkg == null
                              ? null
                              : () => ctrl.startFirmwareStaging(autoCommit: false),
                          child: AbsorbPointer(
                            child: SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: pkg == null ? null : () {},
                                icon: const Icon(Icons.flash_on_rounded, size: 17),
                                label: const Text('开始刷入校验'),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Section 2: Official FlyCC Stock Base-Package Fetcher
        LiquidGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.cloud_download_rounded, color: Color(0xFF5856D6), size: 21),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '一键拉取云飞扬 FlyCC 官方底包',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                '按板型获取官方原厂 FOTA .bin 底包，可保存用于解包修改，或直接载入上方刷机槽恢复原厂。',
                style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedFlyccProject,
                      isExpanded: true,
                      dropdownColor: Colors.white,
                      decoration: _iosInput('悦虎板型代号'),
                      items: knownFlyccProjects.entries
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(
                                '${e.key} · ${e.value.chip}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _selectedFlyccProject = v;
                          if (v == 'S82') _flyccVerCtrl.text = '31.6.82.8';
                          if (v == 'S62') _flyccVerCtrl.text = '31.6.62.15';
                          if (v == 'S505') _flyccVerCtrl.text = '310.6.505.150';
                          if (v == 'S705') _flyccVerCtrl.text = 'V310.1.705.50';
                          if (v == 'S865') _flyccVerCtrl.text = 'V310.1.865.8';
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: TextField(
                      controller: _flyccVerCtrl,
                      decoration: _iosInput('基准版本号'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (ctrl.deviceInfo?.projectCode != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: LiquidPressEffect(
                        onTap: () {
                          final p = ctrl.deviceInfo!.projectCode!;
                          if (knownFlyccProjects.containsKey(p)) {
                            setState(() {
                              _selectedFlyccProject = p;
                              if (ctrl.deviceInfo?.firmwareVersion != null) {
                                _flyccVerCtrl.text = ctrl.deviceInfo!.firmwareVersion!;
                              }
                            });
                          }
                        },
                        child: AbsorbPointer(
                          child: OutlinedButton(
                            onPressed: () {},
                            child: const Text('填入已连耳机'),
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: LiquidPressEffect(
                      onTap: ctrl.isCheckingOfficialOta
                          ? null
                          : () => ctrl.checkOfficialBaseFirmware(
                                project: _selectedFlyccProject,
                                version: _flyccVerCtrl.text,
                              ),
                      child: AbsorbPointer(
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF007AFF).withValues(alpha: 0.12),
                              foregroundColor: const Color(0xFF007AFF),
                            ),
                            onPressed: ctrl.isCheckingOfficialOta ? null : () {},
                            icon: ctrl.isCheckingOfficialOta
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.manage_search_rounded, size: 18),
                            label: Text(ctrl.isCheckingOfficialOta ? '正在查询...' : '查询官方最新底包'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (ctrl.officialOtaResult != null && ctrl.officialOtaResult!.files.isNotEmpty) ...[
                const SizedBox(height: 12),
                ...ctrl.officialOtaResult!.files.map(
                  (f) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F2F7),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                f.filename,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1C1C1E),
                                ),
                              ),
                              Text(
                                '声道: ${f.role} · 最新: ${ctrl.officialOtaResult!.latestVersion ?? "官方底包"}',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF8E8E93)),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: ctrl.isDownloadingOfficialOta
                              ? null
                              : () => ctrl.downloadOfficialFile(f, loadIntoFlasher: false),
                          child: const Text('导出'),
                        ),
                        FilledButton.tonal(
                          onPressed: ctrl.isDownloadingOfficialOta
                              ? null
                              : () => ctrl.downloadOfficialFile(f, loadIntoFlasher: true),
                          child: const Text('载入'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Section 3: Read-Only SPI Flash Dumper (RACE 0x0403)
        LiquidGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.sim_card_download_rounded, color: Color(0xFF34C759), size: 21),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '原机固件提取备份 (只读 0x0403)',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [false, true].map((isPartner) {
                      final active = ctrl.dumpPartnerBud == isPartner;
                      return Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: LiquidPressEffect(
                          borderRadius: BorderRadius.circular(999),
                          onTap: ctrl.isDumping
                              ? null
                              : () {
                                  ctrl.dumpPartnerBud = isPartner;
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
                              isPartner ? '副耳' : '主耳',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                color: active ? Colors.white : const Color(0xFF3A3A3C),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                '零写入纯只读提取 1563E 内部 4MB 闪存分区（256B/页），建议改机前先备份 NVDM 与 ROFS 分区。',
                style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
              ),
              const SizedBox(height: 12),
              ...presets.map(
                (p) => Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F2F7),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.title,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1C1C1E),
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
                      const SizedBox(width: 8),
                      LiquidPressEffect(
                        borderRadius: BorderRadius.circular(999),
                        onTap: ctrl.isDumping
                            ? null
                            : () => ctrl.runFlashDump(
                                  startAddr: p.startAddr,
                                  length: p.length,
                                  labelId: p.id,
                                ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: const Color(0xFF007AFF).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            '提取',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF007AFF),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customDumpAddrCtrl,
                      decoration: _iosInput('起始地址 (Hex)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _customDumpLenCtrl,
                      decoration: _iosInput('长度 (Hex)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  LiquidPressEffect(
                    onTap: ctrl.isDumping
                        ? null
                        : () {
                            final start = int.tryParse(
                              _customDumpAddrCtrl.text.trim().replaceFirst(RegExp(r'^0x', caseSensitive: false), ''),
                              radix: 16,
                            );
                            final len = int.tryParse(
                              _customDumpLenCtrl.text.trim().replaceFirst(RegExp(r'^0x', caseSensitive: false), ''),
                              radix: 16,
                            );
                            if (start == null || len == null) {
                              ctrl.showMessage('请输入有效的十六进制地址与长度 (256字节对齐)', error: true);
                              return;
                            }
                            ctrl.runFlashDump(
                              startAddr: start,
                              length: len,
                              labelId: 'custom_0x${start.toRadixString(16)}',
                            );
                          },
                    child: AbsorbPointer(
                      child: OutlinedButton(
                        onPressed: ctrl.isDumping ? null : () {},
                        child: const Text('读取'),
                      ),
                    ),
                  ),
                ],
              ),
              if (ctrl.isDumping && ctrl.dumpProgress != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(
                        value: (ctrl.dumpProgress!.percent / 100.0).clamp(0.0, 1.0),
                        minHeight: 7,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${ctrl.dumpProgress!.pagesRead}/${ctrl.dumpProgress!.pagesTotal} 页',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF1D8348)),
                    ),
                    TextButton(onPressed: ctrl.cancelDump, child: const Text('取消')),
                  ],
                ),
              ],
              if (ctrl.lastDumpBytes != null && ctrl.lastDumpFilename != null) ...[
                const SizedBox(height: 12),
                LiquidPressEffect(
                  onTap: ctrl.saveLastDumpToFile,
                  child: AbsorbPointer(
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () {},
                        icon: const Icon(Icons.save_alt_rounded),
                        label: Text(
                          '导出保存 ${ctrl.lastDumpFilename} (${(ctrl.lastDumpBytes!.length / 1024).toStringAsFixed(1)} KB)',
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FotaInspectorBox extends StatelessWidget {
  final String title;
  final FotaPackageInfo info;
  final VoidCallback? onOpenRepacker;

  const _FotaInspectorBox({
    required this.title,
    required this.info,
    this.onOpenRepacker,
  });

  @override
  Widget build(BuildContext context) {
    final compLabel = info.compressionType == 1
        ? 'LZMA'
        : info.compressionType == 2
            ? 'LZMA-AES'
            : info.compressionType == 0
                ? 'RAW 未压缩'
                : 'Type(${info.compressionType})';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: info.sha256Valid ? const Color(0xFF34C759) : const Color(0xFFFF9500),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                info.sha256Valid ? Icons.verified_rounded : Icons.warning_amber_rounded,
                size: 18,
                color: info.sha256Valid ? const Color(0xFF34C759) : const Color(0xFFFF9500),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${(info.fileSize / 1024).toStringAsFixed(1)} KB',
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF8E8E93)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _TagChip('SHA-256: ${info.sha256Valid ? "有效" : "待重算"}'),
              _TagChip('芯片: ${info.targetChip ?? info.chipFamily.name}'),
              _TagChip('板型: ${info.targetProject ?? "未标注"}'),
              _TagChip('版本: ${info.version ?? "未标注"}'),
              _TagChip('压缩: $compLabel'),
              if (info.sideHint != null) _TagChip('声道: ${info.sideHint!.toUpperCase()}'),
              _TagChip('分区段: ${info.movers.length} 段'),
            ],
          ),
          if (info.movers.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...info.movers.asMap().entries.map(
              (e) => Text(
                '  • Mover[${e.key}]: 0x${e.value.srcOffset.toRadixString(16).toUpperCase()} -> 0x${e.value.dstAddress.toRadixString(16).toUpperCase()} (${(e.value.length / 1024).toStringAsFixed(1)} KB)',
                style: const TextStyle(fontSize: 11, color: Color(0xFF6C6C70)),
              ),
            ),
          ],
          if (!info.sha256Valid && onOpenRepacker != null) ...[
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: onOpenRepacker,
              icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
              label: const Text('一键重算修复 SHA-256'),
            ),
          ],
        ],
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  final String text;
  const _TagChip(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: const TextStyle(fontSize: 11, color: Color(0xFF3A3A3C))),
    );
  }
}