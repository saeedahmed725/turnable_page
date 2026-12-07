import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/widgets.dart';

import '../source/book_open_source.dart';
import '../style/book_open_style.dart';
import 'book_open_phases.dart';
import 'book_open_registry.dart';

/// Paints a book-open transition for a route: the barrier, the destination
/// and, while in flight, the cover.
///
/// Router-agnostic: it only needs the route it belongs to and the route's
/// animation, so it can back a `PageRoute`, a `Page` or a
/// `transitionsBuilder`.
class BookOpenTransitionLayer extends StatefulWidget {
  /// Creates the transition layer for [route].
  const BookOpenTransitionLayer({
    super.key,
    required this.tag,
    required this.route,
    required this.animation,
    required this.style,
    required this.child,
  });

  /// Tag shared with the [BookOpenSource] and optional target.
  final Object tag;

  /// The route being opened or closed.
  final Route<Object?> route;

  /// The route's primary animation.
  final Animation<double> animation;

  /// Visual and timing configuration.
  final BookOpenStyle style;

  /// The destination content.
  final Widget child;

  @override
  State<BookOpenTransitionLayer> createState() =>
      _BookOpenTransitionLayerState();
}

class _BookOpenTransitionLayerState extends State<BookOpenTransitionLayer> {
  final GlobalKey _layerKey = GlobalKey();

  /// The source currently hidden by this transition.
  BookOpenSourceState? _source;

  /// Source rect in global coordinates, captured when a flight starts.
  Rect? _sourceRect;

  /// The source's untransformed layout size.
  Size? _coverSize;

  /// The cover widget, wrapped in the source's inherited themes.
  Widget? _cover;

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_handleStatus);
    _handleStatus(widget.animation.status);
  }

  @override
  void didUpdateWidget(BookOpenTransitionLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeStatusListener(_handleStatus);
      widget.animation.addStatusListener(_handleStatus);
    }
    if (oldWidget.tag != widget.tag) {
      _releaseSource();
      _handleStatus(widget.animation.status);
    }
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_handleStatus);
    _releaseSource();
    super.dispose();
  }

  void _handleStatus(AnimationStatus status) {
    switch (status) {
      case AnimationStatus.forward:
      case AnimationStatus.reverse:
        _captureSource();
      case AnimationStatus.dismissed:
        _releaseSource();
      case AnimationStatus.completed:
        break;
    }
  }

  /// Finds the source, hides it and records where it is.
  ///
  /// Called at the start of each direction so a closing flight returns to
  /// where the source is now, even if it moved or was rebuilt.
  void _captureSource() {
    final BookOpenEndpoint? found = BookOpenRegistry.findSource(
      widget.tag,
      widget.route,
    );
    final BookOpenSourceState? source = found is BookOpenSourceState
        ? found
        : null;
    if (!identical(source, _source)) {
      _releaseSource();
      source?.hide();
      _source = source;
    }
    if (source == null) {
      _sourceRect = null;
      _coverSize = null;
      _cover = null;
      return;
    }
    _sourceRect = source.globalRect;
    _coverSize = source.layoutSize;
    _cover = InheritedTheme.capture(
      from: source.context,
      to: null,
    ).wrap(source.widget.child);
  }

  void _releaseSource() {
    _source?.show();
    _source = null;
  }

  /// Source and landing rects in this layer's coordinates, or `null` when
  /// the cover cannot fly (no source, not laid out, or off-screen).
  ({Rect from, Rect to})? _resolveFlight() {
    final Rect? sourceRect = _sourceRect;
    final Size? coverSize = _coverSize;
    if (_source == null || sourceRect == null || coverSize == null) {
      return null;
    }
    if (coverSize.isEmpty) return null;
    final RenderObject? object = _layerKey.currentContext?.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize) {
      return null;
    }
    final Matrix4 toLocal = object.getTransformTo(null);
    if (toLocal.invert() == 0) return null;
    final Rect bounds = Offset.zero & object.size;
    final Rect from = MatrixUtils.transformRect(toLocal, sourceRect);
    if (!from.overlaps(bounds)) return null;

    final Rect? targetGlobal = BookOpenRegistry.findTarget(
      widget.tag,
      widget.route,
    )?.globalRect;
    final Rect target = targetGlobal == null
        ? bounds
        : MatrixUtils.transformRect(toLocal, targetGlobal);
    final FittedSizes fitted = applyBoxFit(
      widget.style.coverFit,
      coverSize,
      target.size,
    );
    final Rect to = Alignment.center.inscribe(fitted.destination, target);
    return (from: from, to: to);
  }

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion =
        widget.style.respectReduceMotion &&
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    return AnimatedBuilder(
      animation: widget.animation,
      child: widget.child,
      builder: (context, child) {
        final double t = widget.animation.value;
        final BookOpenStyle style = widget.style;
        final BookOpenPhases phases = style.phases;

        final ({Rect from, Rect to})? flight =
            reduceMotion || phases.fly == null ? null : _resolveFlight();

        final double reveal;
        final double scale;
        if (flight != null) {
          reveal = phases.reveal == null
              ? (t >= 1.0 ? 1.0 : 0.0)
              : evaluatePhase(phases.reveal, t);
          scale = 1.0;
        } else {
          reveal = Curves.easeOut.transform(t.clamp(0.0, 1.0));
          scale = reduceMotion ? 1.0 : lerpDouble(0.94, 1.0, reveal)!;
        }

        return Stack(
          key: _layerKey,
          fit: StackFit.expand,
          children: [
            _buildBarrier(evaluatePhase(phases.barrier, t)),
            Opacity(
              opacity: reveal,
              child: Transform.scale(scale: scale, child: child),
            ),
            if (flight != null && reveal < 1.0)
              _buildShuttle(flight.from, flight.to, t, reveal),
          ],
        );
      },
    );
  }

  Widget _buildBarrier(double amount) {
    if (amount <= 0.0) return const SizedBox.shrink();
    final Color? color = widget.style.barrierColor;
    Widget barrier = color == null
        ? const SizedBox.expand()
        : ColoredBox(color: color.withValues(alpha: color.a * amount));
    final double blur = widget.style.barrierBlur * amount;
    if (blur > 0.0) {
      barrier = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: barrier,
      );
    }
    return IgnorePointer(child: barrier);
  }

  Widget _buildShuttle(Rect from, Rect to, double t, double reveal) {
    final BookOpenStyle style = widget.style;
    final double fly = evaluatePhase(style.phases.fly, t);
    final double lift = evaluatePhase(style.phases.lift, t) * (1.0 - fly);
    final double scale = 1.0 + (style.liftScale - 1.0) * lift;
    final double shadow =
        math.max(lift, math.sin(math.pi * fly)) * (1.0 - reveal);
    final Color? shadowColor = style.shadowColor;

    return Positioned.fromRect(
      rect: Rect.lerp(from, to, fly)!,
      child: IgnorePointer(
        child: Opacity(
          opacity: 1.0 - reveal,
          child: Transform.scale(
            scale: scale,
            child: DecoratedBox(
              decoration: BoxDecoration(
                boxShadow: shadowColor == null || shadow <= 0.0
                    ? null
                    : [
                        BoxShadow(
                          color: shadowColor.withValues(
                            alpha: shadowColor.a * shadow,
                          ),
                          blurRadius: style.shadowBlur * shadow,
                          offset: Offset(0, style.shadowBlur * 0.4 * shadow),
                        ),
                      ],
              ),
              child: FittedBox(
                fit: BoxFit.fill,
                child: SizedBox.fromSize(size: _coverSize, child: _cover),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
