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

/// iOS 26 / LSPosed 风格跨平台液态玻璃折射底栏（Android & iOS 均原生支持）
/// - 支持点击切换 & 横向拖动液态透镜滑块
/// - 切换/拖动时激活放大透镜、青紫白虹彩边缘色散折射与高光水波纹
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
      duration: const Duration(milliseconds: 340),
      value: widget.selectedIndex.toDouble(),
      upperBound: (widget.items.length - 1).toDouble().clamp(1.0, 10.0),
    );
    _lensCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      reverseDuration: const Duration(milliseconds: 280),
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
    _lensCtrl.forward(from: 0.0).then((_) {
      if (mounted && !_isDragging) {
        _lensCtrl.reverse();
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
            const barHeight = 64.0;
            const innerPad = 5.0;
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
                _lensCtrl.animateTo(1.0, curve: Curves.easeOut);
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
                  if (mounted && !_isDragging) _lensCtrl.reverse();
                });
              },
              onHorizontalDragCancel: () {
                setState(() => _isDragging = false);
                _lensCtrl.reverse();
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
                  // 放大折射透镜尺寸（静止时贴合胶囊，点击/拖动时显著鼓起）
                  final lensScaleX = 1.0 + lens * 0.16;
                  final lensScaleY = 1.0 + lens * 0.34;
                  final pillCenterX = innerPad + (pos + 0.5) * itemWidth;

                  return SizedBox(
                    height: barHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // 底层浮动毛玻璃胶囊 Dock
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(34),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.09),
                                  blurRadius: 26,
                                  offset: const Offset(0, 10),
                                ),
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(34),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.78),
                                    borderRadius: BorderRadius.circular(34),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.94),
                                      width: 1.1,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // 滑动液态玻璃透镜（带虹彩边缘色散折射，复刻图五 & 图八）
                        Positioned(
                          left: pillCenterX - (itemWidth * lensScaleX) / 2,
                          top: (barHeight - (barHeight - innerPad * 2) * lensScaleY) / 2,
                          width: itemWidth * lensScaleX,
                          height: (barHeight - innerPad * 2) * lensScaleY,
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _LiquidLensPainter(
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
                                  const Color(0xFF48484A),
                                  const Color(0xFF007AFF),
                                  proximity,
                                )!;
                                final scale = 1.0 + proximity * (0.06 + lens * 0.14);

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
                                                    ? FontWeight.w700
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

class _LiquidLensPainter extends CustomPainter {
  final double activeStrength;

  _LiquidLensPainter({required this.activeStrength});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );

    // 1. 柔和投影（让透镜浮在 Dock 表面）
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.08 + activeStrength * 0.10)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 + activeStrength * 8);
    canvas.drawRRect(rrect.shift(Offset(0, 2 + activeStrength * 2)), shadowPaint);

    // 2. 透镜本体渐变（静止淡蓝磨砂，拖动/切换时转为清透光学玻璃）
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.72 + activeStrength * 0.12),
          Color.lerp(
            const Color(0xFF007AFF).withValues(alpha: 0.13),
            Colors.white.withValues(alpha: 0.25),
            activeStrength,
          )!,
          Color.lerp(
            const Color(0xFF007AFF).withValues(alpha: 0.09),
            const Color(0xFFE0F2FE).withValues(alpha: 0.35),
            activeStrength,
          )!,
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, bodyPaint);

    // 3. 虹彩边缘色散折射光环（青 / 蓝 / 粉紫 / 珍珠白）
    if (activeStrength > 0.02) {
      canvas.save();
      canvas.clipRRect(rrect);

      // 左侧青蓝折射边
      final leftCaustic = Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            const Color(0xFF00E5FF).withValues(alpha: 0.52 * activeStrength),
            const Color(0xFF3B82F6).withValues(alpha: 0.35 * activeStrength),
            Colors.transparent,
          ],
          stops: const [0.0, 0.22, 0.55],
        ).createShader(rect);
      canvas.drawRRect(rrect, leftCaustic);

      // 右侧粉紫/冰蓝折射边
      final rightCaustic = Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
          colors: [
            const Color(0xFFD946EF).withValues(alpha: 0.38 * activeStrength),
            const Color(0xFF38BDF8).withValues(alpha: 0.32 * activeStrength),
            Colors.transparent,
          ],
          stops: const [0.0, 0.22, 0.55],
        ).createShader(rect);
      canvas.drawRRect(rrect, rightCaustic);

      // 顶部弧形镜面高光
      final topSpec = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.85 * activeStrength),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.36],
        ).createShader(rect);
      canvas.drawRRect(rrect, topSpec);

      canvas.restore();
    }

    // 4. 外缘虹彩高光描边
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 + activeStrength * 1.4
      ..shader = SweepGradient(
        colors: [
          Colors.white.withValues(alpha: 0.92),
          const Color(0xFF22D3EE).withValues(alpha: 0.25 + activeStrength * 0.55),
          const Color(0xFF60A5FA).withValues(alpha: 0.20 + activeStrength * 0.45),
          const Color(0xFFE879F9).withValues(alpha: 0.18 + activeStrength * 0.48),
          Colors.white.withValues(alpha: 0.92),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(0.6), rimPaint);
  }

  @override
  bool shouldRepaint(covariant _LiquidLensPainter oldDelegate) =>
      oldDelegate.activeStrength != activeStrength;
}