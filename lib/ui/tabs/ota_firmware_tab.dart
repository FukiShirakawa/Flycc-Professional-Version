import 'package:material_ui/material_ui.dart';

import '../../protocol/fota_flasher.dart';
import '../../protocol/fota_package.dart';
import '../../protocol/yfy_controller.dart';
import '../../state/studio_controller.dart';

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

  void _openHeaderPatchDialog(BuildContext context) {
    final pkg = widget.ctrl.primaryFwInfo;
    _customVerPatchCtrl.text = pkg?.version ?? 'V31.6.82.18.CUSTOM';
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('自制 FOTA 包头 SHA-256 重算与版本号编辑'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '当你修改了洛达 FOTA .bin 偏移 0x100 之后的分区负载（如替换 48kHz 提示音、修补 DSP 或功能位）后，必须重算前 32 字节 SHA-256 摘要，耳机端 0x1C01 完整性校验才会放行。',
              style: TextStyle(fontSize: 12.5, height: 1.45, color: Color(0xFFCBD5E1)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _customVerPatchCtrl,
              decoration: const InputDecoration(
                labelText: 'TLV 0x0013 固件版本标识',
                helperText: '保留板型代号（如 31.6.82.xx）可自动通过板型门禁',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.ctrl.repairAndPatchCustomFirmware(
                newVersion: _customVerPatchCtrl.text,
                exportToDisk: false,
              );
            },
            child: const Text('仅内存重算更新'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.ctrl.repairAndPatchCustomFirmware(
                newVersion: _customVerPatchCtrl.text,
                exportToDisk: true,
              );
            },
            child: const Text('重算并导出 .bin'),
          ),
        ],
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        // Section 1: Custom Local OTA Firmware Flasher & Modding Helper
        _OtaSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.system_update_alt_rounded, color: Color(0xFF22D3EE), size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '自制 OTA 固件刷入工作台 (1563E Pro3 优先适配)',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: ctrl.isFlashing ? null : ctrl.loadDemo1563ECustomFirmware,
                    icon: const Icon(Icons.science_rounded, size: 16),
                    label: const Text('载入 1563E 示例包'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                '支持洛达 AB1563E (libfota1562 双耳中继同步 / 左右分包 L+R) 与 AB1571AM (MCSync)，先写入暂存区完成硬件 0x1C01 SHA-256 校验后再激活重启。',
                style: TextStyle(fontSize: 12, height: 1.45, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: ctrl.isFlashing ? null : ctrl.pickPrimaryFirmwareFile,
                      icon: const Icon(Icons.folder_open_rounded, size: 18),
                      label: Text(pkg == null ? '选择主固件包 (.bin)' : '更换主固件包'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: ctrl.isFlashing
                          ? null
                          : (pkg2 == null ? ctrl.pickSecondaryFirmwareFile : ctrl.clearSecondaryFirmware),
                      icon: Icon(pkg2 == null ? Icons.add_rounded : Icons.clear_rounded, size: 18),
                      label: Text(pkg2 == null ? '可选: 右耳分包 (_R)' : '移除副耳独立包'),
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
                  style: TextStyle(fontSize: 13.5),
                ),
                subtitle: const Text(
                  '保持芯片架构锁 (禁止跨芯片误刷) 与电量/SHA-256 保护，放行自定义 TLV 版本号',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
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
                  style: TextStyle(fontSize: 13.5),
                ),
                subtitle: const Text(
                  '默认关闭（推荐双耳同时取出同步刷入）；单耳掉队救砖或头戴式单芯片时可开启',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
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
                    color: const Color(0xFF0B1120),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1E293B)),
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
                              style: const TextStyle(fontSize: 12.5, color: Colors.white),
                            ),
                          ),
                          Text(
                            '${ctrl.flashProgress!.percent}%',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF38BDF8),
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
                          backgroundColor: const Color(0xFF1E293B),
                          valueColor: const AlwaysStoppedAnimation(Color(0xFF22D3EE)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 14),
              if (ctrl.pendingCommitFn != null)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: ctrl.isFlashing ? null : ctrl.confirmPendingCommit,
                    icon: const Icon(Icons.verified_rounded),
                    label: const Text('校验已通过 · 立即提交激活新固件 (DualCommit 0x1C02)'),
                  ),
                )
              else
                Row(
                  children: [
                    if (ctrl.isFlashing)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: ctrl.cancelFlashing,
                          icon: const Icon(Icons.cancel_outlined, color: Color(0xFFF87171)),
                          label: const Text('安全中止写入'),
                        ),
                      )
                    else ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: pkg == null ? null : () => _openHeaderPatchDialog(context),
                          icon: const Icon(Icons.build_circle_outlined, size: 18),
                          label: const Text('重算 SHA-256 / 改版号'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: pkg == null
                              ? null
                              : () => ctrl.startFirmwareStaging(autoCommit: false),
                          icon: const Icon(Icons.flash_on_rounded, size: 18),
                          label: const Text('开始刷入并校验'),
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
        _OtaSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.cloud_download_rounded, color: Color(0xFF818CF8), size: 21),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '一键拉取云飞扬 FlyCC 官方底包 (做包基础 / 救砖回滚)',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                '直接按板型获取官方原厂 FOTA .bin 底包，可保存到手机/电脑用于解包定制提示音与参数，或直接载入上方刷机槽恢复原厂。',
                style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedFlyccProject,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: '悦虎板型代号',
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF0B1120),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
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
                      decoration: InputDecoration(
                        labelText: '基准版本号',
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF0B1120),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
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
                      child: OutlinedButton(
                        onPressed: () {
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
                        child: const Text('填入当前已连耳机'),
                      ),
                    ),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: ctrl.isCheckingOfficialOta
                          ? null
                          : () => ctrl.checkOfficialBaseFirmware(
                                project: _selectedFlyccProject,
                                version: _flyccVerCtrl.text,
                              ),
                      icon: ctrl.isCheckingOfficialOta
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.manage_search_rounded, size: 18),
                      label: Text(ctrl.isCheckingOfficialOta ? '正在查询云端...' : '查询官方最新底包'),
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
                      color: const Color(0xFF0B1120),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF1E293B)),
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
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                '声道角色: ${f.role} · 最新版本: ${ctrl.officialOtaResult!.latestVersion ?? "官方底包"}',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: ctrl.isDownloadingOfficialOta
                              ? null
                              : () => ctrl.downloadOfficialFile(f, loadIntoFlasher: false),
                          child: const Text('导出底包'),
                        ),
                        FilledButton.tonal(
                          onPressed: ctrl.isDownloadingOfficialOta
                              ? null
                              : () => ctrl.downloadOfficialFile(f, loadIntoFlasher: true),
                          child: const Text('载入刷机'),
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
                  const Icon(Icons.sim_card_download_rounded, color: Color(0xFF34D399), size: 21),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '原机固件提取备份 (SPI Flash 只读 Dump · 0x0403)',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('主耳')),
                      ButtonSegment(value: true, label: Text('副耳')),
                    ],
                    selected: {ctrl.dumpPartnerBud},
                    onSelectionChanged: ctrl.isDumping
                        ? null
                        : (s) {
                            ctrl.dumpPartnerBud = s.first;
                            // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                            ctrl.notifyListeners();
                          },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                '零写入纯只读提取 1563E 内部 4MB 闪存分区（256B/页），强烈建议魔改刷机前先提取备份一份 NVDM 与 ROFS 分区！',
                style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 12),
              ...presets.map(
                (p) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: const Color(0xFF0B1120),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFF1E293B)),
                  ),
                  child: ListTile(
                    dense: true,
                    title: Text(
                      p.title,
                      style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                    subtitle: Text(
                      p.subtitle,
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: ctrl.isDumping
                          ? null
                          : () => ctrl.runFlashDump(
                                startAddr: p.startAddr,
                                length: p.length,
                                labelId: p.id,
                              ),
                      child: const Text('提取'),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customDumpAddrCtrl,
                      decoration: InputDecoration(
                        labelText: '自定义起始地址 (Hex)',
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF0B1120),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _customDumpLenCtrl,
                      decoration: InputDecoration(
                        labelText: '字节长度 (Hex)',
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF0B1120),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: ctrl.isDumping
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
                            ctrl.runFlashDump(startAddr: start, length: len, labelId: 'custom_0x${start.toRadixString(16)}');
                          },
                    child: const Text('读取区间'),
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
                      style: const TextStyle(fontSize: 12, color: Color(0xFF34D399)),
                    ),
                    TextButton(onPressed: ctrl.cancelDump, child: const Text('取消')),
                  ],
                ),
              ],
              if (ctrl.lastDumpBytes != null && ctrl.lastDumpFilename != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: ctrl.saveLastDumpToFile,
                    icon: const Icon(Icons.save_alt_rounded),
                    label: Text(
                      '导出保存 ${ctrl.lastDumpFilename} (${(ctrl.lastDumpBytes!.length / 1024).toStringAsFixed(1)} KB)',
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
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: info.sha256Valid ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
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
                color: info.sha256Valid ? const Color(0xFF34D399) : const Color(0xFFFBBF24),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${(info.fileSize / 1024).toStringAsFixed(1)} KB',
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _TagChip('SHA-256: ${info.sha256Valid ? "校验有效" : "不一致 (需重算)"}'),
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
                '  • 分区 Mover[${e.key}]: 包偏移 0x${e.value.srcOffset.toRadixString(16).toUpperCase()} -> Flash 目标 0x${e.value.dstAddress.toRadixString(16).toUpperCase()} (${(e.value.length / 1024).toStringAsFixed(1)} KB)',
                style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
              ),
            ),
          ],
          if (!info.sha256Valid && onOpenRepacker != null) ...[
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: onOpenRepacker,
              icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
              label: const Text('一键重算修复此自制固件的 SHA-256 头部校验'),
            ),
          ],
        ],
      ),
    );
  }
}

class _OtaSectionCard extends StatelessWidget {
  final Widget child;
  const _OtaSectionCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF111827),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFF1F2937)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: child,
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
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: const TextStyle(fontSize: 11, color: Color(0xFFE2E8F0))),
    );
  }
}
