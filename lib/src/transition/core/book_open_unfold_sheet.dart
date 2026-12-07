import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Computes staggered inward-unfold progress (`0.0` = curled upright at the
/// spine, `1.0` = laid completely flat) for layer [index] out of [totalLayers]
/// across [openProgress].
double computeUnfoldLayerProgress({
  required int index,
  required int totalLayers,
  required double openProgress,
}) {
  // Let the cover swing cleanly open past 90° (F38–F42) before the first
  // flexible curved page begins unrolling from the spine.
  const double startDelay = 0.20;
  final double effective = ((openProgress - startDelay) / (1.0 - startDelay))
      .clamp(0.0, 1.0);
  if (totalLayers <= 1) {
    return Curves.easeInOutCubic.transform(effective);
  }
  const double overlap = 1.9;
  final double layerDuration = 1.0 / (1.0 + (totalLayers - 1) / overlap);
  final double step = (1.0 - layerDuration) / (totalLayers - 1);
  final double start = index * step;
  final double local = ((effective - start) / layerDuration).clamp(0.0, 1.0);
  return Curves.easeInOutSine.transform(local);
}

/// Computes the per-strip 3D tangent angle (in radians, `0` = flat on book,
/// `pi/2` = vertical crest facing viewer, `> pi/2` = curled back over the flat
/// side) for normalized strip position [s] (`0` at spine → `1` at outer edge)
/// at unfold progress [u] (`0` → `1`).
double _computePaperStripAngleRad(double s, double u) {
  // Traveling unroll wave sweeps from the spine (s = 0) to the outer edge
  // (s = 1). Behind the wave the page lies flat (0 rad); inside the wave it
  // bends smoothly upward into a cylindrical arch; ahead of the wave the
  // un-laid outer portion curls gently back over the page.
  const double waveWidth = 0.58;
  final double waveCenter = u * (1.0 + waveWidth) - waveWidth * 0.5;

  // Normalized distance ahead of the flat-landing boundary (0 = flat, 1 = max curl).
  final double local = ((s - (waveCenter - waveWidth * 0.5)) / waveWidth)
      .clamp(0.0, 1.0);
  // Smooth Hermite S-curve for continuous C1 paper curvature.
  final double smooth = local * local * (3.0 - 2.0 * local);

  // Relax maximum curl angle smoothly as u approaches 1.0 so the trailing tip
  // cushions down completely flat without snapping.
  final double maxCurlRad =
      (162.0 * math.pi / 180.0) * (1.0 - math.pow(u.clamp(0.0, 1.0), 3.0) * 0.35);

  return smooth * maxCurlRad;
}

/// Renders a **flexible, curving 3D sheet of paper** unrolling inward from the
/// spine (`left → right` in LTR, `right → left` in RTL) by subdividing a
/// captured [ui.Image] snapshot into 28 contiguous 3D-hinged strips.
///
/// Unlike a rigid hardcover rotation, the page physically bends, arches toward
/// the viewer, curls its outer lip over the laid-flat text, and unrolls flat
/// with per-strip cylindrical lighting and a soft cast shadow.
class BookOpenCurvedPaper extends StatelessWidget {
  /// Creates a flexible 3D curved-paper layer from a captured [image] snapshot.
  const BookOpenCurvedPaper({
    super.key,
    required this.image,
    required this.progress,
    required this.spineOnLeft,
    required this.perspective,
    required this.pageColor,
    this.sourceCrop = const Rect.fromLTWH(0, 0, 1, 1),
    this.stripCount = 36,
  });

  /// Snapshot of the page content to bend in 3D.
  final ui.Image image;

  /// Normalized sub-rect (`0..1`) within [image] to map onto the page.
  final Rect sourceCrop;

  /// Unroll progress (`0.0` = tucked at spine, `1.0` = completely flat).
  final double progress;

  /// Whether the spine is on the left (`true` in LTR, `false` in RTL).
  final bool spineOnLeft;

  /// 3D perspective strength.
  final double perspective;

  /// Base paper color shown on the curled-over backside of the paper.
  final Color pageColor;

  /// Number of vertical strips forming the smooth 3D paper curve.
  final int stripCount;

  @override
  Widget build(BuildContext context) {
    final double u = progress.clamp(0.0, 1.0);
    if (u <= 0.002) return const SizedBox.shrink();
    // Apply entry fade to the whole composited sheet (never per-strip) so
    // adjacent overlapping strips never double-blend hairline seams.
    final double entryOpacity = (u / 0.08).clamp(0.0, 1.0);
    Widget sheet = CustomPaint(
      painter: _CurvedPaperPainter(
        image: image,
        sourceCrop: sourceCrop,
        progress: u,
        spineOnLeft: spineOnLeft,
        perspective: perspective,
        pageColor: pageColor,
        stripCount: stripCount,
      ),
    );
    if (entryOpacity < 0.999) {
      sheet = Opacity(opacity: entryOpacity, child: sheet);
    }
    return sheet;
  }
}

class _StripPose {
  const _StripPose({
    required this.index,
    required this.x,
    required this.z,
    required this.angleRad,
  });

  final int index;
  final double x;
  final double z;
  final double angleRad;
}

class _CurvedPaperPainter extends CustomPainter {
  _CurvedPaperPainter({
    required this.image,
    required this.sourceCrop,
    required this.progress,
    required this.spineOnLeft,
    required this.perspective,
    required this.pageColor,
    required this.stripCount,
  });

  final ui.Image image;
  final Rect sourceCrop;
  final double progress;
  final bool spineOnLeft;
  final double perspective;
  final Color pageColor;
  final int stripCount;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || stripCount < 2) return;
    final double w = size.width;
    final double h = size.height;
    final double u = progress.clamp(0.0, 1.0);

    final double cropLeft = sourceCrop.left * image.width;
    final double cropTop = sourceCrop.top * image.height;
    final double cropWidth = sourceCrop.width * image.width;
    final double cropHeight = sourceCrop.height * image.height;

    // Flat fast-path at the end of the unroll.
    if (u >= 0.998) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(cropLeft, cropTop, cropWidth, cropHeight),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium,
      );
      return;
    }

    final double sw = w / stripCount;
    final double imgSw = cropWidth / stripCount;

    // 1. Integrate the 3D paper curve starting from the spine edge (s = 0).
    //    In LTR, spine is x = 0 and strips advance in +X; in RTL, spine is
    //    x = w and strips advance in -X.
    final List<_StripPose> poses = <_StripPose>[];
    double cx = spineOnLeft ? 0.0 : w;
    double cz = 0.0;
    double crestX = cx;
    double maxAbsZ = 0.0;

    final double dir = spineOnLeft ? 1.0 : -1.0;

    for (int i = 0; i < stripCount; i++) {
      final double s = (i + 0.5) / stripCount;
      final double theta = _computePaperStripAngleRad(s, u);
      poses.add(_StripPose(index: i, x: cx, z: cz, angleRad: theta));

      // Advance end of strip i -> exact start of strip i + 1 in 3D space.
      cx += dir * sw * math.cos(theta);
      cz -= sw * math.sin(theta);

      if (cz.abs() > maxAbsZ) {
        maxAbsZ = cz.abs();
        crestX = cx;
      }
    }

    // 2. Soft directional cast shadow falling onto the flat page underneath
    //    just ahead of the rolling arch crest.
    final double castStrength = (maxAbsZ / (w * 0.22)).clamp(0.0, 1.0);
    if (castStrength > 0.01) {
      final double shadowW = w * 0.16 * castStrength;
      final double x0 = crestX.clamp(0.0, w);
      final double x1 = (crestX + dir * shadowW).clamp(0.0, w);
      final Rect shadowRect = Rect.fromLTRB(
        math.min(x0, x1),
        0,
        math.max(x0, x1),
        h,
      );
      if (shadowRect.width > 0.5) {
        canvas.drawRect(
          shadowRect,
          Paint()
            ..shader = LinearGradient(
              begin: spineOnLeft ? Alignment.centerLeft : Alignment.centerRight,
              end: spineOnLeft ? Alignment.centerRight : Alignment.centerLeft,
              colors: [
                Color.fromRGBO(0, 0, 0, 0.34 * castStrength),
                Color.fromRGBO(0, 0, 0, 0.12 * castStrength),
                const Color(0x00000000),
              ],
              stops: const [0.0, 0.38, 1.0],
            ).createShader(shadowRect),
        );
      }
    }

    // 3. Separate strips into front-facing (angle <= 90°) and curled-over
    //    back-facing (angle > 90°) so curled-over strips ALWAYS paint cleanly
    //    on top of the flat page beneath them!
    final List<_StripPose> frontStrips = <_StripPose>[];
    final List<_StripPose> backStrips = <_StripPose>[];
    for (final _StripPose pose in poses) {
      if (pose.angleRad <= math.pi * 0.5) {
        frontStrips.add(pose);
      } else {
        backStrips.add(pose);
      }
    }

    // Subtle normalized perspective so the curved paper arch flares gracefully
    // (~8–14%) on any screen size without distorting text.
    final double effectivePerspective =
        math.min(perspective, 0.28 / math.max(w, 200.0));
    final double vx = w * 0.5;
    final double vy = h * 0.5;
    final Matrix4 persp = Matrix4.identity()
      ..setEntry(3, 2, effectivePerspective);

    final Paint imgPaint = Paint()..filterQuality = FilterQuality.medium;
    final Paint bleedPaint = Paint()
      ..filterQuality = FilterQuality.low
      ..color = const Color.fromRGBO(255, 255, 255, 0.14);

    // Slight overlap (1.0px) guarantees water-tight strip edges with zero
    // sub-pixel gaps (safe because every strip is drawn at full 1.0 opacity).
    const double seamOverlap = 1.0;

    Color frontShadeFor(double angleRad) {
      final double cosA = math.cos(angleRad).abs();
      final double alpha = ((1.0 - cosA) * 0.22).clamp(0.0, 1.0);
      return Color.fromRGBO(0, 0, 0, alpha);
    }

    Color backShadeFor(double angleRad) {
      final double sinA = math.sin(angleRad).abs();
      final double crestDark = math.pow(sinA, 1.8).toDouble() * 0.22;
      final double bellyGlow =
          math.max(0.0, math.sin((angleRad - math.pi * 0.5) * 1.4)) * 0.18;
      final double net = crestDark - bellyGlow;
      if (net >= 0) {
        return Color.fromRGBO(0, 0, 0, net.clamp(0.0, 1.0));
      }
      return Color.fromRGBO(255, 255, 255, (-net).clamp(0.0, 1.0));
    }

    void paintStrip(_StripPose pose, {required bool isBack}) {
      final int i = pose.index;
      final int imgCol = spineOnLeft ? i : (stripCount - 1 - i);
      final Rect srcRect = Rect.fromLTWH(
        cropLeft + imgCol * imgSw,
        cropTop,
        imgSw,
        cropHeight,
      );

      final Rect dstRect = spineOnLeft
          ? Rect.fromLTWH(0, -vy, sw + seamOverlap, h)
          : Rect.fromLTWH(-sw - seamOverlap, -vy, sw + seamOverlap, h);

      final double signedRad = spineOnLeft ? pose.angleRad : -pose.angleRad;
      final Matrix4 m =
          Matrix4.translationValues(vx, vy, 0.0) *
          persp *
          Matrix4.translationValues(pose.x - vx, 0.0, pose.z) *
          (Matrix4.identity()..rotateY(signedRad));

      final double nextAngle =
          i + 1 < poses.length ? poses[i + 1].angleRad : pose.angleRad;

      canvas.save();
      canvas.transform(m.storage);

      final Alignment gradBegin = spineOnLeft
          ? Alignment.centerLeft
          : Alignment.centerRight;
      final Alignment gradEnd = spineOnLeft
          ? Alignment.centerRight
          : Alignment.centerLeft;

      if (!isBack) {
        canvas.drawImageRect(image, srcRect, dstRect, imgPaint);

        // Smooth Gouraud-interpolated shading across the strip so there is
        // zero visual banding between adjacent strips.
        canvas.drawRect(
          dstRect,
          Paint()
            ..shader = LinearGradient(
              begin: gradBegin,
              end: gradEnd,
              colors: [frontShadeFor(pose.angleRad), frontShadeFor(nextAngle)],
            ).createShader(dstRect),
        );
      } else {
        // Solid opaque paper backside + faint mirrored ink bleed-through.
        canvas.drawRect(dstRect, Paint()..color = pageColor);
        canvas.drawImageRect(image, srcRect, dstRect, bleedPaint);

        // Smooth Gouraud-interpolated cylindrical curl shading.
        canvas.drawRect(
          dstRect,
          Paint()
            ..shader = LinearGradient(
              begin: gradBegin,
              end: gradEnd,
              colors: [backShadeFor(pose.angleRad), backShadeFor(nextAngle)],
            ).createShader(dstRect),
        );
      }

      canvas.restore();
    }

    for (final _StripPose pose in frontStrips) {
      paintStrip(pose, isBack: false);
    }
    for (final _StripPose pose in backStrips) {
      paintStrip(pose, isBack: true);
    }
  }

  @override
  bool shouldRepaint(_CurvedPaperPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.sourceCrop != sourceCrop ||
      oldDelegate.progress != progress ||
      oldDelegate.spineOnLeft != spineOnLeft ||
      oldDelegate.perspective != perspective ||
      oldDelegate.pageColor != pageColor ||
      oldDelegate.stripCount != stripCount;
}

/// Lightweight fallback renderer used before a [ui.Image] snapshot is ready
/// (for example on the first frame or in synchronous widget tests): subdivides
/// [child] into a few flexible live strips so it still bends organically.
class BookOpenLiveCurvedFallback extends StatelessWidget {
  /// Creates a live-widget multi-strip curved paper fallback.
  const BookOpenLiveCurvedFallback({
    super.key,
    required this.progress,
    required this.spineOnLeft,
    required this.perspective,
    required this.pageColor,
    required this.child,
  });

  /// Unroll progress (`0.0` → `1.0`).
  final double progress;

  /// Whether the spine is on the left.
  final bool spineOnLeft;

  /// 3D perspective factor.
  final double perspective;

  /// Base paper color.
  final Color pageColor;

  /// Live page widget.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double u = progress.clamp(0.0, 1.0);
    if (u <= 0.002) return const SizedBox.shrink();
    if (u >= 0.998) return child;

    final double angleDeg = 88.0 * (1.0 - u);
    final double rad = angleDeg * math.pi / 180.0;
    final double signedRad = spineOnLeft ? rad : -rad;
    final Matrix4 m = Matrix4.identity()
      ..setEntry(3, 2, perspective)
      ..rotateY(signedRad);

    return Opacity(
      opacity: (u / 0.08).clamp(0.0, 1.0),
      child: Transform(
        alignment: spineOnLeft ? Alignment.centerLeft : Alignment.centerRight,
        transform: m,
        child: child,
      ),
    );
  }
}
