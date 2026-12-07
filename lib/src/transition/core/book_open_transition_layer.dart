import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../source/book_open_source.dart';
import '../style/book_open_style.dart';
import '../style/default_page_stack.dart';
import 'book_open_phases.dart';
import 'book_open_registry.dart';
import 'book_open_sheet.dart';
import 'book_open_unfold_sheet.dart';

/// Paints a book-open transition for a route: the barrier, the destination,
/// and while in flight, the 3D opening cover, flexible bending/flipping pages,
/// and page stack.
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

class _FlightGeometry {
  const _FlightGeometry({
    required this.bounds,
    required this.from,
    required this.closed,
    required this.target,
  });

  final Rect bounds;
  final Rect from;
  final Rect closed;
  final Rect target;
}

class _BookOpenTransitionLayerState extends State<BookOpenTransitionLayer> {
  static const ValueKey<String> _destSlotKey = ValueKey<String>(
    '_book_open_destination_slot',
  );

  final GlobalKey _layerKey = GlobalKey();
  final GlobalKey _destContainerKey = GlobalKey();
  final GlobalKey _destBoundaryKey = GlobalKey();

  /// The source currently hidden by this transition.
  BookOpenSourceState? _source;

  /// Source rect in global coordinates, captured when a flight starts.
  Rect? _sourceRect;

  /// The source's untransformed layout size.
  Size? _coverSize;

  /// Inherited themes captured from the source so both the flying cover and
  /// custom sheet widgets keep the app's typography and theme.
  CapturedThemes? _capturedThemes;

  /// The cover widget, wrapped in the source's inherited themes.
  Widget? _cover;

  /// Snapshots used by [BookOpenAnimationStyle.unfold] to bend pages as real
  /// flexible 28-strip 3D paper sheets.
  final Map<int, GlobalKey> _previewBoundaryKeys = <int, GlobalKey>{};
  final Map<int, ui.Image> _previewSnapshots = <int, ui.Image>{};
  ui.Image? _destSnapshot;
  bool _needsCapture = false;
  bool _captureInFlight = false;
  int _captureAttempts = 0;
  int _captureEpoch = 0;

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
    _captureEpoch++;
    widget.animation.removeStatusListener(_handleStatus);
    _disposeSnapshots();
    _releaseSource();
    super.dispose();
  }

  void _disposeSnapshots({bool keepPreviews = false}) {
    _destSnapshot?.dispose();
    _destSnapshot = null;
    if (!keepPreviews) {
      for (final ui.Image img in _previewSnapshots.values) {
        img.dispose();
      }
      _previewSnapshots.clear();
      _previewBoundaryKeys.clear();
    }
  }

  void _handleStatus(AnimationStatus status) {
    switch (status) {
      case AnimationStatus.forward:
        _captureSource();
        if (_usesCurvedSnapshots) {
          _captureEpoch++;
          _disposeSnapshots();
          _needsCapture = true;
          _captureAttempts = 0;
          _scheduleSnapshotCapture();
        }
      case AnimationStatus.reverse:
        _captureSource();
        if (_usesCurvedSnapshots) {
          _captureEpoch++;
          // Re-capture destination so closing curls the exact page the user
          // is currently reading!
          _disposeSnapshots(keepPreviews: true);
          _needsCapture = true;
          _captureAttempts = 0;
          _scheduleSnapshotCapture();
        }
      case AnimationStatus.dismissed:
        _captureEpoch++;
        _needsCapture = false;
        _disposeSnapshots();
        _releaseSource();
      case AnimationStatus.completed:
        _needsCapture = false;
    }
  }

  bool get _usesCurvedSnapshots =>
      widget.style.phases.open != null &&
      widget.style.animationStyle == BookOpenAnimationStyle.unfold;

  GlobalKey _previewKeyFor(int sheetIndex) =>
      _previewBoundaryKeys.putIfAbsent(sheetIndex, GlobalKey.new);

  void _scheduleSnapshotCapture() {
    if (_captureInFlight || !_needsCapture) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _performSnapshotCapture();
    });
  }

  Future<void> _performSnapshotCapture() async {
    if (!mounted || !_needsCapture || _captureInFlight) return;
    _captureInFlight = true;
    final int epoch = _captureEpoch;

    try {
      final double dpr = math.min(
        View.maybeOf(context)?.devicePixelRatio ?? 1.0,
        2.0,
      );
      bool allReady = true;

      // 1. Capture live destination snapshot.
      if (_destSnapshot == null) {
        final RenderObject? obj = _destBoundaryKey.currentContext
            ?.findRenderObject();
        if (obj is RenderRepaintBoundary &&
            obj.attached &&
            obj.hasSize &&
            !obj.debugNeedsPaint) {
          try {
            final ui.Image img = await obj.toImage(pixelRatio: dpr);
            if (!mounted || epoch != _captureEpoch) {
              img.dispose();
              return;
            }
            _destSnapshot = img;
          } catch (_) {
            // Fall back gracefully to live rendering if capture fails.
          }
        } else {
          allReady = false;
        }
      }

      // 2. Capture preview page snapshots (1 .. riffleCount).
      final int previewCount = widget.style.riffleCount;
      for (int idx = 1; idx <= previewCount; idx++) {
        if (_previewSnapshots.containsKey(idx)) continue;
        final RenderObject? obj = _previewBoundaryKeys[idx]?.currentContext
            ?.findRenderObject();
        if (obj is RenderRepaintBoundary &&
            obj.attached &&
            obj.hasSize &&
            !obj.debugNeedsPaint) {
          try {
            final ui.Image img = await obj.toImage(pixelRatio: dpr);
            if (!mounted || epoch != _captureEpoch) {
              img.dispose();
              return;
            }
            _previewSnapshots[idx] = img;
          } catch (_) {
            // Fall back gracefully if capture fails.
          }
        } else {
          allReady = false;
        }
      }

      if (!mounted || epoch != _captureEpoch) return;

      if (allReady || _captureAttempts >= 6) {
        _needsCapture = false;
        setState(() {});
      } else {
        _captureAttempts++;
        _captureInFlight = false;
        _scheduleSnapshotCapture();
        return;
      }
    } finally {
      _captureInFlight = false;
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
      _capturedThemes = null;
      _cover = null;
      return;
    }
    _sourceRect = source.globalRect;
    _coverSize = source.layoutSize;
    _capturedThemes = InheritedTheme.capture(from: source.context, to: null);
    _cover = _capturedThemes!.wrap(source.widget.child);
  }

  void _releaseSource() {
    _source?.show();
    _source = null;
  }

  /// Resolves the source, closed-book, and final-target rects in this layer's
  /// coordinates, or `null` when the cover cannot fly.
  _FlightGeometry? _resolveFlight() {
    final Rect? sourceRect = _sourceRect;
    final Size? coverSize = _coverSize;
    if (_source == null || sourceRect == null || coverSize == null) {
      return null;
    }
    if (coverSize.isEmpty) return null;
    final RenderObject? layerObject = _layerKey.currentContext
        ?.findRenderObject();
    if (layerObject is! RenderBox ||
        !layerObject.attached ||
        !layerObject.hasSize) {
      return null;
    }
    final Matrix4 toLocal = layerObject.getTransformTo(null);
    if (toLocal.invert() == 0) return null;
    final Rect bounds = Offset.zero & layerObject.size;
    final Rect from = MatrixUtils.transformRect(toLocal, sourceRect);
    if (!from.overlaps(bounds)) return null;

    // Measure the target inside the untransformed destination container so
    // zooming the destination never creates a feedback loop on its rect.
    Rect target = bounds;
    final BookOpenEndpoint? targetEndpoint = BookOpenRegistry.findTarget(
      widget.tag,
      widget.route,
    );
    if (targetEndpoint != null && targetEndpoint.mounted) {
      final RenderObject? targetObj = targetEndpoint.context.findRenderObject();
      final RenderObject? destObj = _destContainerKey.currentContext
          ?.findRenderObject();
      if (targetObj is RenderBox && targetObj.attached && targetObj.hasSize) {
        if (destObj is RenderBox && destObj.attached && destObj.hasSize) {
          target = MatrixUtils.transformRect(
            targetObj.getTransformTo(destObj),
            Offset.zero & targetObj.size,
          );
        } else {
          target = MatrixUtils.transformRect(
            toLocal,
            MatrixUtils.transformRect(
              targetObj.getTransformTo(null),
              Offset.zero & targetObj.size,
            ),
          );
        }
      }
    }

    final BookOpenStyle style = widget.style;
    final bool hasZoom = style.phases.zoom != null;
    final bool hasOpen = style.phases.open != null;

    if (hasZoom) {
      final Size closedArea = Size(
        target.width * style.closedScale,
        target.height * style.closedScale,
      );
      final FittedSizes fittedClosed = applyBoxFit(
        style.coverFit,
        coverSize,
        closedArea,
      );
      final Rect closed = Alignment.center.inscribe(
        fittedClosed.destination,
        target,
      );
      return _FlightGeometry(
        bounds: bounds,
        from: from,
        closed: closed,
        target: target,
      );
    }

    final FittedSizes fitted = applyBoxFit(
      style.coverFit,
      coverSize,
      target.size,
    );
    final Rect landed = Alignment.center.inscribe(fitted.destination, target);
    return _FlightGeometry(
      bounds: bounds,
      from: from,
      closed: landed,
      target: hasOpen ? target : landed,
    );
  }

  bool _resolveSpineOnLeft(BuildContext context) {
    final BookOpenSpineSide? explicit = widget.style.spineSide;
    if (explicit != null) {
      return explicit == BookOpenSpineSide.left;
    }
    final TextDirection dir =
        Directionality.maybeOf(context) ?? TextDirection.ltr;
    return dir == TextDirection.ltr;
  }

  /// Resolves the sheet builder: explicit [BookOpenStyle.sheetBuilder] first,
  /// otherwise an automatic provider registered by a destination reader (e.g.
  /// `TurnablePage` / `TurnablePdf`), otherwise plain [BookOpenStyle.pageColor].
  BookOpenSheetBuilder? _resolveSheetBuilder() {
    return widget.style.sheetBuilder ??
        BookOpenRegistry.findSheetProvider(widget.route);
  }

  Widget _buildCoverFront() => FittedBox(
    fit: BoxFit.fill,
    child: SizedBox.fromSize(size: _coverSize, child: _cover),
  );

  Widget _buildSheetFace(
    BuildContext context,
    int index, {
    required bool isBack,
    required BookOpenSheetBuilder? resolvedBuilder,
  }) {
    if (index == 0 && !isBack) {
      return _buildCoverFront();
    }
    if (resolvedBuilder != null) {
      final Widget built = resolvedBuilder(context, index, isBack);
      return _capturedThemes != null ? _capturedThemes!.wrap(built) : built;
    }
    return ColoredBox(color: widget.style.pageColor);
  }

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion =
        widget.style.respectReduceMotion &&
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final bool spineOnLeft = _resolveSpineOnLeft(context);

    return AnimatedBuilder(
      animation: widget.animation,
      child: RepaintBoundary(
        key: _destBoundaryKey,
        child: SizedBox.expand(key: _destContainerKey, child: widget.child),
      ),
      builder: (context, destChild) {
        final double t = widget.animation.value.clamp(0.0, 1.0);
        final BookOpenStyle style = widget.style;
        final BookOpenPhases phases = style.phases;
        final bool settled = t >= 1.0;

        final _FlightGeometry? flight = reduceMotion || phases.fly == null
            ? null
            : _resolveFlight();

        // Fallback path (no source, off-screen, fly == null, or reduce motion).
        if (flight == null) {
          final double reveal = Curves.easeOut.transform(t);
          final double scale = reduceMotion
              ? 1.0
              : ui.lerpDouble(0.94, 1.0, reveal)!;
          return Stack(
            key: _layerKey,
            fit: StackFit.expand,
            children: [
              _buildBarrier(evaluatePhase(phases.barrier, t)),
              _buildDestinationSlot(
                destChild: destChild!,
                settled: settled,
                opacity: reveal,
                transform: Matrix4.diagonal3Values(scale, scale, 1.0),
                transformAlignment: Alignment.center,
              ),
            ],
          );
        }

        final bool hasOpen = phases.open != null;
        final double fly = evaluatePhase(phases.fly, t);
        final double lift = evaluatePhase(phases.lift, t) * (1.0 - fly);
        final double open = hasOpen ? evaluatePhase(phases.open, t) : 0.0;
        final double zoom = phases.zoom != null
            ? evaluatePhase(phases.zoom, t)
            : 0.0;

        // Simple flyOnly mode (open == null): cross-fade over flying cover.
        if (!hasOpen) {
          final double reveal = phases.reveal == null
              ? (settled ? 1.0 : 0.0)
              : evaluatePhase(phases.reveal, t);
          final Rect currentRect = Rect.lerp(flight.from, flight.closed, fly)!;
          return Stack(
            key: _layerKey,
            fit: StackFit.expand,
            children: [
              _buildBarrier(evaluatePhase(phases.barrier, t)),
              _buildDestinationSlot(
                destChild: destChild!,
                settled: settled,
                opacity: reveal,
                transform: Matrix4.identity(),
              ),
              if (!settled && reveal < 1.0)
                _buildFlyOnlyShuttle(
                  rect: currentRect,
                  lift: lift,
                  fly: fly,
                  reveal: reveal,
                ),
            ],
          );
        }

        final bool isUnfold =
            style.animationStyle == BookOpenAnimationStyle.unfold;

        // Interpolate continuously even when fly, open and zoom overlap.
        final Rect flyRect = Rect.lerp(flight.from, flight.closed, fly)!;
        Rect bookRect = zoom > 0.0
            ? Rect.lerp(flyRect, flight.target, zoom)!
            : flyRect;

        // In Style 2 (flip), nudge the book gently away from the spine while
        // pages fan outward so the open spread stays centered in view.
        if (!isUnfold && open > 0.0 && zoom < 1.0) {
          final double spreadCenterWeight =
              math.sin(math.pi * open.clamp(0.0, 1.0)) * (1.0 - zoom);
          final double maxShift = math.min(
            bookRect.width * 0.22,
            flight.bounds.width * 0.14,
          );
          final double dx =
              (spineOnLeft ? 1.0 : -1.0) * maxShift * spreadCenterWeight;
          bookRect = bookRect.shift(Offset(dx, 0.0));
        }

        final BookOpenSheetBuilder? resolvedSheetBuilder =
            _resolveSheetBuilder();

        if (isUnfold) {
          return _buildUnfoldStack(
            context: context,
            flight: flight,
            bookRect: bookRect,
            destChild: destChild!,
            resolvedSheetBuilder: resolvedSheetBuilder,
            t: t,
            settled: settled,
            lift: lift,
            fly: fly,
            open: open,
            zoom: zoom,
            spineOnLeft: spineOnLeft,
          );
        }

        return _buildFlipStack(
          context: context,
          flight: flight,
          bookRect: bookRect,
          destChild: destChild!,
          resolvedSheetBuilder: resolvedSheetBuilder,
          t: t,
          settled: settled,
          lift: lift,
          fly: fly,
          open: open,
          zoom: zoom,
          spineOnLeft: spineOnLeft,
        );
      },
    );
  }

  /// Style 1 (`BookOpenAnimationStyle.unfold` — flexible bending paper):
  /// The cover swings open outward around the spine, while soft flexible pages
  /// bend, arch, and unroll inward from the spine (`left → right` in LTR)
  /// using a 28-strip 3D paper curve until the live destination lays flat.
  Widget _buildUnfoldStack({
    required BuildContext context,
    required _FlightGeometry flight,
    required Rect bookRect,
    required Widget destChild,
    required BookOpenSheetBuilder? resolvedSheetBuilder,
    required double t,
    required bool settled,
    required double lift,
    required double fly,
    required double open,
    required double zoom,
    required bool spineOnLeft,
  }) {
    final BookOpenStyle style = widget.style;
    final int previewLayers = style.riffleCount;
    final int totalUnfoldLayers = previewLayers + 1;

    final double destUnfold = settled
        ? 1.0
        : (open <= 0.0
              ? 0.0
              : computeUnfoldLayerProgress(
                  index: previewLayers,
                  totalLayers: totalUnfoldLayers,
                  openProgress: open,
                ));

    final bool hasDestSnapshot = _destSnapshot != null;
    final bool useCurvedDest =
        !settled && hasDestSnapshot && destUnfold > 0.002 && destUnfold < 0.998;

    // Show the live destination:
    // - at full 1.0 when settled or once the curved destination has finished unrolling
    // - at an invisible 0.004 for 1 frame while capturing its RepaintBoundary snapshot
    // - in live fallback mode when no snapshot is available yet
    final double destOpacity;
    if (settled || (hasDestSnapshot && destUnfold >= 0.998)) {
      destOpacity = 1.0;
    } else if (_needsCapture && !hasDestSnapshot) {
      destOpacity = 0.004;
    } else if (hasDestSnapshot) {
      destOpacity = 0.0;
    } else {
      destOpacity = destUnfold <= 0.002
          ? 0.0
          : (destUnfold / 0.08).clamp(0.0, 1.0);
    }

    final Matrix4 destMatrix;
    final CustomClipper<Path>? destClipper;
    final Clip destClipBehavior;

    if (settled) {
      destMatrix = Matrix4.identity();
      destClipper = null;
      destClipBehavior = Clip.none;
    } else if (_needsCapture && !hasDestSnapshot) {
      // Keep identity while capturing the crisp untransformed destination image.
      destMatrix = Matrix4.identity();
      destClipper = null;
      destClipBehavior = Clip.none;
    } else {
      destMatrix = _computeDestinationMatrix(flight.target, bookRect);
      final double outerClipT = const Interval(
        0.84,
        1.0,
        curve: Curves.easeOut,
      ).transform(t);
      final Rect clipBounds = Rect.lerp(bookRect, flight.bounds, outerClipT)!;
      destClipper = _FixedRectPathClipper(
        clipBounds,
        radius: style.bookCornerRadius * (1.0 - outerClipT),
      );
      destClipBehavior = Clip.antiAlias;
    }

    // Normalized crop of flight.target inside flight.bounds so the curved
    // destination snapshot renders strictly the book page (never outer chrome).
    final Rect destCrop = Rect.fromLTWH(
      flight.bounds.width > 0 ? flight.target.left / flight.bounds.width : 0.0,
      flight.bounds.height > 0 ? flight.target.top / flight.bounds.height : 0.0,
      flight.bounds.width > 0 ? flight.target.width / flight.bounds.width : 1.0,
      flight.bounds.height > 0
          ? flight.target.height / flight.bounds.height
          : 1.0,
    );

    // Cover opens swiftly at the start of `open` so it clears past 90° before
    // the flexible pages begin unrolling (matching F38–F44 of the GIF).
    final double coverLocal = (open / 0.28).clamp(0.0, 1.0);
    final double coverAngle =
        Curves.easeInOutCubic.transform(coverLocal) *
        math.min(style.openAngle, 145.0);
    final double coverOpacity = coverAngle <= 98.0
        ? 1.0
        : (1.0 - (coverAngle - 98.0) / 47.0).clamp(0.0, 1.0);

    final double liftFactor = 1.0 + (style.liftScale - 1.0) * lift;

    Widget buildUnfoldingPreview(int i) {
      final int sheetIndex = previewLayers - i;
      final double progress = computeUnfoldLayerProgress(
        index: i,
        totalLayers: totalUnfoldLayers,
        openProgress: open,
      );
      if (progress <= 0.002) return const SizedBox.shrink();
      final ui.Image? snap = _previewSnapshots[sheetIndex];
      if (snap != null) {
        return BookOpenCurvedPaper(
          image: snap,
          progress: progress,
          spineOnLeft: spineOnLeft,
          perspective: style.perspective,
          pageColor: style.pageColor,
        );
      }
      return BookOpenLiveCurvedFallback(
        progress: progress,
        spineOnLeft: spineOnLeft,
        perspective: style.perspective,
        pageColor: style.pageColor,
        child: _buildSheetFace(
          context,
          sheetIndex,
          isBack: false,
          resolvedBuilder: resolvedSheetBuilder,
        ),
      );
    }

    return Stack(
      key: _layerKey,
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        _buildBarrier(evaluatePhase(style.phases.barrier, t)),
        // Invisible 1-frame staging layer used only while capturing preview
        // page snapshots during Lift + Fly; unmounted immediately after.
        if (!settled && _needsCapture && previewLayers > 0)
          Positioned.fromRect(
            rect: flight.target,
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.004,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      for (int idx = 1; idx <= previewLayers; idx++)
                        if (!_previewSnapshots.containsKey(idx))
                          RepaintBoundary(
                            key: _previewKeyFor(idx),
                            child: _buildSheetFace(
                              context,
                              idx,
                              isBack: false,
                              resolvedBuilder: resolvedSheetBuilder,
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (!settled)
          _buildBookBaseAndStack(
            context: context,
            bookRect: bookRect,
            lift: lift,
            fly: fly,
            open: open,
            zoom: zoom,
            spineOnLeft: spineOnLeft,
          ),
        // Base interior page + staggered 28-strip flexible bending preview pages.
        if (!settled && open > 0.0)
          Positioned.fromRect(
            rect: bookRect,
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: Transform.scale(
                  scale: liftFactor,
                  child: Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      // Flat interior page lying directly beneath the opening
                      // cover so no dark gap shows behind the cover at F40.
                      // Clipped to the book's corners so it never pokes out
                      // as a square behind a rounded cover.
                      ClipRRect(
                        borderRadius: BorderRadius.circular(
                          style.bookCornerRadius,
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _buildSheetFace(
                              context,
                              math.max(1, previewLayers),
                              isBack: false,
                              resolvedBuilder: resolvedSheetBuilder,
                            ),
                            if (coverAngle > 2.0 && coverAngle < 105.0)
                              BookOpenCastShadow(
                                strength: math.sin(
                                  coverAngle * math.pi / 180.0,
                                ),
                                spread: ui.lerpDouble(
                                  0.62,
                                  0.20,
                                  (coverAngle / 105.0).clamp(0.0, 1.0),
                                )!,
                                spineOnLeft: spineOnLeft,
                              ),
                          ],
                        ),
                      ),
                      for (int i = 0; i < previewLayers; i++)
                        buildUnfoldingPreview(i),
                    ],
                  ),
                ),
              ),
            ),
          ),
        // Live destination widget (always keeps the same keyed slot & tree
        // structure so its State and SemanticsNodes are never unmounted or
        // reparented; hands off pixel-perfect at settled).
        _buildDestinationSlot(
          destChild: destChild,
          settled: settled,
          opacity: destOpacity,
          transform: destMatrix,
          clipper: destClipper,
          clipBehavior: destClipBehavior,
        ),
        // 28-strip flexible 3D curved-paper layer for the final destination
        // sheet itself (Chapter 1) bending & unrolling smoothly onto the book!
        if (useCurvedDest)
          Positioned.fromRect(
            rect: bookRect,
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: BookOpenCurvedPaper(
                  image: _destSnapshot!,
                  sourceCrop: destCrop,
                  progress: destUnfold,
                  spineOnLeft: spineOnLeft,
                  perspective: style.perspective,
                  pageColor: style.pageColor,
                ),
              ),
            ),
          ),
        // Front cover: flies in closed, then swings open outward around spine.
        if (!settled && coverOpacity > 0.001)
          Positioned.fromRect(
            rect: bookRect,
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: Transform.scale(
                  scale: liftFactor,
                  child: BookOpenSheet(
                    angleDegrees: coverAngle,
                    spineOnLeft: spineOnLeft,
                    perspective: style.perspective,
                    isCover: true,
                    opacity: coverOpacity,
                    cornerRadius: style.bookCornerRadius,
                    front: _buildCoverFront(),
                    back: _buildSheetFace(
                      context,
                      0,
                      isBack: true,
                      resolvedBuilder: resolvedSheetBuilder,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Style 2 (`BookOpenAnimationStyle.flip`):
  /// The cover and riffling pages all swing outward in 3D around the spine
  /// while the book opens as a spread and zooms into the destination.
  Widget _buildFlipStack({
    required BuildContext context,
    required _FlightGeometry flight,
    required Rect bookRect,
    required Widget destChild,
    required BookOpenSheetBuilder? resolvedSheetBuilder,
    required double t,
    required bool settled,
    required double lift,
    required double fly,
    required double open,
    required double zoom,
    required bool spineOnLeft,
  }) {
    final BookOpenStyle style = widget.style;
    final double destOpacity = settled || open > 0.0 ? 1.0 : 0.0;

    final Matrix4 destMatrix;
    final CustomClipper<Path>? destClipper;
    final Clip destClipBehavior;

    if (settled) {
      destMatrix = Matrix4.identity();
      destClipper = null;
      destClipBehavior = Clip.none;
    } else {
      destMatrix = _computeDestinationMatrix(flight.target, bookRect);
      final double outerClipT = const Interval(
        0.78,
        1.0,
        curve: Curves.easeOut,
      ).transform(t);
      final Rect clipRect = Rect.lerp(bookRect, flight.bounds, outerClipT)!;
      destClipper = _FixedRectPathClipper(
        clipRect,
        radius: style.bookCornerRadius * (1.0 - outerClipT),
      );
      destClipBehavior = Clip.antiAlias;
    }

    return Stack(
      key: _layerKey,
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        _buildBarrier(evaluatePhase(style.phases.barrier, t)),
        if (!settled)
          _buildBookBaseAndStack(
            context: context,
            bookRect: bookRect,
            lift: lift,
            fly: fly,
            open: open,
            zoom: zoom,
            spineOnLeft: spineOnLeft,
          ),
        _buildDestinationSlot(
          destChild: destChild,
          settled: settled,
          opacity: destOpacity,
          transform: destMatrix,
          clipper: destClipper,
          clipBehavior: destClipBehavior,
        ),
        if (!settled)
          _buildFlippingSheets(
            context: context,
            bookRect: bookRect,
            resolvedSheetBuilder: resolvedSheetBuilder,
            t: t,
            lift: lift,
            open: open,
            zoom: zoom,
            spineOnLeft: spineOnLeft,
          ),
      ],
    );
  }

  Widget _buildDestinationSlot({
    required Widget destChild,
    required bool settled,
    required double opacity,
    required Matrix4 transform,
    AlignmentGeometry transformAlignment = Alignment.topLeft,
    CustomClipper<Path>? clipper,
    Clip clipBehavior = Clip.none,
  }) {
    return IgnorePointer(
      key: _destSlotKey,
      ignoring: !settled,
      child: Opacity(
        opacity: opacity,
        // Keep destination semantics attached while the route animates so
        // OverlayPortal descendants (such as Tooltips on close/back buttons)
        // never lose their traversalParent while dismissing, which causes
        // Windows ui::AXTree "will not be in the tree" errors.
        alwaysIncludeSemantics: true,
        child: ClipPath(
          clipper: clipper,
          clipBehavior: clipBehavior,
          child: Transform(
            alignment: transformAlignment,
            transform: transform,
            child: destChild,
          ),
        ),
      ),
    );
  }

  Matrix4 _computeDestinationMatrix(Rect target, Rect bookRect) {
    final double sx = target.width > 0 ? bookRect.width / target.width : 1.0;
    final double sy = target.height > 0 ? bookRect.height / target.height : 1.0;
    final double tx = bookRect.left - target.left * sx;
    final double ty = bookRect.top - target.top * sy;
    return Matrix4.identity()
      ..translateByDouble(tx, ty, 0.0, 1.0)
      ..scaleByDouble(sx, sy, 1.0, 1.0);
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
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: barrier,
      );
    }
    return ExcludeSemantics(child: IgnorePointer(child: barrier));
  }

  /// Renders the drop shadow and 3D stacked-paper edge thickness behind the
  /// book while flying, closed, and opening.
  Widget _buildBookBaseAndStack({
    required BuildContext context,
    required Rect bookRect,
    required double lift,
    required double fly,
    required double open,
    required double zoom,
    required bool spineOnLeft,
  }) {
    final BookOpenStyle style = widget.style;
    final double liftFactor = 1.0 + (style.liftScale - 1.0) * lift;
    final double shadowStrength =
        (math.max(lift, math.max(math.sin(math.pi * fly), fly * 0.85)) *
                (1.0 - zoom * 0.85))
            .clamp(0.0, 1.0);
    final Color? shadowColor = style.shadowColor;

    final double stackArrival = ((fly - 0.35) / 0.65).clamp(0.0, 1.0);
    final double stackThickness =
        stackArrival * (1.0 - open * 0.65) * (1.0 - zoom);

    final Widget pageStack = style.pageStackBuilder != null
        ? style.pageStackBuilder!(context, stackThickness, spineOnLeft)
        : DefaultPageStack(
            depth: style.pageStackDepth,
            pageColor: style.pageColor,
            spineOnLeft: spineOnLeft,
            progress: stackThickness,
            borderRadius: style.bookCornerRadius,
          );

    return Positioned.fromRect(
      rect: bookRect,
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: Transform.scale(
            scale: liftFactor,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(style.bookCornerRadius),
                boxShadow: shadowColor == null || shadowStrength <= 0.005
                    ? null
                    : [
                        BoxShadow(
                          color: shadowColor.withValues(
                            alpha: shadowColor.a * shadowStrength,
                          ),
                          blurRadius: style.shadowBlur * shadowStrength,
                          spreadRadius: 2.0 * shadowStrength,
                          offset: Offset(
                            0,
                            style.shadowBlur * 0.38 * shadowStrength,
                          ),
                        ),
                      ],
              ),
              child: pageStack,
            ),
          ),
        ),
      ),
    );
  }

  /// Renders the 3D turning cover and staggered riffled pages for Style 2
  /// (`BookOpenAnimationStyle.flip`).
  Widget _buildFlippingSheets({
    required BuildContext context,
    required Rect bookRect,
    required BookOpenSheetBuilder? resolvedSheetBuilder,
    required double t,
    required double lift,
    required double open,
    required double zoom,
    required bool spineOnLeft,
  }) {
    final BookOpenStyle style = widget.style;
    final double liftFactor = 1.0 + (style.liftScale - 1.0) * lift;
    final int totalSheets = open > 0.0 ? 1 + style.riffleCount : 1;

    final List<double> angles = List<double>.generate(totalSheets, (i) {
      if (open <= 0.0) return 0.0;
      final double progress = computeSheetTurnProgress(
        index: i,
        totalSheets: totalSheets,
        openProgress: open,
      );
      return progress * style.openAngle;
    }, growable: false);

    double maxCastStrength = 0.0;
    double maxCastSpread = 0.0;
    for (int i = 0; i < totalSheets; i++) {
      final double a = angles[i];
      if (a > 2.0 && a < 145.0) {
        final double rad = a * math.pi / 180.0;
        final double s = math.sin(rad);
        final double weight = a <= 90.0 ? s : s * 0.75;
        if (weight > maxCastStrength) {
          maxCastStrength = weight;
          maxCastSpread = ui.lerpDouble(
            0.65,
            0.22,
            (a / 145.0).clamp(0.0, 1.0),
          )!;
        }
      }
    }

    final List<int> leftIndices = <int>[];
    final List<int> rightIndices = <int>[];
    for (int i = 0; i < totalSheets; i++) {
      if (angles[i] > 90.0) {
        leftIndices.add(i);
      } else {
        rightIndices.add(i);
      }
    }

    final double tailFade =
        1.0 - const Interval(0.88, 1.0, curve: Curves.easeOut).transform(t);

    Widget buildOneSheet(int i) {
      final double angle = angles[i];
      double opacity = 1.0;
      if (angle > 152.0) {
        final double edgeFade = (1.0 - (angle - 152.0) / 28.0).clamp(0.0, 1.0);
        opacity = edgeFade;
      }
      if (angle > 90.0) {
        opacity *= tailFade;
      }
      return BookOpenSheet(
        angleDegrees: angle,
        spineOnLeft: spineOnLeft,
        perspective: style.perspective,
        isCover: i == 0,
        opacity: opacity,
        cornerRadius: style.bookCornerRadius,
        front: _buildSheetFace(
          context,
          i,
          isBack: false,
          resolvedBuilder: resolvedSheetBuilder,
        ),
        back: _buildSheetFace(
          context,
          i,
          isBack: true,
          resolvedBuilder: resolvedSheetBuilder,
        ),
      );
    }

    return Positioned.fromRect(
      rect: bookRect,
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: Transform.scale(
            scale: liftFactor,
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                if (maxCastStrength > 0.005)
                  BookOpenCastShadow(
                    strength: maxCastStrength * (1.0 - zoom * 0.25),
                    spread: maxCastSpread,
                    spineOnLeft: spineOnLeft,
                  ),
                for (final int i in leftIndices) buildOneSheet(i),
                for (int k = rightIndices.length - 1; k >= 0; k--)
                  buildOneSheet(rightIndices[k]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFlyOnlyShuttle({
    required Rect rect,
    required double lift,
    required double fly,
    required double reveal,
  }) {
    final BookOpenStyle style = widget.style;
    final double scale = 1.0 + (style.liftScale - 1.0) * lift;
    final double shadow =
        math.max(lift, math.sin(math.pi * fly)) * (1.0 - reveal);
    final Color? shadowColor = style.shadowColor;

    return Positioned.fromRect(
      rect: rect,
      child: ExcludeSemantics(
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
                child: _buildCoverFront(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FixedRectPathClipper extends CustomClipper<Path> {
  const _FixedRectPathClipper(this.rect, {this.radius = 0.0});

  final Rect rect;

  /// Corner radius, matching the book's corners while it is closed.
  final double radius;

  @override
  Path getClip(Size size) => radius <= 0.0
      ? (Path()..addRect(rect))
      : (Path()
          ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius))));

  @override
  bool shouldReclip(_FixedRectPathClipper oldClipper) =>
      oldClipper.rect != rect || oldClipper.radius != radius;
}
