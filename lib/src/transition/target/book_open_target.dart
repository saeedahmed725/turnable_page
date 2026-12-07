import 'package:flutter/widgets.dart';

import '../core/book_open_registry.dart';

/// Marks where the cover with the same [tag] lands inside the destination
/// route.
///
/// Wrap the part of the destination that the cover should become, for
/// example the book or the hero image. Without a target, the cover lands on
/// the whole route area.
class BookOpenTarget extends StatefulWidget {
  /// Creates a target for [tag].
  const BookOpenTarget({super.key, required this.tag, required this.child});

  /// Must match the tag of the [BookOpenSource] and the route.
  final Object tag;

  /// The destination content.
  final Widget child;

  @override
  State<BookOpenTarget> createState() => _BookOpenTargetState();
}

class _BookOpenTargetState extends State<BookOpenTarget>
    with BookOpenEndpoint<BookOpenTarget> {
  @override
  Object get tag => widget.tag;

  @override
  void initState() {
    super.initState();
    BookOpenRegistry.addTarget(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    updateRoute();
  }

  @override
  void didUpdateWidget(BookOpenTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tag != widget.tag) {
      BookOpenRegistry.removeTarget(oldWidget.tag, this);
      BookOpenRegistry.addTarget(this);
    }
  }

  @override
  void dispose() {
    BookOpenRegistry.removeTarget(widget.tag, this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
