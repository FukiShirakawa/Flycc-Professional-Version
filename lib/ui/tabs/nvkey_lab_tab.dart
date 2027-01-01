import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../protocol/race_protocol.dart';
import '../../state/studio_controller.dart';

class NvkeyLabTab extends StatefulWidget {
  final StudioController ctrl;

  const NvkeyLabTab({super.key, required this.ctrl});

  @override
  State<NvkeyLabTab> createState() => _NvkeyLabTabState();
}

class _NvkeyLabTabState extends State<NvkeyLabTab> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _snMainCtrl = TextEditingController();
  final TextEditingController _snLeftCtrl = TextEditingController();
  final TextEditingController _snRightCtrl = TextEditingController();
  final TextEditingController _modelCtrl = TextEditingController();

  // AppleCare+ 服务计划卡片预览状态（仅本地样式与档案记录，实际 iOS 显示仍由 Apple 服务器按 0xFB01 校验）
  bool _acEnabled = true;
  DateTime _acExpireDate = DateTime(2027, 10, 31);

  final TextEditingController _nvKeyIdCtrl = TextEditingController(text: '0xFC06');
  final TextEditingController _nvHexValCtrl = TextEditingController();
  final TextEditingController _rawRaceHexCtrl = TextEditingController(text: '05 5A 02 00 01 03');
  String? _nvAsciiPreview;
  bool _syncPartnerNv = true;
  double? _chimeVolDraft;

  static const List<({int key, String label})> quick1563ENvkeys = [
    (key: 0x1002, label: '0x1002 芯片型号'),
    (key: 0xFC06, label: '0xFC06 固件版本号'),
    (key: 0xFB00, label: '0xFB00 Apple 弹窗模式位'),
    (key: 0xFB01, label: '0xFB01 充电仓主序列号'),
    (key: 0xFB02, label: '0xFB02 Apple 硬件型号'),
    (key: 0xFB17, label: '0xFB17 左耳序列号'),
    (key: 0xFB18, label: '0xFB18 右耳序列号'),
    (key: 0xF203, label: '0xF203 经典蓝牙名称'),
    (key: 0x3901, label: '0x3901 iOS 弹窗名称'),
    (key: 0xF233, label: '0xF233 1563E PEQ 路径表'),
    (key: 0xF234, label: '0xF234 1563E PEQ 预设组'),
    (key: 0xE084, label: '0xE084 提示音音量表'),
    (key: 0xE440, label: '0xE440 A2DP 延迟表'),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncIdentityFieldsFromDevice();
  }

  void _syncIdentityFieldsFromDevice() {
    final info = widget.ctrl.deviceInfo;
    if (info == null) return;
    if (_nameCtrl.text.isEmpty && info.bluetoothName != null) {
      _nameCtrl.text = info.bluetoothName!;
    }
    if (_snMainCtrl.text.isEmpty && info.serialMain != null) {
      _snMainCtrl.text = info.serialMain!;
    }
    if (_snLeftCtrl.text.isEmpty && info.serialLeft != null) {
      _snLeftCtrl.text = info.serialLeft!;
    }
    if (_snRightCtrl.text.isEmpty && info.serialRight != null) {
      _snRightCtrl.text = info.serialRight!;
    }
    if (_modelCtrl.text.isEmpty && info.modelNumber != null) {
      _modelCtrl.text = info.modelNumber!;
    }
  }

  int? _parseNvkeyId() {
    final clean = _nvKeyIdCtrl.text.trim().replaceFirst(RegExp(r'^0x', caseSensitive: false), '');
    return int.tryParse(clean, radix: 16);
  }

  Future<void> _readCustomNvkey() async {
    final race = widget.ctrl.race;
    if (race == null || !widget.ctrl.isConnected) {
      widget.ctrl.showMessage('请先连接耳机后再读取 NVKEY', error: true);
      return;
    }
    final key = _parseNvkeyId();
    if (key == null || key < 0 || key > 0xFFFF) {
      widget.ctrl.showMessage('请输入有效的 16 位十六进制 NVKEY (如 0xFC06)', error: true);
      return;
    }
    try {
      final raw = await race.readNvkey(key);
      if (raw == null || raw.isEmpty) {
        setState(() {
          _nvHexValCtrl.text = '';
          _nvAsciiPreview = '(当前固件未存储此 NVKEY 或长度为 0)';
        });
        return;
      }
      setState(() {
        _nvHexValCtrl.text = toHex(raw, separator: ' ').toUpperCase();
        _nvAsciiPreview = decodePrintableAscii(raw) ?? utf8.decode(raw, allowMalformed: true);
      });
      widget.ctrl.showMessage('读取 NVKEY 0x${key.toRadixString(16).toUpperCase()} 成功 (${raw.length} 字节)');
    } catch (e) {
      widget.ctrl.showMessage('读取 NVKEY 失败: $e', error: true);
    }
  }

  Future<void> _writeCustomNvkey() async {
    final yfy = widget.ctrl.yfy;
    if (yfy == null || !widget.ctrl.isConnected) {
      widget.ctrl.showMessage('请先连接耳机后再写入 NVKEY', error: true);
      return;
    }
    final key = _parseNvkeyId();
    if (key == null || key < 0 || key > 0xFFFF) {
      widget.ctrl.showMessage('无效的 NVKEY 地址', error: true);
      return;
    }
    try {
      final bytes = fromHex(_nvHexValCtrl.text);
      if (bytes.isEmpty) {
        widget.ctrl.showMessage('写入的十六进制数据不能为空', error: true);
        return;
      }
      final res = await yfy.writeDualNvkeySafe(key, bytes, syncPartner: _syncPartnerNv);
      if (res.ok) {
        widget.ctrl.showMessage(
          '已写入 NVKEY 0x${key.toRadixString(16).toUpperCase()} (${bytes.length} B · ${res.partnerSynced ? "双耳已同步" : "主耳生效"})',
        );
      } else {
        widget.ctrl.showMessage('耳机拒绝写入 NVKEY 0x${key.toRadixString(16).toUpperCase()}', error: true);
      }
    } catch (e) {
      widget.ctrl.showMessage('$e', error: true);
    }
  }

  Future<void> _sendRawRaceFrame() async {
    final race = widget.ctrl.race;
    if (race == null || !widget.ctrl.isConnected) {
      widget.ctrl.showMessage('请先连接耳机后再发送原始 RACE 帧', error: true);
      return;
    }
    try {
      final bytes = fromHex(_rawRaceHexCtrl.text);
      await race.sendRaw(bytes);
      widget.ctrl.showMessage('已发送原始 RACE 帧 (${bytes.length} 字节)，请在下方抓包控制台查看响应');
    } catch (e) {
      widget.ctrl.showMessage('发送失败: $e', error: true);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _snMainCtrl.dispose();
    _snLeftCtrl.dispose();
    _snRightCtrl.dispose();
    _modelCtrl.dispose();
    _nvKeyIdCtrl.dispose();
    _nvHexValCtrl.dispose();
    _rawRaceHexCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final info = ctrl.deviceInfo;
    final s = ctrl.settings;
    _syncIdentityFieldsFromDevice();

    final displaySerial = _snMainCtrl.text.trim().isNotEmpty
        ? _snMainCtrl.text.trim().toUpperCase()
        : (info?.serialMain ?? '未设置');
    final displayModel = info?.modelDisplayName ??
        (_modelCtrl.text.trim().isNotEmpty ? _modelCtrl.text.trim().toUpperCase() : 'AirPods Pro 3');
    final expireText = '${_acExpireDate.year}年${_acExpireDate.month}月${_acExpireDate.day}日';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        // Card 1: iOS Popup Unlock, Chime Volume & Identity Editor
        _LabSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.phone_iphone_rounded, color: Color(0xFF22D3EE), size: 21),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'iOS 原生弹窗修复、提示音音量与三码序列号定制',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('iOS 开盖原生弹窗与设备信息模拟 (Setting 3 + 0xFB00)'),
                subtitle: Text(
                  info == null
                      ? '连接耳机后可一键解锁刷机后丢失的 iPhone 弹窗动画'
                      : '当前 Apple Mode (0xFB00): ${info.appleModeEnabled ? "已激活" : "未激活"}',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                ),
                value: s?.popupEnabled ?? true,
                onChanged: !ctrl.isConnected ? null : (v) => ctrl.setIosPopup(v),
              ),

              if (ctrl.chimeVolumeLevel != null) ...[
                const Divider(height: 18, color: Color(0xFF1E293B)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      '硬件提示音音量表 (NVKEY 0xE084 · 防炸耳调优)',
                      style: TextStyle(fontSize: 13, color: Color(0xFFE2E8F0)),
                    ),
                    Text(
                      '${(_chimeVolDraft ?? ctrl.chimeVolumeLevel!.toDouble()).round()} / 15',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF38BDF8)),
                    ),
                  ],
                ),
                Slider(
                  value: (_chimeVolDraft ?? ctrl.chimeVolumeLevel!.toDouble()).clamp(0, 15),
                  min: 0,
                  max: 15,
                  divisions: 15,
                  onChanged: (v) => setState(() => _chimeVolDraft = v),
                  onChangeEnd: (v) {
                    _chimeVolDraft = null;
                    ctrl.setChimeVolume(v.round());
                  },
                ),
              ],

              const Divider(height: 22, color: Color(0xFF1E293B)),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nameCtrl,
                      decoration: InputDecoration(
                        labelText: '蓝牙名称 (三层 NVKEY 同步改名)',
                        hintText: '如 AirPods Pro',
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF0B1120),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: !ctrl.isConnected
                        ? null
                        : () async {
                            try {
                              final res = await ctrl.yfy!.renameEarbuds(_nameCtrl.text);
                              await ctrl.refreshDeviceState();
                              ctrl.showMessage(
                                '已同步写入 0xF203/0xF202/0x3901 (${res.partnerSynced ? "双耳同步" : "主耳已写"})，重配对蓝牙即显示新名称',
                              );
                            } catch (e) {
                              ctrl.showMessage('$e', error: true);
                            }
                          },
                    child: const Text('同步改名'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _snMainCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: '主序列号 0xFB01 (10-12位)',
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF0B1120),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _modelCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: '型号 0xFB02',
                        hintText: 'A3059',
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
                  Expanded(
                    child: TextField(
                      controller: _snLeftCtrl,
                      decoration: InputDecoration(
                        labelText: '左耳序列号 0xFB17',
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
                      controller: _snRightCtrl,
                      decoration: InputDecoration(
                        labelText: '右耳序列号 0xFB18',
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
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: !ctrl.isConnected
                      ? null
                      : () async {
                          try {
                            final res = await ctrl.yfy!.updateIdentitySerials(
                              mainSerial: _snMainCtrl.text,
                              leftSerial: _snLeftCtrl.text,
                              rightSerial: _snRightCtrl.text,
                              modelNumber: _modelCtrl.text,
                            );
                            await ctrl.refreshDeviceState();
                            ctrl.showMessage(
                              '三码序列号与型号已写入双耳 NVKEY (${res.partnerSynced ? "左右双耳已同步" : "主耳已更新"})',
                            );
                          } catch (e) {
                            ctrl.showMessage('$e', error: true);
                          }
                        },
                  icon: const Icon(Icons.badge_rounded, size: 18),
                  label: const Text('写入三码序列号与型号并激活 Apple Mode'),
                ),
              ),

              const Divider(height: 24, color: Color(0xFF1E293B)),
              Row(
                children: [
                  const Icon(Icons.verified_user_rounded, color: Color(0xFFF43F5E), size: 19),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'AppleCare+ 服务计划样式（联动 0xFB01）',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                  Switch.adaptive(
                    value: _acEnabled,
                    onChanged: (v) => setState(() => _acEnabled = v),
                  ),
                ],
              ),
              if (_acEnabled) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.apple, color: Color(0xFFEF4444), size: 28),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'AppleCare+ 服务计划',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '到期日期：$expireText',
                                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(height: 0.8, color: const Color(0xFFE2E8F0)),
                      const SizedBox(height: 10),
                      Text(
                        displayModel,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '序列号：$displaySerial',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontFamily: 'monospace',
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        '你的设备享有以下保障：',
                        style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                      const SizedBox(height: 4),
                      const Text('✓ 意外损坏', style: TextStyle(fontSize: 12.5, color: Color(0xFF334155))),
                      const Text('✓ 快速更换', style: TextStyle(fontSize: 12.5, color: Color(0xFF334155))),
                      const Text('✓ 优先获取协助', style: TextStyle(fontSize: 12.5, color: Color(0xFF334155))),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text('调整预览到期日期：$expireText'),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _acExpireDate,
                        firstDate: DateTime.now(),
                        lastDate: DateTime(2035, 12, 31),
                      );
                      if (picked != null) {
                        setState(() => _acExpireDate = picked);
                        ctrl.showMessage('已更新本地 AppleCare+ 档案到期日为 ${_acExpireDate.year}-${_acExpireDate.month}-${_acExpireDate.day}');
                      }
                    },
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  '说明：iPhone 设置页中的 AppleCare+ 保修状态与到期日由苹果服务器根据主序列号 0xFB01 联网校验下发，耳机端无对应 NVKEY 日期字段。此处卡片用于本软件内预览与记录，如需 iPhone 端显示 AC+，需向 0xFB01 写入对应的有效序列号。',
                  style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Card 2: Arbitrary NVKEY Hex Inspector & Editor
        _LabSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.developer_board_rounded, color: Color(0xFFFBBF24), size: 21),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'NVKEY 底层寄存器十六进制直读 / 直改',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                '内置声学校准硬件防呆锁（自动拦截 0xE1E5 / 0xE1C0 麦克风校准区覆写），其余 1563E 参数均可双耳同步读写调试。',
                style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: quick1563ENvkeys.map((item) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        label: Text(item.label, style: const TextStyle(fontSize: 11.5)),
                        onPressed: () {
                          setState(() {
                            _nvKeyIdCtrl.text = '0x${item.key.toRadixString(16).toUpperCase().padLeft(4, "0")}';
                          });
                          if (ctrl.isConnected) {
                            _readCustomNvkey();
                          }
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _nvKeyIdCtrl,
                      decoration: InputDecoration(
                        labelText: 'NVKEY ID (Hex)',
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF0B1120),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _readCustomNvkey,
                    icon: const Icon(Icons.visibility_rounded, size: 17),
                    label: const Text('读取'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _writeCustomNvkey,
                    icon: const Icon(Icons.edit_note_rounded, size: 17),
                    label: const Text('写入'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nvHexValCtrl,
                maxLines: 3,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                decoration: InputDecoration(
                  labelText: 'Payload 十六进制字节 (空格分隔)',
                  hintText: '例如: 33 31 2E 36 2E 38 32 2E 31 32',
                  filled: true,
                  fillColor: const Color(0xFF0B1120),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              if (_nvAsciiPreview != null) ...[
                const SizedBox(height: 6),
                Text(
                  'ASCII 解码预览: $_nvAsciiPreview',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF34D399)),
                ),
              ],
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('通过 0x0D01 AWS 中继同时写入副耳', style: TextStyle(fontSize: 13)),
                value: _syncPartnerNv,
                onChanged: (v) => setState(() => _syncPartnerNv = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Card 3: Live RACE Packet Console & Raw Frame Sender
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
                  const Icon(Icons.terminal_rounded, color: Color(0xFF38BDF8), size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'RACE 协议实时抓包控制台 (${ctrl.packetLogs.length})',
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      ctrl.packetLogs.clear();
                      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                      ctrl.notifyListeners();
                    },
                    child: const Text('清空日志'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _rawRaceHexCtrl,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                      decoration: InputDecoration(
                        labelText: '发送原始 RACE 帧 (Hex)',
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF0B1120),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: _sendRawRaceFrame,
                    child: const Text('发送'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                height: 220,
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF070B14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF1E293B)),
                ),
                child: ctrl.packetLogs.isEmpty
                    ? const Center(
                        child: Text(
                          '暂无 RACE 收发报文',
                          style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
                        ),
                      )
                    : ListView.builder(
                        itemCount: ctrl.packetLogs.length,
                        itemBuilder: (context, idx) {
                          final log = ctrl.packetLogs[idx];
                          final isTx = log.dir == 'TX';
                          final timeStr =
                              '${log.timestamp.hour.toString().padLeft(2, "0")}:${log.timestamp.minute.toString().padLeft(2, "0")}:${log.timestamp.second.toString().padLeft(2, "0")}';
                          final cmdStr = '0x${log.cmd.toRadixString(16).toUpperCase().padLeft(4, "0")}';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '[$timeStr] ${log.dir} $cmdStr  ${log.hex}',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: isTx ? const Color(0xFF38BDF8) : const Color(0xFF34D399),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LabSectionCard extends StatelessWidget {
  final Widget child;
  const _LabSectionCard({required this.child});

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