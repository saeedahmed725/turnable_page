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

    // Slight warm-gray shading for the stacked block edge.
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

    // 1. Bottom page block (trapezoid tucked cleanly along the bottom edge).
    final Path bottomPath = Path();
    if (spineOnLeft) {
      bottomPath
        ..moveTo(0, size.height)
        ..lineTo(size.width, size.height)
        ..lineTo(size.width + sideThickness, size.height + bottomThickness)
        ..lineTo(bottomThickness * 0.25, size.height + bottomThickness)
        ..close();
    } else {
      bottomPath
        ..moveTo(0, size.height)
        ..lineTo(size.width, size.height)
        ..lineTo(
          size.width - bottomThickness * 0.25,
          size.height + bottomThickness,
        )
        ..lineTo(-sideThickness, size.height + bottomThickness)
        ..close();
    }

    final Paint bottomPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [pageColor, baseEdge, deepEdge],
        stops: const [0.0, 0.65, 1.0],
      ).createShader(
        Rect.fromLTWH(
          -sideThickness,
          size.height,
          size.width + sideThickness * 2,
          bottomThickness,
        ),
      );
    canvas.drawPath(bottomPath, bottomPaint);

    // 2. Outer vertical page block (right edge in LTR, left edge in RTL).
    final Path sidePath = Path();
    if (spineOnLeft) {
      sidePath
        ..moveTo(size.width, 0)
        ..lineTo(size.width + sideThickness, bottomThickness * 0.45)
        ..lineTo(size.width + sideThickness, size.height + bottomThickness)
        ..lineTo(size.width, size.height)
        ..close();
    } else {
      sidePath
        ..moveTo(0, 0)
        ..lineTo(-sideThickness, bottomThickness * 0.45)
        ..lineTo(-sideThickness, size.height + bottomThickness)
        ..lineTo(0, size.height)
        ..close();
    }

    final Paint sidePaint = Paint()
      ..shader = LinearGradient(
        begin: spineOnLeft ? Alignment.centerLeft : Alignment.centerRight,
        end: spineOnLeft ? Alignment.centerRight : Alignment.centerLeft,
        colors: [pageColor, baseEdge, deepEdge],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(
        Rect.fromLTWH(
          spineOnLeft ? size.width : -sideThickness,
          0,
          sideThickness,
          size.height + bottomThickness,
        ),
      );
    canvas.drawPath(sidePath, sidePaint);

    // 3. Individual crisp page-edge lines across bottom and side blocks.
    final int visibleLines = math.max(2, (depth * progress).round());
    final Paint linePaint = Paint()
      ..color = const Color(0x28000000)
      ..strokeWidth = 0.65
      ..style = PaintingStyle.stroke;

    for (int i = 1; i < visibleLines; i++) {
      final double f = i / visibleLines;
      final double y = size.height + bottomThickness * f;
      final double dx = sideThickness * f;
      if (spineOnLeft) {
        final double xStart = bottomThickness * 0.25 * f;
        final double xCorner = size.width + dx;
        canvas.drawLine(Offset(xStart, y), Offset(xCorner, y), linePaint);
        canvas.drawLine(
          Offset(xCorner, bottomThickness * 0.45 * f),
          Offset(xCorner, y),
          linePaint,
        );
      } else {
        final double xEnd = size.width - bottomThickness * 0.25 * f;
        final double xCorner = -dx;
        canvas.drawLine(Offset(xCorner, y), Offset(xEnd, y), linePaint);
        canvas.drawLine(
          Offset(xCorner, bottomThickness * 0.45 * f),
          Offset(xCorner, y),
          linePaint,
        );
      }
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
