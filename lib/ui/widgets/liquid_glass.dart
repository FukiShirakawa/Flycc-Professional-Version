import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:flutter/rendering.dart';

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
  final GlobalKey _blueRowKey = GlobalKey();
  ui.Image? _blueRowImage;
  double _lastCaptureWidth = 0;
  double _lastPixelRatio = 2.0;
  bool _capturing = false;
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
      duration: const Duration(milliseconds: 140),
      reverseDuration: const Duration(milliseconds: 280),
      value: 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant LiquidGlassDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _blueRowImage?.dispose();
      _blueRowImage = null;
    }
    if (!_isDragging && oldWidget.selectedIndex != widget.selectedIndex) {
      _animateTo(widget.selectedIndex);
    }
  }

  void _scheduleBlueRowCapture(double barWidth, double dpr) {
    if (_capturing) return;
    if (_blueRowImage != null &&
        (_lastCaptureWidth - barWidth).abs() < 0.5 &&
        (_lastPixelRatio - dpr).abs() < 0.05) {
      return;
    }
    _lastCaptureWidth = barWidth;
    _lastPixelRatio = dpr;
    _capturing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final ctx = _blueRowKey.currentContext;
        if (ctx == null) return;
        final ro = ctx.findRenderObject();
        if (ro is! RenderRepaintBoundary || !ro.hasSize) return;
        final ratio = dpr.clamp(1.5, 3.0);
        final img = await ro.toImage(pixelRatio: ratio);
        if (!mounted) {
          img.dispose();
          return;
        }
        final old = _blueRowImage;
        setState(() {
          _blueRowImage = img;
        });
        old?.dispose();
      } catch (_) {
        // Fallback smoothly to non-mesh magnified layer if snapshot fails
      } finally {
        _capturing = false;
      }
    });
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
      duration: const Duration(milliseconds: 360),
    );
  }

  @override
  void dispose() {
    _blueRowImage?.dispose();
    _posCtrl.dispose();
    _lensCtrl.dispose();
    super.dispose();
  }

  Widget _buildTabRow({
    required double innerPad,
    required bool forceBlue,
    required double pos,
    required double lens,
    required bool interactive,
  }) {
    final count = widget.items.length;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: innerPad),
      child: Row(
        children: List.generate(count, (i) {
          final item = widget.items[i];
          final dist = (pos - i).abs().clamp(0.0, 1.0);
          final proximity = 1.0 - dist;
          final isSelected = widget.selectedIndex == i && !_isDragging;
          final useBlue = forceBlue || (!isSelected && false);
          final iconColor = useBlue
              ? const Color(0xFF007AFF)
              : Color.lerp(
                  const Color(0xFF1C1C1E),
                  const Color(0xFF007AFF),
                  (isSelected && lens < 0.05) ? 1.0 : 0.0,
                )!;
          // 拖动透镜经过时隐藏底层黑字，避免与折射蓝字重影
          final baseOpacity = forceBlue
              ? 1.0
              : (lens > 0.02 ? (1.0 - (proximity * lens * 1.15).clamp(0.0, 0.92)) : 1.0);

          final content = Opacity(
            opacity: baseOpacity,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  (forceBlue || isSelected || proximity > 0.5)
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
                    fontWeight: (forceBlue || isSelected || proximity > 0.45)
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: iconColor,
                  ),
                ),
              ],
            ),
          );

          return Expanded(
            child: interactive
                ? Material(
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
                      child: content,
                    ),
                  )
                : content,
          );
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.items.length;
    final dpr = MediaQuery.devicePixelRatioOf(context);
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

            _scheduleBlueRowCapture(barWidth, dpr);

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
                      duration: const Duration(milliseconds: 340),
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
                  // 复刻 LSPosed 透镜：静止时贴合胶囊（图六），拖动时向外鼓起并超出底栏上下边（图五）
                  final lensW = itemWidth * (1.0 + lens * 0.22);
                  final lensH = (barHeight - innerPad * 2) * (1.0 + lens * 0.42);
                  final pillCenterX = innerPad + (pos + 0.5) * itemWidth;
                  final lensLeft = pillCenterX - lensW / 2;
                  final lensTop = (barHeight - lensH) / 2;

                  return SizedBox(
                    height: barHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // 0. 用 Canvas/TextPainter 绘制高亮蓝色图标层（避免生成重复 Text Widget 触发测试断言）
                        Positioned.fill(
                          child: IgnorePointer(
                            child: RepaintBoundary(
                              key: _blueRowKey,
                              child: CustomPaint(
                                size: Size(barWidth, barHeight),
                                painter: _BlueTabRowPainter(
                                  items: widget.items,
                                  innerPad: innerPad,
                                ),
                              ),
                            ),
                          ),
                        ),
                        // 1. 底层纯白半透毛玻璃外胶囊（图六）
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(32),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.065),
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
                                    color: Colors.white.withValues(alpha: 0.90),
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
                        // 2. 静止态浅灰 #EBEBEF 胶囊（图六）
                        if (lens < 0.98)
                          Positioned(
                            left: pillCenterX - itemWidth / 2,
                            top: innerPad,
                            width: itemWidth,
                            height: barHeight - innerPad * 2,
                            child: IgnorePointer(
                              child: Opacity(
                                opacity: (1.0 - lens).clamp(0.0, 1.0),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEBEBEF),
                                    borderRadius: BorderRadius.circular(28),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        // 3. 底层图标与文字层（被透镜经过的部分会淡出避免重影）
                        Positioned.fill(
                          child: _buildTabRow(
                            innerPad: innerPad,
                            forceBlue: false,
                            pos: pos,
                            lens: lens,
                            interactive: true,
                          ),
                        ),
                        // 4. 动态真实折射光学透镜层（复刻图五 LSPosed 凸透镜边缘弯曲效果）
                        if (lens > 0.01)
                          Positioned(
                            left: lensLeft,
                            top: lensTop,
                            width: lensW,
                            height: lensH,
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _RefractiveLiquidLensPainter(
                                  sourceImage: _blueRowImage,
                                  barSize: Size(barWidth, barHeight),
                                  lensRect: Rect.fromLTWH(lensLeft, lensTop, lensW, lensH),
                                  activeStrength: lens,
                                ),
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


/// 使用 TextPainter 直接将高亮蓝色图标与文字绘制到 RepaintBoundary，
/// 供真实凸透镜网格折射采样，且不在 Widget 树中产生重复 Text 节点。
class _BlueTabRowPainter extends CustomPainter {
  final List<LiquidDockItem> items;
  final double innerPad;

  _BlueTabRowPainter({
    required this.items,
    required this.innerPad,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final count = items.length;
    if (count == 0) return;
    final usableW = size.width - innerPad * 2;
    final itemW = usableW / count;
    const blue = Color(0xFF007AFF);

    for (int i = 0; i < count; i++) {
      final item = items[i];
      final centerX = innerPad + (i + 0.5) * itemW;

      final iconPainter = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(item.selectedIcon.codePoint),
          style: TextStyle(
            fontSize: 22,
            fontFamily: item.selectedIcon.fontFamily,
            package: item.selectedIcon.fontPackage,
            color: blue,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final labelPainter = TextPainter(
        text: TextSpan(
          text: item.label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: blue,
          ),
        ),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout();

      final totalH = iconPainter.height + 2.0 + labelPainter.height;
      final topY = (size.height - totalH) / 2;

      iconPainter.paint(
        canvas,
        Offset(centerX - iconPainter.width / 2, topY),
      );
      labelPainter.paint(
        canvas,
        Offset(centerX - labelPainter.width / 2, topY + iconPainter.height + 2.0),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BlueTabRowPainter oldDelegate) =>
      oldDelegate.items != items || oldDelegate.innerPad != innerPad;
}

/// 真实球面/液滴凸透镜网格折射绘制器（Android Impeller/Skia & iOS 原生支持）
class _RefractiveLiquidLensPainter extends CustomPainter {
  final ui.Image? sourceImage;
  final Size barSize;
  final Rect lensRect;
  final double activeStrength;

  _RefractiveLiquidLensPainter({
    required this.sourceImage,
    required this.barSize,
    required this.lensRect,
    required this.activeStrength,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );

    // 1. 柔和悬浮外投影（凸显透镜抬起于底栏之上）
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.14 * activeStrength)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 + activeStrength * 10);
    canvas.drawRRect(rrect.shift(Offset(0, 3 * activeStrength)), shadowPaint);

    // 2. 清透玻璃底衬
    final glassBasePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.78 * activeStrength),
          Colors.white.withValues(alpha: 0.42 * activeStrength),
          const Color(0xFFF3F4F6).withValues(alpha: 0.68 * activeStrength),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, glassBasePaint);

    // 3. 真实凸透镜像素网格折射（复刻 LSPosed 边缘文字鱼眼弯折）
    final img = sourceImage;
    canvas.save();
    canvas.clipRRect(rrect);

    if (img != null) {
      final scaleX = img.width / barSize.width;
      final scaleY = img.height / barSize.height;
      const cols = 24;
      const rows = 12;

      final positions = <Offset>[];
      final texCoords = <Offset>[];
      final indices = <int>[];

      final cx = lensRect.center.dx;
      final cy = lensRect.center.dy;
      final halfW = size.width / 2;
      final halfH = size.height / 2;

      // 中心微放大 + 边缘径向折射畸变（越靠近弧边弯折越明显）
      final zoom = 1.0 + 0.14 * activeStrength;

      for (int row = 0; row <= rows; row++) {
        final v = row / rows;
        final ny = v * 2.0 - 1.0; // -1..1
        for (int col = 0; col <= cols; col++) {
          final u = col / cols;
          final nx = u * 2.0 - 1.0; // -1..1

          final lx = u * size.width;
          final ly = v * size.height;
          positions.add(Offset(lx, ly));

          // 胶囊归一化距离（让左右圆弧与上下边界自然产生液滴弯曲）
          final r2 = (nx * nx * 0.72) + (ny * ny);
          final r = math.sqrt(r2).clamp(0.0, 1.4);

          // 球面透镜折射公式：中心轻微放大，边缘向内压缩采样（视觉呈现文字向外膨出弯曲）
          final edgeWarp = 1.0 - math.pow(r.clamp(0.0, 1.05), 2.3).toDouble() * 0.34 * activeStrength;
          final sxLogical = cx + (nx * halfW / zoom) * edgeWarp;
          final syLogical = cy + (ny * halfH / zoom) * edgeWarp;

          final tx = (sxLogical * scaleX).clamp(0.0, (img.width - 1).toDouble());
          final ty = (syLogical * scaleY).clamp(0.0, (img.height - 1).toDouble());
          texCoords.add(Offset(tx, ty));
        }
      }

      for (int row = 0; row < rows; row++) {
        for (int col = 0; col < cols; col++) {
          final a = row * (cols + 1) + col;
          final b = a + 1;
          final c = a + (cols + 1);
          final d = c + 1;
          indices.addAll([a, b, c, b, d, c]);
        }
      }

      final vertices = ui.Vertices(
        ui.VertexMode.triangles,
        positions,
        textureCoordinates: texCoords,
        indices: indices,
      );

      final imgPaint = Paint()
        ..filterQuality = FilterQuality.high
        ..shader = ui.ImageShader(
          img,
          TileMode.clamp,
          TileMode.clamp,
          Matrix4.identity().storage,
        );

      canvas.drawVertices(vertices, BlendMode.srcOver, imgPaint);
    }

    // 4. 极克制的真实光学高光（顶部弧形白光 + 底部微弱反光 + 极浅边缘折射色）
    final topSpecular = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.72 * activeStrength),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.34],
      ).createShader(rect);
    canvas.drawRRect(rrect, topSpecular);

    final bottomEdgeShade = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          Colors.black.withValues(alpha: 0.055 * activeStrength),
          Colors.transparent,
        ],
        stops: const [0.0, 0.22],
      ).createShader(rect);
    canvas.drawRRect(rrect, bottomEdgeShade);

    // 仅在极窄边缘做微弱青蓝玻璃折射，杜绝夸张彩虹边
    final subtleDispersion = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.92 * activeStrength),
          const Color(0xFFBAE6FD).withValues(alpha: 0.45 * activeStrength),
          Colors.white.withValues(alpha: 0.85 * activeStrength),
          const Color(0xFFE0E7FF).withValues(alpha: 0.40 * activeStrength),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(0.8), subtleDispersion);

    canvas.restore();

    // 5. 外缘 0.75px 锐利玻璃倒角描边
    final outerBevel = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.black.withValues(alpha: 0.09 * activeStrength);
    canvas.drawRRect(rrect.deflate(0.4), outerBevel);
  }

  @override
  bool shouldRepaint(covariant _RefractiveLiquidLensPainter oldDelegate) =>
      oldDelegate.sourceImage != sourceImage ||
      oldDelegate.lensRect != lensRect ||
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