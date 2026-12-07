import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Draws stacked page edges along the outer and bottom edges of a book to give
/// it 3D paper thickness while closed and opening.
class DefaultPageStack extends StatelessWidget {
  /// Creates the default stacked-paper edge painter.
  const DefaultPageStack({
    super.key,
    required this.depth,
    required this.pageColor,
    required this.spineOnLeft,
    this.progress = 1.0,
    this.borderRadius = 4.0,
  });

  /// Number of stacked paper lines to draw.
  final int depth;

  /// Base paper color.
  final Color pageColor;

  /// Whether the book's spine is on the left (`true` in LTR, `false` in RTL).
  final bool spineOnLeft;

  /// Visibility / remaining thickness factor (`1.0` when closed, `0.0` when
  /// fully open / zoomed).
  final double progress;

  /// Corner radius matching the outer corners of the book.
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    if (depth <= 0 || progress <= 0.001) {
      return const SizedBox.shrink();
    }
    return CustomPaint(
      painter: _PageStackPainter(
        depth: depth,
        pageColor: pageColor,
        spineOnLeft: spineOnLeft,
        progress: progress.clamp(0.0, 1.0),
        borderRadius: borderRadius,
      ),
    );
  }
}

class _PageStackPainter extends CustomPainter {
  _PageStackPainter({
    required this.depth,
    required this.pageColor,
    required this.spineOnLeft,
    required this.progress,
    required this.borderRadius,
  });

  final int depth;
  final Color pageColor;
  final bool spineOnLeft;
  final double progress;
  final double borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || depth <= 0 || progress <= 0.001) return;

    // Total thickness scales gently with depth and shrinks smoothly as the
    // book opens & zooms in.
    final double maxThickness = math.min(depth * 1.35, 14.0) * progress;
    if (maxThickness < 0.4) return;

    final double sideThickness = maxThickness * 0.72;
    final double bottomThickness = maxThickness;
    final double direction = spineOnLeft ? 1.0 : -1.0;

    // Every page is the book's own rounded shape, shifted a little further
    // toward the fore-edge and bottom. The cover is painted on top, so only
    // the slivers sticking out show, and they follow the cover's corners
    // exactly instead of poking out as square wedges.
    final double radius = borderRadius.clamp(0.0, size.shortestSide / 2);
    final Rect bookRect = Offset.zero & size;

    final Color baseEdge = Color.lerp(
      pageColor,
      const Color(0xFF9E988E),
      0.22,
    )!;
    final Color deepEdge = Color.lerp(
      pageColor,
      const Color(0xFF5D574F),
      0.42,
    )!;

    final Paint linePaint = Paint()
      ..color = const Color(0x28000000)
      ..strokeWidth = 0.65
      ..style = PaintingStyle.stroke;

    final int layers = math.max(2, (depth * progress).round());
    // Deepest page first so nearer pages paint over it.
    for (int i = layers; i >= 1; i--) {
      final double f = i / layers;
      final RRect page = RRect.fromRectAndRadius(
        bookRect.shift(
          Offset(direction * sideThickness * f, bottomThickness * f),
        ),
        Radius.circular(radius),
      );
      final Color color = f > 0.5
          ? Color.lerp(baseEdge, deepEdge, (f - 0.5) * 2.0)!
          : Color.lerp(pageColor, baseEdge, f * 2.0)!;
      canvas.drawRRect(page, Paint()..color = color);
      canvas.drawRRect(page, linePaint);
    }
  }

  @override
  bool shouldRepaint(_PageStackPainter oldDelegate) =>
      oldDelegate.depth != depth ||
      oldDelegate.pageColor != pageColor ||
      oldDelegate.spineOnLeft != spineOnLeft ||
      oldDelegate.progress != progress ||
      oldDelegate.borderRadius != borderRadius;
}
