import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// 通用液态玻璃按压弹性缩放 + 柔光高光反馈组件（iOS / Android 双端 60/120fps 顺滑）
class LiquidPressEffect extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius borderRadius;
  final double pressedScale;

  const LiquidPressEffect({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.pressedScale = 0.96,
  });

  @override
  State<LiquidPressEffect> createState() => _LiquidPressEffectState();
}

class _LiquidPressEffectState extends State<LiquidPressEffect> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (widget.onTap == null) return;
    if (_pressed != v) {
      setState(() => _pressed = v);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOutBack,
        child: Stack(
          alignment: Alignment.center,
          children: [
            widget.child,
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _pressed ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 120),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: widget.borderRadius,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withValues(alpha: 0.32),
                          const Color(0xFF007AFF).withValues(alpha: 0.08),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// iOS 26 白色分组液态玻璃卡片（列表内使用高光渐变与柔和投影，避免中端安卓滚动掉帧）
class LiquidGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? tintColor;

  const LiquidGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 22,
    this.tintColor,
  });

  @override
  Widget build(BuildContext context) {
    final baseColor = tintColor ?? Colors.white;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            baseColor.withValues(alpha: 0.96),
            baseColor.withValues(alpha: 0.88),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.95),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.045),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: const Color(0xFF007AFF).withValues(alpha: 0.025),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: padding,
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
  }
}

/// 液态玻璃浮动毛玻璃弹窗容器（用于二级菜单、对话框）
Future<T?> showLiquidGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxWidth = 340,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭',
    barrierColor: Colors.black.withValues(alpha: 0.16),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogCtx, _, __) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.94),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.14),
                        blurRadius: 34,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: builder(dialogCtx),
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.9, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}


class LiquidDockItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const LiquidDockItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}

/// Apple iOS 26 液态玻璃折射底栏（Android & iOS 均原生支持）
/// - 静止态（图六）：极简白透外胶囊 + 浅灰珍珠 `#EBEBEF` 柔和选中椭圆胶囊
/// - 动态/拖动切换态（图五）：清透放大光学透镜 + 青/蓝/紫/暖黄虹彩边缘色散折射
class LiquidGlassDock extends StatefulWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<LiquidDockItem> items;

  const LiquidGlassDock({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  @override
  State<LiquidGlassDock> createState() => _LiquidGlassDockState();
}

class _LiquidGlassDockState extends State<LiquidGlassDock>
    with TickerProviderStateMixin {
  late final AnimationController _posCtrl;
  late final AnimationController _lensCtrl;
  bool _isDragging = false;
  double _dragPos = 0.0;

  @override
  void initState() {
    super.initState();
    _posCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      value: widget.selectedIndex.toDouble(),
      upperBound: (widget.items.length - 1).toDouble().clamp(1.0, 10.0),
    );
    _lensCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
      reverseDuration: const Duration(milliseconds: 320),
      value: 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant LiquidGlassDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && oldWidget.selectedIndex != widget.selectedIndex) {
      _animateTo(widget.selectedIndex);
    }
  }

  void _animateTo(int index) {
    _lensCtrl.animateTo(1.0, curve: Curves.easeOutCubic).then((_) {
      if (mounted && !_isDragging) {
        _lensCtrl.animateBack(0.0, curve: Curves.easeOutCubic);
      }
    });
    _posCtrl.animateTo(
      index.toDouble(),
      curve: Curves.easeOutBack,
      duration: const Duration(milliseconds: 380),
    );
  }

  @override
  void dispose() {
    _posCtrl.dispose();
    _lensCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.items.length;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final barWidth = constraints.maxWidth;
            const barHeight = 62.0;
            const innerPad = 4.0;
            final usableWidth = barWidth - innerPad * 2;
            final itemWidth = usableWidth / count;

            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (d) {
                setState(() {
                  _isDragging = true;
                  _dragPos = ((d.localPosition.dx - innerPad) / itemWidth - 0.5)
                      .clamp(0.0, (count - 1).toDouble());
                  _posCtrl.value = _dragPos;
                });
                _lensCtrl.animateTo(1.0, curve: Curves.easeOutCubic);
              },
              onHorizontalDragUpdate: (d) {
                setState(() {
                  _dragPos = ((d.localPosition.dx - innerPad) / itemWidth - 0.5)
                      .clamp(0.0, (count - 1).toDouble());
                  _posCtrl.value = _dragPos;
                });
              },
              onHorizontalDragEnd: (_) {
                final target = _dragPos.round().clamp(0, count - 1);
                setState(() => _isDragging = false);
                widget.onSelected(target);
                _posCtrl
                    .animateTo(
                      target.toDouble(),
                      curve: Curves.easeOutBack,
                      duration: const Duration(milliseconds: 360),
                    )
                    .then((_) {
                  if (mounted && !_isDragging) {
                    _lensCtrl.animateBack(0.0, curve: Curves.easeOutCubic);
                  }
                });
              },
              onHorizontalDragCancel: () {
                setState(() => _isDragging = false);
                _lensCtrl.animateBack(0.0, curve: Curves.easeOutCubic);
                _posCtrl.animateTo(
                  widget.selectedIndex.toDouble(),
                  curve: Curves.easeOutCubic,
                );
              },
              child: AnimatedBuilder(
                animation: Listenable.merge([_posCtrl, _lensCtrl]),
                builder: (context, _) {
                  final pos = _posCtrl.value.clamp(0.0, (count - 1).toDouble());
                  final lens = _lensCtrl.value;
                  // 动态/拖动时透镜放大鼓起，静止时贴合胶囊（图六）
                  final lensScaleX = 1.0 + lens * 0.18;
                  final lensScaleY = 1.0 + lens * 0.36;
                  final pillCenterX = innerPad + (pos + 0.5) * itemWidth;

                  return SizedBox(
                    height: barHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // 底层纯白半透毛玻璃外胶囊（图六）
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(32),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 22,
                                  offset: const Offset(0, 8),
                                ),
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.025),
                                  blurRadius: 5,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(32),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.88),
                                    borderRadius: BorderRadius.circular(32),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.96),
                                      width: 1.0,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // 选中态底胶囊：静止为图六浅灰 #EBEBEF，动态为图五清透虹彩液态透镜
                        Positioned(
                          left: pillCenterX - (itemWidth * lensScaleX) / 2,
                          top: (barHeight - (barHeight - innerPad * 2) * lensScaleY) / 2,
                          width: itemWidth * lensScaleX,
                          height: (barHeight - innerPad * 2) * lensScaleY,
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _AppleLiquidLensPainter(
                                activeStrength: lens,
                              ),
                            ),
                          ),
                        ),
                        // 图标与文字层
                        Positioned.fill(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: innerPad),
                            child: Row(
                              children: List.generate(count, (i) {
                                final item = widget.items[i];
                                final dist = (pos - i).abs().clamp(0.0, 1.0);
                                final proximity = 1.0 - dist;
                                final active = widget.selectedIndex == i && !_isDragging;
                                final iconColor = Color.lerp(
                                  const Color(0xFF1C1C1E),
                                  const Color(0xFF007AFF),
                                  proximity,
                                )!;
                                final scale = 1.0 + proximity * (0.04 + lens * 0.16);

                                return Expanded(
                                  child: Material(
                                    type: MaterialType.transparency,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(28),
                                      splashColor: Colors.transparent,
                                      highlightColor: Colors.transparent,
                                      onTap: () {
                                        if (widget.selectedIndex != i) {
                                          widget.onSelected(i);
                                        }
                                        _animateTo(i);
                                      },
                                      child: Transform.scale(
                                        scale: scale,
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              (active || proximity > 0.5)
                                                  ? item.selectedIcon
                                                  : item.icon,
                                              size: 22,
                                              color: iconColor,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              item.label,
                                              maxLines: 1,
                                              softWrap: false,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: proximity > 0.45
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                                color: iconColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AppleLiquidLensPainter extends CustomPainter {
  final double activeStrength;

  _AppleLiquidLensPainter({required this.activeStrength});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );

    // 1. 静止态（图六）：极简浅灰 #EBEBEF 平滑椭圆，无多余阴影或色边
    if (activeStrength < 0.01) {
      final idlePaint = Paint()..color = const Color(0xFFEBEBEF);
      canvas.drawRRect(rrect, idlePaint);
      return;
    }

    // 2. 动态态柔和外投影
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.14 * activeStrength)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 + activeStrength * 10);
    canvas.drawRRect(rrect.shift(Offset(0, 3 * activeStrength)), shadowPaint);

    // 3. 透镜本体：从 #EBEBEF 平滑过渡为高透光学白玻璃（图五）
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(
            const Color(0xFFEBEBEF),
            Colors.white.withValues(alpha: 0.86),
            activeStrength,
          )!,
          Color.lerp(
            const Color(0xFFEBEBEF),
            Colors.white.withValues(alpha: 0.24),
            activeStrength,
          )!,
          Color.lerp(
            const Color(0xFFEBEBEF),
            const Color(0xFFF0F9FF).withValues(alpha: 0.56),
            activeStrength,
          )!,
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, bodyPaint);

    // 4. 内部光学色散光晕（复刻图五：青 / 蓝 / 粉紫 / 顶部镜面高光）
    canvas.save();
    canvas.clipRRect(rrect);

    final leftDispersion = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          const Color(0xFF00E5FF).withValues(alpha: 0.62 * activeStrength),
          const Color(0xFF2563EB).withValues(alpha: 0.36 * activeStrength),
          Colors.transparent,
        ],
        stops: const [0.0, 0.18, 0.45],
      ).createShader(rect);
    canvas.drawRRect(rrect, leftDispersion);

    final rightDispersion = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerRight,
        end: Alignment.centerLeft,
        colors: [
          const Color(0xFFE879F9).withValues(alpha: 0.48 * activeStrength),
          const Color(0xFF38BDF8).withValues(alpha: 0.34 * activeStrength),
          Colors.transparent,
        ],
        stops: const [0.0, 0.18, 0.45],
      ).createShader(rect);
    canvas.drawRRect(rrect, rightDispersion);

    // 底部轻微暖黄/青绿折射反光
    final bottomCaustic = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          const Color(0xFF93C5FD).withValues(alpha: 0.38 * activeStrength),
          Colors.transparent,
        ],
        stops: const [0.0, 0.28],
      ).createShader(rect);
    canvas.drawRRect(rrect, bottomCaustic);

    // 顶部锐利镜面弧光
    final topSpec = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.94 * activeStrength),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.32],
      ).createShader(rect);
    canvas.drawRRect(rrect, topSpec);

    canvas.restore();

    // 5. 高反差外缘虹彩折射描边（图五核心特征）
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 + activeStrength * 1.8
      ..shader = SweepGradient(
        colors: [
          Colors.white.withValues(alpha: 0.95),
          const Color(0xFF22D3EE).withValues(alpha: 0.85 * activeStrength),
          const Color(0xFF3B82F6).withValues(alpha: 0.72 * activeStrength),
          const Color(0xFFD946EF).withValues(alpha: 0.70 * activeStrength),
          const Color(0xFFFDE047).withValues(alpha: 0.45 * activeStrength),
          Colors.white.withValues(alpha: 0.95),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(0.8), rimPaint);
  }

  @override
  bool shouldRepaint(covariant _AppleLiquidLensPainter oldDelegate) =>
      oldDelegate.activeStrength != activeStrength;
}

/// Apple iOS 26 液态玻璃绿色开关（图七）
/// - 开启底色为标准 Apple 绿 `#34C759`
/// - 按下/切换瞬间白色圆滑块放大成清透光学玻璃胶囊，带青/绿/暖黄折射边
class LiquidGlassSwitch extends StatefulWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const LiquidGlassSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  State<LiquidGlassSwitch> createState() => _LiquidGlassSwitchState();
}

class _LiquidGlassSwitchState extends State<LiquidGlassSwitch>
    with TickerProviderStateMixin {
  late final AnimationController _posCtrl;
  late final AnimationController _glassCtrl;

  @override
  void initState() {
    super.initState();
    _posCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: widget.value ? 1.0 : 0.0,
    );
    _glassCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      reverseDuration: const Duration(milliseconds: 260),
      value: 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant LiquidGlassSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _posCtrl.animateTo(
        widget.value ? 1.0 : 0.0,
        curve: Curves.easeOutCubic,
      );
      _glassCtrl.animateTo(1.0, curve: Curves.easeOut).then((_) {
        if (mounted) _glassCtrl.animateBack(0.0, curve: Curves.easeOutCubic);
      });
    }
  }

  @override
  void dispose() {
    _posCtrl.dispose();
    _glassCtrl.dispose();
    super.dispose();
  }

  void _triggerToggle() {
    if (widget.onChanged == null) return;
    _glassCtrl.animateTo(1.0, curve: Curves.easeOut);
    widget.onChanged!(!widget.value);
  }

  @override
  Widget build(BuildContext context) {
    const trackW = 54.0;
    const trackH = 31.0;
    const pad = 2.5;
    final enabled = widget.onChanged != null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _glassCtrl.animateTo(1.0, curve: Curves.easeOut) : null,
      onTapCancel: enabled ? () => _glassCtrl.animateBack(0.0, curve: Curves.easeOutCubic) : null,
      onTap: enabled ? _triggerToggle : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.45,
        child: AnimatedBuilder(
          animation: Listenable.merge([_posCtrl, _glassCtrl]),
          builder: (context, _) {
            final t = _posCtrl.value;
            final g = _glassCtrl.value;
            final trackColor = Color.lerp(
              const Color(0xFFE5E5EA),
              const Color(0xFF34C759),
              t,
            )!;
            // 滑块：静止为长椭圆白胶囊，按下/切换时放大成图七折射玻璃胶囊
            final thumbW = 30.0 + g * 10.0;
            final thumbH = (trackH - pad * 2) + g * 8.0;
            final maxLeft = trackW - pad - (30.0);
            final thumbLeft = pad + (maxLeft - pad) * t - (thumbW - 30.0) / 2;
            final thumbTop = (trackH - thumbH) / 2;

            return SizedBox(
              width: trackW,
              height: trackH,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: trackColor,
                        borderRadius: BorderRadius.circular(trackH / 2),
                      ),
                    ),
                  ),
                  Positioned(
                    left: thumbLeft,
                    top: thumbTop,
                    width: thumbW,
                    height: thumbH,
                    child: CustomPaint(
                      painter: _SwitchGlassThumbPainter(
                        glassStrength: g,
                        onProgress: t,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SwitchGlassThumbPainter extends CustomPainter {
  final double glassStrength;
  final double onProgress;

  _SwitchGlassThumbPainter({
    required this.glassStrength,
    required this.onProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2));

    // 柔和阴影
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.12 + glassStrength * 0.08)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 + glassStrength * 4);
    canvas.drawRRect(rrect.shift(Offset(0, 1.5 + glassStrength)), shadowPaint);

    // 本体：静止纯白胶囊，动态清透光学玻璃（透出下方绿色轨道）
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 1.0 - glassStrength * 0.45),
          Colors.white.withValues(alpha: 1.0 - glassStrength * 0.72),
          Color.lerp(
            Colors.white,
            const Color(0xFFCCFBF1).withValues(alpha: 0.55),
            glassStrength,
          )!,
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, bodyPaint);

    if (glassStrength > 0.02) {
      final rimPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 + glassStrength * 1.1
        ..shader = SweepGradient(
          colors: [
            Colors.white.withValues(alpha: 0.92),
            const Color(0xFF22D3EE).withValues(alpha: 0.85 * glassStrength),
            const Color(0xFF34C759).withValues(alpha: 0.75 * glassStrength),
            const Color(0xFFFDE047).withValues(alpha: 0.55 * glassStrength),
            Colors.white.withValues(alpha: 0.92),
          ],
        ).createShader(rect);
      canvas.drawRRect(rrect.deflate(0.7), rimPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SwitchGlassThumbPainter oldDelegate) =>
      oldDelegate.glassStrength != glassStrength ||
      oldDelegate.onProgress != onProgress;
}

/// 统一的液态玻璃开关列表行（替换原本 SwitchListTile.adaptive）
class LiquidGlassSwitchRow extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const LiquidGlassSwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      splashColor: Colors.transparent,
      highlightColor: Colors.black.withValues(alpha: 0.03),
      onTap: onChanged != null ? () => onChanged!(!value) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DefaultTextStyle.merge(
                    style: const TextStyle(color: Color(0xFF1C1C1E), fontSize: 14.5),
                    child: title,
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    DefaultTextStyle.merge(
                      style: const TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
                      child: subtitle!,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            LiquidGlassSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// 统一的液态玻璃二级弹出菜单项（与蓝牙协议栈弹出风格一致）
class LiquidMenuOption<T> {
  final T value;
  final String label;
  final String? subtitle;
  final IconData icon;

  const LiquidMenuOption({
    required this.value,
    required this.label,
    this.subtitle,
    required this.icon,
  });
}

/// 统一的液态玻璃二级弹出菜单按钮（用于所有需要二级展开的选择器）
class LiquidGlassMenuButton<T> extends StatelessWidget {
  final String currentLabel;
  final List<LiquidMenuOption<T>> options;
  final T selectedValue;
  final ValueChanged<T> onSelected;
  final Color? tintColor;
  final bool expand;

  const LiquidGlassMenuButton({
    super.key,
    required this.currentLabel,
    required this.options,
    required this.selectedValue,
    required this.onSelected,
    this.tintColor,
    this.expand = false,
  });

  Future<void> _showLiquidMenu(BuildContext context) async {
    final RenderBox? button = context.findRenderObject() as RenderBox?;
    final RenderBox? overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (button == null || overlay == null) return;

    final offset = button.localToGlobal(Offset.zero, ancestor: overlay);
    final size = button.size;
    final menuWidth = expand ? size.width.clamp(190.0, 290.0) : 210.0;
    final maxLeft = (overlay.size.width - menuWidth - 16).clamp(16.0, overlay.size.width);
    final left = (offset.dx + size.width - menuWidth).clamp(16.0, maxLeft);
    final top = (offset.dy + size.height + 6).clamp(60.0, overlay.size.height - 260);

    final selected = await showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.08),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, __) {
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              child: Material(
                type: MaterialType.transparency,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.96),
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 28,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(options.length, (i) {
                          final opt = options[i];
                          final active = opt.value == selectedValue;
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (i > 0)
                                const Divider(
                                  height: 1,
                                  indent: 14,
                                  endIndent: 14,
                                  color: Color(0xFFE5E5EA),
                                ),
                              InkWell(
                                borderRadius: BorderRadius.vertical(
                                  top: i == 0 ? const Radius.circular(18) : Radius.zero,
                                  bottom: i == options.length - 1 ? const Radius.circular(18) : Radius.zero,
                                ),
                                onTap: () => Navigator.of(ctx).pop(opt.value),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                  child: Row(
                                    children: [
                                      Icon(
                                        opt.icon,
                                        size: 18,
                                        color: active
                                            ? const Color(0xFF007AFF)
                                            : const Color(0xFF6C6C70),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              opt.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                                color: active
                                                    ? const Color(0xFF007AFF)
                                                    : const Color(0xFF1C1C1E),
                                              ),
                                            ),
                                            if (opt.subtitle != null)
                                              Text(
                                                opt.subtitle!,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: Color(0xFF8E8E93),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (active)
                                        const Icon(
                                          Icons.check_rounded,
                                          size: 18,
                                          color: Color(0xFF007AFF),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
            alignment: Alignment.topRight,
            child: child,
          ),
        );
      },
    );

    if (selected != null) {
      onSelected(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = tintColor ?? const Color(0xFF007AFF);
    return LiquidPressEffect(
      borderRadius: BorderRadius.circular(999),
      onTap: () => _showLiquidMenu(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: accent.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: expand ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                currentLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.unfold_more_rounded, size: 15, color: accent),
          ],
        ),
      ),
    );
  }
}