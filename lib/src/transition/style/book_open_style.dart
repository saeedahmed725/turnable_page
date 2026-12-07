import 'package:flutter/widgets.dart';

import '../core/book_open_phases.dart';

/// Builds one sheet face shown while the book opens.
///
/// [index] is 0 for the cover and 1, 2, ... for the pages that riffle after
/// it. [isBack] is true for the side that faces the reader once the sheet has
/// turned past 90°.
typedef BookOpenSheetBuilder =
    Widget Function(BuildContext context, int index, bool isBack);

/// Builds a custom page-stack widget showing the book's paper thickness.
///
/// [thickness] goes from `1.0` when the book is closed to `0.0` as the pages
/// open and zoom in.
typedef BookOpenPageStackBuilder =
    Widget Function(BuildContext context, double thickness, bool spineOnLeft);

/// Which edge the book's spine sits on.
enum BookOpenSpineSide {
  /// Spine on the left (standard LTR books).
  left,

  /// Spine on the right (RTL books, e.g. Arabic, Hebrew, Japanese manga).
  right,
}

/// Visual choreography for how the pages open during a book-open transition.
enum BookOpenAnimationStyle {
  /// **Style 1 (default — reference GIF style):**
  /// The cover swings open outward around the spine, while stacked pages
  /// sequentially unfold **inward** from the spine across the book (left →
  /// right in LTR, right → left in RTL) with a curved translucent paper fold
  /// until the destination lays completely flat.
  unfold,

  /// **Style 2 (3D spread flip):**
  /// The cover and riffling pages all rotate outward in 3D around the spine
  /// (right → left in LTR, left → right in RTL) as an open spread before
  /// zooming into the destination.
  flip,
}

/// Visual and timing configuration for a book-open transition.
@immutable
class BookOpenStyle {
  /// Creates a style. All values have defaults that match the reference
  /// design.
  const BookOpenStyle({
    this.duration = const Duration(milliseconds: 1400),
    this.reverseDuration,
    this.phases = BookOpenPhases.standard,
    this.animationStyle = BookOpenAnimationStyle.unfold,
    this.spineSide,
    this.liftScale = 1.05,
    this.closedScale = 0.64,
    this.openAngle = 180.0,
    this.perspective = 0.00055,
    this.riffleCount = 4,
    this.pageColor = const Color(0xFFFBF8F1),
    this.pageStackDepth = 8,
    this.bookCornerRadius = 4.0,
    this.pageStackBuilder,
    this.sheetBuilder,
    this.barrierColor = const Color(0xCC111111),
    this.barrierBlur = 8.0,
    this.shadowColor = const Color(0x73000000),
    this.shadowBlur = 28.0,
    this.coverFit = BoxFit.contain,
    this.respectReduceMotion = true,
  }) : assert(liftScale > 0),
       assert(closedScale > 0 && closedScale <= 1),
       assert(openAngle >= 0 && openAngle <= 180),
       assert(riffleCount >= 0),
       assert(pageStackDepth >= 0),
       assert(bookCornerRadius >= 0),
       assert(barrierBlur >= 0),
       assert(shadowBlur >= 0);

  /// Duration of the opening transition.
  final Duration duration;

  /// Duration of the closing transition. Defaults to [duration].
  final Duration? reverseDuration;

  /// How the route animation is split into phases.
  final BookOpenPhases phases;

  /// How pages open during the transition ([BookOpenAnimationStyle.unfold] or
  /// [BookOpenAnimationStyle.flip]).
  final BookOpenAnimationStyle animationStyle;

  /// Which side the book's spine sits on. When `null`, follows the ambient
  /// [Directionality] (`left` for LTR, `right` for RTL).
  final BookOpenSpineSide? spineSide;

  /// Scale applied to the cover at the peak of the lift phase.
  final double liftScale;

  /// Size of the closed book, where the cover lands before opening, as a
  /// fraction of the target size. Ignored when [BookOpenPhases.zoom] is
  /// `null`: the cover then lands on the target itself.
  final double closedScale;

  /// How far, in degrees, the cover and riffled pages swing open.
  final double openAngle;

  /// Strength of the 3D perspective while sheets rotate.
  final double perspective;

  /// Number of pages that riffle open after the cover before the destination
  /// is fully revealed.
  final int riffleCount;

  /// Paper color for riffled pages, the cover's inside and the page stack.
  final Color pageColor;

  /// Number of page edges drawn under the book to show its thickness.
  final int pageStackDepth;

  /// Corner radius of the book's pages, so the page stack drawn behind the
  /// cover follows the cover's rounded corners. Match it to your cover's
  /// radius; `0` gives square pages.
  final double bookCornerRadius;

  /// Custom page-stack thickness layer. When `null`, uses the built-in
  /// stacked-paper edge painter.
  final BookOpenPageStackBuilder? pageStackBuilder;

  /// Custom faces for the turning sheets. Without it, the cover's front is
  /// always the source widget, and other faces are plain [pageColor] paper.
  ///
  /// Called for the cover's back (`index == 0, isBack == true`) and both
  /// sides of every riffled page (`index >= 1`).
  final BookOpenSheetBuilder? sheetBuilder;

  /// Color laid over the previous screen. `null` disables dimming.
  final Color? barrierColor;

  /// Blur sigma applied to the previous screen. `0` disables blurring.
  final double barrierBlur;

  /// Color of the shadow under the flying cover. `null` disables it.
  final Color? shadowColor;

  /// Blur radius of the shadow under the flying cover at its peak.
  final double shadowBlur;

  /// How the cover's original aspect ratio is fitted into the closed book
  /// rect.
  ///
  /// [BoxFit.contain] keeps the cover's proportions; [BoxFit.fill] stretches
  /// it to exactly match the target.
  final BoxFit coverFit;

  /// Whether to replace the flight with a plain fade when the platform asks
  /// for reduced motion ([MediaQueryData.disableAnimations]).
  final bool respectReduceMotion;

  /// The effective closing duration.
  Duration get effectiveReverseDuration => reverseDuration ?? duration;

  /// Returns a copy with the given fields replaced.
  BookOpenStyle copyWith({
    Duration? duration,
    Duration? reverseDuration,
    BookOpenPhases? phases,
    BookOpenAnimationStyle? animationStyle,
    BookOpenSpineSide? spineSide,
    double? liftScale,
    double? closedScale,
    double? openAngle,
    double? perspective,
    int? riffleCount,
    Color? pageColor,
    int? pageStackDepth,
    double? bookCornerRadius,
    BookOpenPageStackBuilder? pageStackBuilder,
    BookOpenSheetBuilder? sheetBuilder,
    Color? barrierColor,
    double? barrierBlur,
    Color? shadowColor,
    double? shadowBlur,
    BoxFit? coverFit,
    bool? respectReduceMotion,
  }) {
    return BookOpenStyle(
      duration: duration ?? this.duration,
      reverseDuration: reverseDuration ?? this.reverseDuration,
      phases: phases ?? this.phases,
      animationStyle: animationStyle ?? this.animationStyle,
      spineSide: spineSide ?? this.spineSide,
      liftScale: liftScale ?? this.liftScale,
      closedScale: closedScale ?? this.closedScale,
      openAngle: openAngle ?? this.openAngle,
      perspective: perspective ?? this.perspective,
      riffleCount: riffleCount ?? this.riffleCount,
      pageColor: pageColor ?? this.pageColor,
      pageStackDepth: pageStackDepth ?? this.pageStackDepth,
      bookCornerRadius: bookCornerRadius ?? this.bookCornerRadius,
      pageStackBuilder: pageStackBuilder ?? this.pageStackBuilder,
      sheetBuilder: sheetBuilder ?? this.sheetBuilder,
      barrierColor: barrierColor ?? this.barrierColor,
      barrierBlur: barrierBlur ?? this.barrierBlur,
      shadowColor: shadowColor ?? this.shadowColor,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      coverFit: coverFit ?? this.coverFit,
      respectReduceMotion: respectReduceMotion ?? this.respectReduceMotion,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BookOpenStyle &&
      other.duration == duration &&
      other.reverseDuration == reverseDuration &&
      other.phases == phases &&
      other.animationStyle == animationStyle &&
      other.spineSide == spineSide &&
      other.liftScale == liftScale &&
      other.closedScale == closedScale &&
      other.openAngle == openAngle &&
      other.perspective == perspective &&
      other.riffleCount == riffleCount &&
      other.pageColor == pageColor &&
      other.pageStackDepth == pageStackDepth &&
      other.bookCornerRadius == bookCornerRadius &&
      other.pageStackBuilder == pageStackBuilder &&
      other.sheetBuilder == sheetBuilder &&
      other.barrierColor == barrierColor &&
      other.barrierBlur == barrierBlur &&
      other.shadowColor == shadowColor &&
      other.shadowBlur == shadowBlur &&
      other.coverFit == coverFit &&
      other.respectReduceMotion == respectReduceMotion;

  @override
  int get hashCode => Object.hashAll([
    duration,
    reverseDuration,
    phases,
    animationStyle,
    spineSide,
    liftScale,
    closedScale,
    openAngle,
    perspective,
    riffleCount,
    pageColor,
    pageStackDepth,
    bookCornerRadius,
    pageStackBuilder,
    sheetBuilder,
    barrierColor,
    barrierBlur,
    shadowColor,
    shadowBlur,
    coverFit,
    respectReduceMotion,
  ]);
}
