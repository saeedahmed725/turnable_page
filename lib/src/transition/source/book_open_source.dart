import 'package:flutter/widgets.dart';

import '../core/book_open_registry.dart';

/// Marks [child] as the cover that flies when a route with the same [tag]
/// opens.
///
/// [child] can be any widget: an image, a card, a gradient, text. It is
/// rebuilt in the route's overlay during the flight, carrying the source's
/// inherited themes, and the original is hidden (keeping its space) until
/// the route is fully closed again.
///
/// This widget does not handle gestures; push the route from your own
/// `onTap`.
class BookOpenSource extends StatefulWidget {
  /// Creates a source for [tag].
  const BookOpenSource({super.key, required this.tag, required this.child});

  /// Links this source to a route and an optional [BookOpenTarget].
  ///
  /// Any object with value equality works, for example an item id.
  final Object tag;

  /// The cover widget.
  final Widget child;

  @override
  State<BookOpenSource> createState() => BookOpenSourceState();
}

/// State of a [BookOpenSource].
///
/// Exposed so the transition can hide and measure it; not intended for use
/// by applications.
class BookOpenSourceState extends State<BookOpenSource>
    with BookOpenEndpoint<BookOpenSource> {
  int _hideCount = 0;

  @override
  Object get tag => widget.tag;

  /// Whether the cover is currently hidden because it is in flight.
  bool get isHidden => _hideCount > 0;

  /// Hides the cover. Calls are counted; each must be balanced by [show].
  void hide() {
    _hideCount++;
    if (_hideCount == 1) _rebuild();
  }

  /// Reverses one call to [hide].
  void show() {
    if (_hideCount == 0) return;
    _hideCount--;
    if (_hideCount == 0) _rebuild();
  }

  void _rebuild() {
    runOutsideBuild(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    BookOpenRegistry.addSource(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    updateRoute();
  }

  @override
  void didUpdateWidget(BookOpenSource oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tag != widget.tag) {
      BookOpenRegistry.removeSource(oldWidget.tag, this);
      BookOpenRegistry.addSource(this);
    }
  }

  @override
  void dispose() {
    BookOpenRegistry.removeSource(widget.tag, this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Visibility(
      visible: !isHidden,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: widget.child,
    );
  }
}
