import 'package:flutter/widgets.dart';

import '../core/book_open_transition_layer.dart';
import '../style/book_open_style.dart';

/// A route that opens its page with a book-open transition.
///
/// The [BookOpenSource] with the same [tag] lifts, flies to the route's
/// [BookOpenTarget] (or to the whole route area when there is none) and hands
/// off to the page built by [builder]. Popping plays it in reverse.
///
/// When no source is found, or the source is off-screen, the page fades and
/// scales in instead.
///
/// ```dart
/// Navigator.of(context).push(
///   BookOpenRoute(
///     tag: item.id,
///     builder: (context) => DetailsScreen(item),
///   ),
/// );
/// ```
///
/// The route is not opaque: the previous screen stays visible, dimmed and
/// blurred, behind the page.
class BookOpenRoute<T> extends PageRoute<T> {
  /// Creates a book-open route.
  BookOpenRoute({
    required this.tag,
    required this.builder,
    this.style = const BookOpenStyle(),
    this.maintainState = true,
    super.settings,
    super.fullscreenDialog,
    super.allowSnapshotting,
  });

  /// Tag shared with the [BookOpenSource] and optional [BookOpenTarget].
  final Object tag;

  /// Builds the destination page.
  final WidgetBuilder builder;

  /// Visual and timing configuration.
  final BookOpenStyle style;

  @override
  final bool maintainState;

  @override
  bool get opaque => false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => style.duration;

  @override
  Duration get reverseTransitionDuration => style.effectiveReverseDuration;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return builder(context);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return BookOpenTransitionLayer(
      tag: tag,
      route: this,
      animation: animation,
      style: style,
      child: child,
    );
  }
}
