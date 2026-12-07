import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Computes the eased local turn progress (`0.0` → `1.0`) for sheet [index]
/// out of [totalSheets] across the overall [openProgress] (`0.0` → `1.0`).
///
/// Sheets overlap in a smooth staggered fan so several pages are visible
/// turning together (cover first, then pages 1, 2, ...).
double computeSheetTurnProgress({
  required int index,
  required int totalSheets,
  required double openProgress,
}) {
  final double t = openProgress.clamp(0.0, 1.0);
  if (totalSheets <= 1) {
    return Curves.easeInOutCubic.transform(t);
  }
  // Each sheet spans ~2.6× the stagger step so 2–3 sheets fan simultaneously.
  const double overlap = 2.6;
  final double sheetDuration = 1.0 / (1.0 + (totalSheets - 1) / overlap);
  final double step = (1.0 - sheetDuration) / (totalSheets - 1);
  final double start = index * step;
  final double local = ((t - start) / sheetDuration).clamp(0.0, 1.0);
  // Cover has a slightly firmer swing; paper pages have a fluid ease-in-out.
  return index == 0
      ? Curves.easeInOutCubic.transform(local)
      : Curves.easeInOutSine.transform(local);
}

/// Renders one 3D turning sheet (either the front cover or a riffling paper
/// page) hinged around the book's spine, with perspective, cylindrical paper
/// lighting, spine shadow, and proper back-face mirroring.
class BookOpenSheet extends StatelessWidget {
  /// Creates a turning sheet.
  const BookOpenSheet({
    super.key,
    required this.angleDegrees,
    required this.spineOnLeft,
    required this.perspective,
    required this.isCover,
    required this.front,
    required this.back,
    this.opacity = 1.0,
    this.cornerRadius = 0.0,
  });

  /// Current rotation angle from closed (`0°`) to open (`180°`).
  final double angleDegrees;

  /// Whether the spine hinge is on the left (`true` in LTR, `false` in RTL).
  final bool spineOnLeft;

  /// Perspective entry (`Matrix4.setEntry(3, 2, perspective)`).
  final double perspective;

  /// Hardcover sheets stay rigid; paper pages get a subtle organic turn tilt
  /// and curved cylindrical paper shading.
  final bool isCover;

  /// Widget painted while `angleDegrees <= 90`.
  final Widget front;

  /// Widget painted while `angleDegrees > 90`. Automatically un-mirrored so
  /// text and imagery read naturally after flipping past 90°.
  final Widget back;

  /// Opacity multiplier (used to gently tuck away finished sheets at handoff).
  final double opacity;

  /// Corner radius the face and its lighting are clipped to, so shading never
  /// paints square corners outside a rounded cover or page.
  final double cornerRadius;

  @override
  Widget build(BuildContext context) {
    if (opacity <= 0.001) return const SizedBox.shrink();

    final double clampedDeg = angleDegrees.clamp(0.0, 180.0);
    final double rad = clampedDeg * math.pi / 180.0;
    final bool showingBack = clampedDeg > 90.0;

    // In Flutter's screen coordinates (+X right, +Y down, +Z into screen),
    // with setEntry(3, 2, +perspective):
    // - LTR (spine at left, x > 0): positive rotateY swings the right edge
    //   TOWARD the camera (z < 0, w < 1 -> flares taller) then across to left.
    // - RTL (spine at right, x < 0): negative rotateY swings the left edge
    //   TOWARD the camera then across to right.
    final double signedRad = spineOnLeft ? rad : -rad;

    final Matrix4 matrix = Matrix4.identity()
      ..setEntry(3, 2, perspective)
      ..rotateY(signedRad);

    Widget face = showingBack
        ? Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(-1.0, 1.0, 1.0),
            child: back,
          )
        : front;

    // Layer realistic cylindrical paper lighting & spine crease on top of the
    // sheet face.
    face = Stack(
      fit: StackFit.expand,
      children: [
        face,
        IgnorePointer(
          child: CustomPaint(
            painter: _SheetLightingPainter(
              angleDegrees: clampedDeg,
              spineOnLeft: spineOnLeft,
              isCover: isCover,
              showingBack: showingBack,
            ),
          ),
        ),
      ],
    );
    if (cornerRadius > 0.0) {
      face = ClipRRect(
        borderRadius: BorderRadius.circular(cornerRadius),
        child: face,
      );
    }

    Widget result = Transform(
      alignment: spineOnLeft ? Alignment.centerLeft : Alignment.centerRight,
      transform: matrix,
      child: face,
    );

    if (opacity < 0.999) {
      result = Opacity(opacity: opacity.clamp(0.0, 1.0), child: result);
    }

    return result;
  }
}

/// Paints directional Lambertian darkening, cylindrical paper-curve highlight,
/// spine gutter crease, and crisp paper edge onto a turning sheet.
class _SheetLightingPainter extends CustomPainter {
  _SheetLightingPainter({
    required this.angleDegrees,
    required this.spineOnLeft,
    required this.isCover,
    required this.showingBack,
  });

  final double angleDegrees;
  final bool spineOnLeft;
  final bool isCover;
  final bool showingBack;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final Rect rect = Offset.zero & size;
    final double rad = angleDegrees * math.pi / 180.0;
    final double sinA = math.sin(rad); // 0 at 0°/180°, 1 at 90°

    // Note: on the back face, the whole sheet has been rotated past 90° so its
    // local spine edge is still the same side (left for LTR, right for RTL).
    final Alignment spineAlign = spineOnLeft
        ? Alignment.centerLeft
        : Alignment.centerRight;
    final Alignment outerAlign = spineOnLeft
        ? Alignment.centerRight
        : Alignment.centerLeft;

    if (isCover && !showingBack) {
      // Hardcover front: subtle spine crease + gentle darkening as it swings
      // edge-on toward 90°.
      if (sinA > 0.01) {
        canvas.drawRect(
          rect,
          Paint()..color = Color.fromRGBO(0, 0, 0, 0.24 * sinA),
        );
      }
      final Paint spineCrease = Paint()
        ..shader = LinearGradient(
          begin: spineAlign,
          end: outerAlign,
          colors: const [
            Color(0x38000000),
            Color(0x14FFFFFF),
            Color(0x00000000),
          ],
          stops: const [0.0, 0.035, 0.09],
        ).createShader(rect);
      canvas.drawRect(rect, spineCrease);
      return;
    }

    // Flexible paper shading (riffled pages & cover interior):
    // Creates the curved-cylinder highlight + deep gutter shadow seen while
    // pages riffle open.
    final double curveStrength = showingBack
        ? (0.45 + 0.55 * sinA)
        : (0.25 + 0.75 * sinA);

    final Paint cylinderPaint = Paint()
      ..shader = LinearGradient(
        begin: spineAlign,
        end: outerAlign,
        colors: showingBack
            ? [
                Color.fromRGBO(0, 0, 0, 0.36 * curveStrength), // spine gutter
                Color.fromRGBO(0, 0, 0, 0.12 * curveStrength),
                Color.fromRGBO(255, 255, 255, 0.38 * curveStrength), // crest
                Color.fromRGBO(0, 0, 0, 0.05 * curveStrength),
                Color.fromRGBO(0, 0, 0, 0.22 * curveStrength), // curled edge
              ]
            : [
                Color.fromRGBO(0, 0, 0, 0.28 * curveStrength), // spine gutter
                Color.fromRGBO(0, 0, 0, 0.06 * curveStrength),
                Color.fromRGBO(255, 255, 255, 0.24 * curveStrength), // belly
                Color.fromRGBO(0, 0, 0, 0.03 * curveStrength),
                Color.fromRGBO(0, 0, 0, 0.14 * curveStrength), // outer edge
              ],
        stops: const [0.0, 0.15, 0.45, 0.78, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, cylinderPaint);

    // Edge-on ambient darkening near 90°.
    if (sinA > 0.05) {
      final double darkAlpha = (showingBack ? 0.18 : 0.22) * sinA * sinA;
      canvas.drawRect(
        rect,
        Paint()..color = Color.fromRGBO(0, 0, 0, darkAlpha),
      );
    }

    // Crisp subtle paper edge line on the outer side so stacked riffling pages
    // clearly separate from one another.
    final double edgeX = spineOnLeft ? size.width - 0.5 : 0.5;
    canvas.drawLine(
      Offset(edgeX, 0),
      Offset(edgeX, size.height),
      Paint()
        ..color = const Color(0x2E000000)
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(_SheetLightingPainter oldDelegate) =>
      oldDelegate.angleDegrees != angleDegrees ||
      oldDelegate.spineOnLeft != spineOnLeft ||
      oldDelegate.isCover != isCover ||
      oldDelegate.showingBack != showingBack;
}

/// Paints the soft directional shadow cast by turning pages onto the flat
/// page lying underneath them.
class BookOpenCastShadow extends StatelessWidget {
  /// Creates a cast-shadow overlay for the flat page inside the book.
  const BookOpenCastShadow({
    super.key,
    required this.strength,
    required this.spread,
    required this.spineOnLeft,
  });

  /// Peak opacity strength (`0.0` → `1.0`).
  final double strength;

  /// Fraction of the page width covered by the shadow (`0.0` → `1.0`).
  final double spread;

  /// Whether the spine is on the left (`true` in LTR, `false` in RTL).
  final bool spineOnLeft;

  @override
  Widget build(BuildContext context) {
    if (strength <= 0.005 || spread <= 0.005) return const SizedBox.shrink();
    return IgnorePointer(
      child: CustomPaint(
        painter: _CastShadowPainter(
          strength: strength.clamp(0.0, 1.0),
          spread: spread.clamp(0.05, 1.0),
          spineOnLeft: spineOnLeft,
        ),
      ),
    );
  }
}

class _CastShadowPainter extends CustomPainter {
  _CastShadowPainter({
    required this.strength,
    required this.spread,
    required this.spineOnLeft,
  });

  final double strength;
  final double spread;
  final bool spineOnLeft;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final Rect rect = Offset.zero & size;
    final Alignment begin = spineOnLeft
        ? Alignment.centerLeft
        : Alignment.centerRight;
    final Alignment end = spineOnLeft
        ? Alignment.centerRight
        : Alignment.centerLeft;

    final Paint paint = Paint()
      ..shader = LinearGradient(
        begin: begin,
        end: end,
        colors: [
          Color.fromRGBO(0, 0, 0, 0.34 * strength),
          Color.fromRGBO(0, 0, 0, 0.14 * strength),
          const Color(0x00000000),
        ],
        stops: [0.0, spread * 0.45, spread],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(_CastShadowPainter oldDelegate) =>
      oldDelegate.strength != strength ||
      oldDelegate.spread != spread ||
      oldDelegate.spineOnLeft != spineOnLeft;
}
