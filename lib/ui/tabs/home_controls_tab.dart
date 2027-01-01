import 'package:material_ui/material_ui.dart';

import '../../protocol/yfy_controller.dart';
import '../../state/studio_controller.dart';

class HomeControlsTab extends StatelessWidget {
  final StudioController ctrl;

  const HomeControlsTab({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    if (!ctrl.isConnected) {
      return _DisconnectedLanding(ctrl: ctrl);
    }

    final info = ctrl.deviceInfo!;
    final s = ctrl.settings!;
    final bat = info.battery;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        // Hero Earbud Identity & Battery Card
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0EA5E9), Color(0xFF6366F1)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.headphones_rounded, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                info.bluetoothName ?? info.modelDisplayName,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (info.is1563E)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF22D3EE).withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: const Color(0xFF22D3EE).withValues(alpha: 0.45),
                                  ),
                                ),
                                child: const Text(
                                  '1563E 专优适配',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF22D3EE),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${info.chipName}${info.projectCode != null ? " · 板型 ${info.projectCode}" : ""} · 固件 ${info.firmwareVersion ?? "未知"} · ${ctrl.race?.transport.kind.toUpperCase()}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '刷新状态',
                    onPressed: ctrl.refreshDeviceState,
                    icon: const Icon(Icons.refresh_rounded, color: Color(0xFF94A3B8)),
                  ),
                  IconButton(
                    tooltip: '断开连接',
                    onPressed: () => ctrl.disconnect(),
                    icon: const Icon(Icons.link_off_rounded, color: Color(0xFFF87171)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _BatteryTile(
                      label: '左耳 L${info.agentSide == "left" ? " · 主" : ""}',
                      percent: bat.left,
                      charging: bat.leftCharging,
                      icon: Icons.earbuds_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _BatteryTile(
                      label: '右耳 R${info.agentSide == "right" ? " · 主" : ""}',
                      percent: bat.right,
                      charging: bat.rightCharging,
                      icon: Icons.earbuds_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _BatteryTile(
                      label: '充电仓',
                      percent: bat.caseBox,
                      charging: bat.caseCharging,
                      icon: Icons.battery_charging_full_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Noise Control & FlyCC ANC Scenes
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionHeader(icon: Icons.noise_control_off_rounded, title: '噪声控制与降噪场景'),
              const SizedBox(height: 12),
              Row(
                children: [
                  _AncModeButton(
                    label: '降噪',
                    icon: Icons.hearing_disabled_rounded,
                    selected: s.ancMode == AncMode.anc,
                    onTap: () => ctrl.setAncMode(AncMode.anc),
                  ),
                  const SizedBox(width: 8),
                  _AncModeButton(
                    label: '自适应',
                    icon: Icons.auto_awesome_rounded,
                    selected: s.ancMode == AncMode.adaptive,
                    onTap: () => ctrl.setAncMode(AncMode.adaptive),
                  ),
                  const SizedBox(width: 8),
                  _AncModeButton(
                    label: '关闭',
                    icon: Icons.block_rounded,
                    selected: s.ancMode == AncMode.off,
                    onTap: () => ctrl.setAncMode(AncMode.off),
                  ),
                  const SizedBox(width: 8),
                  _AncModeButton(
                    label: '通透',
                    icon: Icons.record_voice_over_rounded,
                    selected: s.ancMode == AncMode.transparency,
                    onTap: () => ctrl.setAncMode(AncMode.transparency),
                  ),
                ],
              ),
              if (s.ancMode == AncMode.anc) ...[
                const SizedBox(height: 14),
                const Text(
                  'FlyCC 降噪深度场景 (Setting 8)',
                  style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ancSceneLabels.entries.map((e) {
                    final active = s.ancScene == e.key;
                    return ChoiceChip(
                      label: Text(e.value),
                      selected: active,
                      onSelected: (_) => ctrl.updateYfySetting(
                        YfySettingId.ancFilter,
                        e.key,
                        label: e.value,
                      ),
                    );
                  }).toList(),
                ),
              ],
              const Divider(height: 24, color: Color(0xFF1E293B)),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('对话感知 (说话自动调低媒体并通透)'),
                value: s.conversationAwareness,
                onChanged: (v) => ctrl.updateYfySetting(
                  YfySettingId.conversationAwareness,
                  v ? 1 : 2,
                  label: '对话感知 ${v ? "开启" : "关闭"}',
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('自适应动态环境降噪'),
                value: s.adaptiveAnc,
                onChanged: (v) => ctrl.updateYfySetting(
                  YfySettingId.adaptiveAnc,
                  v ? 1 : 0,
                  label: '自适应动态降噪',
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('人声通透增强 (Vivid Transparency)'),
                value: s.vividTransparency,
                onChanged: (v) => ctrl.updateYfySetting(
                  YfySettingId.vividTransparency,
                  v ? 1 : 0,
                  label: '通透增强',
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('抗风噪抑制 (户外骑行防风声)'),
                value: s.windNoiseReduction,
                onChanged: (v) => ctrl.updateYfySetting(
                  YfySettingId.windNoise,
                  v ? 1 : 0,
                  label: '抗风噪 ${v ? "开启" : "关闭"}',
                ),
              ),
              if (s.windNoiseReduction)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      const Text('风噪检测灵敏度：', style: TextStyle(fontSize: 13, color: Color(0xFFCBD5E1))),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SegmentedButton<int>(
                          segments: List.generate(
                            3,
                            (i) => ButtonSegment(value: i, label: Text(windSensitivityLabels[i])),
                          ),
                          selected: {s.windSensitivity},
                          onSelectionChanged: (set) => ctrl.updateYfySetting(
                            YfySettingId.windNoiseSensitivity,
                            set.first,
                            label: '风噪灵敏度: ${windSensitivityLabels[set.first]}',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Spatial Audio, Multipoint EMP & Game Mode / A2DP Latency
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionHeader(icon: Icons.surround_sound_rounded, title: '空间音频、一拖二与低延迟'),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('空间音频：', style: TextStyle(fontSize: 13, color: Color(0xFFCBD5E1))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SegmentedButton<HeadTrackingMode>(
                      segments: const [
                        ButtonSegment(value: HeadTrackingMode.off, label: Text('关闭')),
                        ButtonSegment(value: HeadTrackingMode.fixed, label: Text('固定')),
                        ButtonSegment(value: HeadTrackingMode.headTracked, label: Text('头部追踪')),
                      ],
                      selected: {s.headTracking},
                      onSelectionChanged: (set) => ctrl.yfy?.setSpatialMode(set.first).then((_) {
                        ctrl.refreshDeviceState();
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => ctrl.updateYfySetting(
                        YfySettingId.gyroCalibrate,
                        1,
                        label: '已触发六轴陀螺仪水平校准',
                      ),
                      icon: const Icon(Icons.compass_calibration_rounded, size: 17),
                      label: const Text('陀螺仪校准'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => ctrl.updateYfySetting(
                        YfySettingId.gyroSync,
                        1,
                        label: '已同步双耳头部追踪中心点',
                      ),
                      icon: const Icon(Icons.sync_rounded, size: 17),
                      label: const Text('双耳追踪居中同步'),
                    ),
                  ),
                ],
              ),
              const Divider(height: 22, color: Color(0xFF1E293B)),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('双设备一拖二无缝切换 (EMP Multipoint)'),
                subtitle: Text('切换策略: ${s.empMode == EmpSwitchMode.smart ? "智能音频优先" : "标准抢占"}'),
                value: s.empEnabled,
                onChanged: (v) => ctrl.updateYfySetting(
                  YfySettingId.empMultipoint,
                  v ? 1 : 2,
                  label: '一拖二双设备连接 ${v ? "开启" : "关闭"}',
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('游戏超低延迟模式 (Game Mode)'),
                subtitle: ctrl.a2dpGameMs != null
                    ? Text('当前硬件 A2DP 缓冲: 普通 ${ctrl.a2dpNormalMs}ms / 游戏 ${ctrl.a2dpGameMs}ms')
                    : const Text('缩短蓝牙音频缓冲延迟，音画同步'),
                value: s.gameMode,
                onChanged: (v) => ctrl.updateYfySetting(
                  YfySettingId.gameMode,
                  v ? 1 : 0,
                  label: '游戏低延迟模式 ${v ? "开启" : "关闭"}',
                ),
              ),
              if (ctrl.a2dpGameMs != null)
                _LatencyQuickTuner(ctrl: ctrl),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Stem Force / Tap Gestures & Sensitivity Calibration
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionHeader(icon: Icons.touch_app_rounded, title: '压感手势与入耳灵敏度校准'),
              const SizedBox(height: 8),
              _DropdownSettingRow(
                title: '左耳长按压感切换',
                value: s.pressL.clamp(0, pressSensorCycleLabels.length - 1),
                items: List.generate(
                  pressSensorCycleLabels.length,
                  (i) => DropdownMenuItem(value: i, child: Text(pressSensorCycleLabels[i])),
                ),
                onChanged: (v) => ctrl.updateYfySetting(YfySettingId.pressSensorL, v, label: '左耳长按功能'),
              ),
              _DropdownSettingRow(
                title: '右耳长按压感切换',
                value: s.pressR.clamp(0, pressSensorCycleLabels.length - 1),
                items: List.generate(
                  pressSensorCycleLabels.length,
                  (i) => DropdownMenuItem(value: i, child: Text(pressSensorCycleLabels[i])),
                ),
                onChanged: (v) => ctrl.updateYfySetting(YfySettingId.pressSensorR, v, label: '右耳长按功能'),
              ),
              _DropdownSettingRow(
                title: '左耳双击操作',
                value: tapActionLabels.containsKey(s.doubleTapL) ? s.doubleTapL : 1,
                items: tapActionLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => ctrl.updateYfySetting(YfySettingId.doubleTapL, v, label: '左耳双击操作'),
              ),
              _DropdownSettingRow(
                title: '右耳双击操作',
                value: tapActionLabels.containsKey(s.doubleTapR) ? s.doubleTapR : 1,
                items: tapActionLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => ctrl.updateYfySetting(YfySettingId.doubleTapR, v, label: '右耳双击操作'),
              ),
              _DropdownSettingRow(
                title: '左耳三击操作',
                value: tapActionLabels.containsKey(s.tripleTapL) ? s.tripleTapL : 2,
                items: tapActionLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => ctrl.updateYfySetting(YfySettingId.tripleTapL, v, label: '左耳三击操作'),
              ),
              _DropdownSettingRow(
                title: '右耳三击操作',
                value: tapActionLabels.containsKey(s.tripleTapR) ? s.tripleTapR : 3,
                items: tapActionLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => ctrl.updateYfySetting(YfySettingId.tripleTapR, v, label: '右耳三击操作'),
              ),
              const Divider(height: 22, color: Color(0xFF1E293B)),
              _CommitSliderRow(
                label: '左耳压感力度灵敏度',
                value: s.pressSensitivityL.toDouble(),
                unit: '%',
                onCommit: (v) => ctrl.updateYfySetting(
                  YfySettingId.pressSensitivityL,
                  v.round(),
                  label: '左耳压感灵敏度 ${v.round()}%',
                ),
              ),
              _CommitSliderRow(
                label: '右耳压感力度灵敏度',
                value: s.pressSensitivityR.toDouble(),
                unit: '%',
                onCommit: (v) => ctrl.updateYfySetting(
                  YfySettingId.pressSensitivityR,
                  v.round(),
                  label: '右耳压感灵敏度 ${v.round()}%',
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('光学 / 电容入耳检测 (取下暂停，戴上播放)'),
                value: s.inEarDetection,
                onChanged: (v) => ctrl.updateYfySetting(
                  YfySettingId.inEarDetection,
                  v ? 1 : 0,
                  label: '入耳检测 ${v ? "开启" : "关闭"}',
                ),
              ),
              if (s.inEarDetection) ...[
                _CommitSliderRow(
                  label: '左耳入耳感应阈值',
                  value: s.inEarSensitivityL.toDouble(),
                  unit: '%',
                  onCommit: (v) => ctrl.updateYfySetting(
                    YfySettingId.inEarSensitivityL,
                    v.round(),
                    label: '左耳入耳灵敏度 ${v.round()}%',
                  ),
                ),
                _CommitSliderRow(
                  label: '右耳入耳感应阈值',
                  value: s.inEarSensitivityR.toDouble(),
                  unit: '%',
                  onCommit: (v) => ctrl.updateYfySetting(
                    YfySettingId.inEarSensitivityR,
                    v.round(),
                    label: '右耳入耳灵敏度 ${v.round()}%',
                  ),
                ),
              ],
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('防误触：仅佩戴入耳时响应柄部按压'),
                value: s.touchWhileWorn,
                onChanged: (v) => ctrl.updateYfySetting(
                  YfySettingId.touchWhileWorn,
                  v ? 1 : 0,
                  label: '仅佩戴响应触控',
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('头部动作接听/拒接来电 (点头接听，摇头挂断)'),
                value: s.headGestures,
                onChanged: (v) => ctrl.updateYfySetting(
                  YfySettingId.headGestures,
                  v ? 0x10 : 0x00,
                  label: '头部动作控制',
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('充电仓开盖/充电提示音'),
                value: s.caseChime,
                onChanged: (v) => ctrl.updateYfySetting(
                  YfySettingId.caseChime,
                  v ? 1 : 0,
                  label: '充电仓提示音',
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('语音唤醒 ("嘿 Siri")'),
                value: s.heySiri,
                onChanged: (v) => ctrl.updateYfySetting(
                  YfySettingId.heySiri,
                  v ? 1 : 0,
                  label: '语音唤醒',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Find My Earbuds Chime
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionHeader(icon: Icons.travel_explore_rounded, title: '查找耳机鸣叫寻物 (RACE 0x2C01)'),
              const SizedBox(height: 6),
              const Text(
                '注意：请务必先将耳机从耳朵取下后再播放高频寻物蜂鸣音，保护听力。',
                style: TextStyle(fontSize: 12, color: Color(0xFFFBBF24)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => ctrl.yfy?.triggerFindMe(enable: true, target: FindMeTarget.left),
                      icon: const Icon(Icons.volume_up_rounded, size: 16),
                      label: const Text('左耳响铃'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => ctrl.yfy?.triggerFindMe(enable: true, target: FindMeTarget.right),
                      icon: const Icon(Icons.volume_up_rounded, size: 16),
                      label: const Text('右耳响铃'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => ctrl.yfy?.triggerFindMe(enable: false, target: FindMeTarget.both),
                      icon: const Icon(Icons.volume_off_rounded, size: 16),
                      label: const Text('停止'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DisconnectedLanding extends StatelessWidget {
  final StudioController ctrl;

  const _DisconnectedLanding({required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF06B6D4), Color(0xFF6366F1)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.bluetooth_audio_rounded, color: Colors.white, size: 28),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '连接华强北悦虎 1563E Pro3',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          '支持洛达 AB1563E (S82/S62)、1562AE、1571AM 等悦虎全系主板',
                          style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF1E293B)),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '连接前准备事项：',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF38BDF8)),
                    ),
                    SizedBox(height: 6),
                    Text(
                      '1. 先在手机系统蓝牙设置中配对并连接好耳机音频\n'
                      '2. 将左右两只耳机同时从充电仓取出\n'
                      '3. 彻底划掉后台正在运行的官方 FlyCC / CloudCC（避免独占 RACE 通道）',
                      style: TextStyle(fontSize: 12, height: 1.5, color: Color(0xFFCBD5E1)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (ctrl.supportsSpp && ctrl.supportsBle) ...[
                Row(
                  children: [
                    const Text('蓝牙协议栈：', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'auto', label: Text('智能双栈')),
                          ButtonSegment(value: 'spp', label: Text('RFCOMM 高速')),
                          ButtonSegment(value: 'ble', label: Text('BLE GATT')),
                        ],
                        selected: {ctrl.preferredTransport},
                        onSelectionChanged: (s) {
                          ctrl.preferredTransport = s.first;
                          // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                          ctrl.notifyListeners();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      onPressed: ctrl.isConnecting
                          ? null
                          : (ctrl.isScanning ? ctrl.stopScan : ctrl.refreshPairedAndScan),
                      icon: Icon(ctrl.isScanning ? Icons.stop_rounded : Icons.bluetooth_searching_rounded),
                      label: Text(ctrl.isScanning ? '停止扫描' : '扫描已配对与附近悦虎耳机'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      onPressed: ctrl.isConnecting ? null : ctrl.connectDemo1563EPro3,
                      icon: const Icon(Icons.memory_rounded, size: 18),
                      label: const Text('1563E 虚拟真机'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (ctrl.isConnecting)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (ctrl.discoveredDevices.isEmpty)
          _GlassCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: [
                  const Icon(Icons.headphones_battery_rounded, size: 42, color: Color(0xFF475569)),
                  const SizedBox(height: 10),
                  const Text(
                    '点击上方「扫描已配对与附近悦虎耳机」开始连接',
                    style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ctrl.platformName == 'ios'
                        ? 'iOS 端采用洛达 CoreBluetooth BLE GATT 免 MFi 直连协议'
                        : 'Android 端优先采用悦虎原厂 RFCOMM SPP 高速通道，自动回退 BLE GATT',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else
          _GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '发现设备 (${ctrl.discoveredDevices.length})',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
                ),
                const SizedBox(height: 8),
                ...ctrl.discoveredDevices.map(
                  (dev) => ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    leading: CircleAvatar(
                      backgroundColor: dev.hasAirohaUuid
                          ? const Color(0xFF0EA5E9).withValues(alpha: 0.2)
                          : const Color(0xFF1E293B),
                      child: Icon(
                        dev.transport == 'ble' ? Icons.bluetooth_rounded : Icons.headphones_rounded,
                        color: dev.hasAirohaUuid ? const Color(0xFF38BDF8) : const Color(0xFF94A3B8),
                      ),
                    ),
                    title: Text(
                      dev.name,
                      style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                    subtitle: Text(
                      '${dev.transport.toUpperCase()} · ${dev.bonded ? "系统已配对" : "附近广播"}${dev.hasAirohaUuid ? " · 已识别洛达 RACE 服务" : ""}',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: () => ctrl.connectRealDevice(dev),
                      child: const Text('连接'),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _LatencyQuickTuner extends StatefulWidget {
  final StudioController ctrl;
  const _LatencyQuickTuner({required this.ctrl});

  @override
  State<_LatencyQuickTuner> createState() => _LatencyQuickTunerState();
}

class _LatencyQuickTunerState extends State<_LatencyQuickTuner> {
  late double _gameMs;

  @override
  void initState() {
    super.initState();
    _gameMs = (widget.ctrl.a2dpGameMs ?? 85).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('游戏模式底层缓冲延迟 (0xE440)', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
            Text('${_gameMs.round()} ms', style: const TextStyle(fontSize: 12, color: Color(0xFF38BDF8))),
          ],
        ),
        Slider(
          value: _gameMs.clamp(60, 140),
          min: 60,
          max: 140,
          divisions: 16,
          onChanged: (v) => setState(() => _gameMs = v),
          onChangeEnd: (v) {
            final normal = widget.ctrl.a2dpNormalMs ?? 140;
            widget.ctrl.setA2dpLatency(normal, v.round());
          },
        ),
      ],
    );
  }
}

class _GlassCard extends StatelessWidget {
  final Widget child;

  const _GlassCard({required this.child});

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

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;

  const _SectionHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: const Color(0xFF38BDF8)),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
        ),
      ],
    );
  }
}

class _BatteryTile extends StatelessWidget {
  final String label;
  final int? percent;
  final bool charging;
  final IconData icon;

  const _BatteryTile({
    required this.label,
    required this.percent,
    required this.charging,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final pct = percent;
    final color = pct == null
        ? const Color(0xFF64748B)
        : pct <= 20
            ? const Color(0xFFF87171)
            : const Color(0xFF34D399);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: const Color(0xFF94A3B8)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (charging) const Icon(Icons.bolt_rounded, size: 15, color: Color(0xFFFBBF24)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            pct != null ? '$pct%' : '未在位',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: pct != null ? Colors.white : const Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct != null ? (pct / 100.0).clamp(0.0, 1.0) : 0.0,
              minHeight: 5,
              backgroundColor: const Color(0xFF1E293B),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ],
      ),
    );
  }
}

class _AncModeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _AncModeButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            gradient: selected
                ? const LinearGradient(colors: [Color(0xFF0284C7), Color(0xFF4F46E5)])
                : null,
            color: selected ? null : const Color(0xFF0B1120),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? const Color(0xFF38BDF8) : const Color(0xFF1E293B),
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 22, color: selected ? Colors.white : const Color(0xFF94A3B8)),
              const SizedBox(height: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : const Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DropdownSettingRow extends StatelessWidget {
  final String title;
  final int value;
  final List<DropdownMenuItem<int>> items;
  final ValueChanged<int> onChanged;

  const _DropdownSettingRow({
    required this.title,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(title, style: const TextStyle(fontSize: 13, color: Color(0xFFE2E8F0))),
          ),
          Expanded(
            flex: 5,
            child: DropdownButtonFormField<int>(
              initialValue: value,
              isExpanded: true,
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                filled: true,
                fillColor: const Color(0xFF0B1120),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFF1E293B)),
                ),
              ),
              items: items,
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CommitSliderRow extends StatefulWidget {
  final String label;
  final double value;
  final String unit;
  final ValueChanged<double> onCommit;

  const _CommitSliderRow({
    required this.label,
    required this.value,
    required this.unit,
    required this.onCommit,
  });

  @override
  State<_CommitSliderRow> createState() => _CommitSliderRowState();
}

class _CommitSliderRowState extends State<_CommitSliderRow> {
  late double _val;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _val = widget.value;
  }

  @override
  void didUpdateWidget(covariant _CommitSliderRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging) {
      _val = widget.value;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(widget.label, style: const TextStyle(fontSize: 13, color: Color(0xFFCBD5E1))),
            Text(
              '${_val.round()}${widget.unit}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF38BDF8)),
            ),
          ],
        ),
        Slider(
          value: _val.clamp(0, 100),
          min: 0,
          max: 100,
          onChangeStart: (_) => _dragging = true,
          onChanged: (v) => setState(() => _val = v),
          onChangeEnd: (v) {
            _dragging = false;
            widget.onCommit(v);
          },
        ),
      ],
    );
  }
}
