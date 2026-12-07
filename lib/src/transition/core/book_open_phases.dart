import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

/// Splits a book-open transition into phases along the route animation.
///
/// Each phase is an [Interval] of the route animation (0.0 → 1.0), so phases
/// may overlap. Pass `null` for a phase to skip it.
@immutable
class BookOpenPhases {
  /// Creates a phase layout. Every interval must lie within 0.0 and 1.0.
  const BookOpenPhases({
    this.lift = const Interval(0.0, 0.12, curve: Curves.easeOut),
    this.fly = const Interval(0.04, 0.32, curve: Curves.easeInOutCubic),
    this.reveal = const Interval(0.30, 0.34),
    this.open = const Interval(0.32, 0.94),
    this.zoom = const Interval(0.46, 0.96, curve: Curves.easeInOutCubic),
    this.barrier = const Interval(0.0, 0.28, curve: Curves.easeOut),
  });

  /// The default phase layout: lift → fly to center → 3D open + page riffle
  /// overlapping with zoom into the destination.
  static const BookOpenPhases standard = BookOpenPhases();

  /// A layout without the 3D opening and zoom: the cover flies straight to
  /// the target and cross-fades into the destination.
  static const BookOpenPhases flyOnly = BookOpenPhases(
    lift: Interval(0.0, 0.15, curve: Curves.easeOut),
    fly: Interval(0.05, 0.75, curve: Curves.easeInOutCubic),
    reveal: Interval(0.6, 1.0, curve: Curves.easeOut),
    open: null,
    zoom: null,
    barrier: Interval(0.0, 0.5, curve: Curves.easeOut),
  );

  /// The source scales up and its shadow grows before it leaves its place.
  ///
  /// The lift is undone while the cover flies.
  final Interval? lift;

  /// The cover moves from the source to the closed book position.
  ///
  /// When `null`, the transition has no flight and falls back to a fade.
  final Interval? fly;

  /// The destination becomes visible.
  ///
  /// With [open], the destination appears underneath the opening cover.
  /// Without [open], the destination cross-fades over the cover.
  final Interval? reveal;

  /// The cover, then the riffled pages, rotate open around the spine.
  final Interval? open;

  /// The open book grows from the closed position to the target.
  ///
  /// When `null`, the cover lands directly on the target.
  final Interval? zoom;

  /// The background dims and blurs.
  final Interval? barrier;

  @override
  bool operator ==(Object other) =>
      other is BookOpenPhases &&
      other.lift == lift &&
      other.fly == fly &&
      other.reveal == reveal &&
      other.open == open &&
      other.zoom == zoom &&
      other.barrier == barrier;

  @override
  int get hashCode => Object.hash(lift, fly, reveal, open, zoom, barrier);
}

/// Evaluates [phase] at [t], returning 0 for a skipped phase.
double evaluatePhase(Interval? phase, double t) =>
    phase == null ? 0.0 : phase.transform(t.clamp(0.0, 1.0));
