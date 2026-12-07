import 'package:flutter/widgets.dart';

import '../core/book_open_registry.dart';
import '../style/book_open_style.dart';

/// Supplies real page widgets from a destination reader (such as
/// `TurnablePage` or `TurnablePdf`) to an enclosing [BookOpenRoute] transition
/// automatically.
///
/// When a [BookOpenStyle.sheetBuilder] is not provided explicitly on the route,
/// the transition looks up the nearest [BookOpenSheetProvider] registered in
/// the destination route and uses it to render the riffling / unfolding pages
/// without requiring the developer to duplicate their page builder.
class BookOpenSheetProvider extends StatefulWidget {
  /// Creates a sheet provider for the enclosing route.
  const BookOpenSheetProvider({
    super.key,
    required this.sheetBuilder,
    required this.child,
  });

  /// Builds sheet faces for the transition (`index == 0` is the cover's back,
  /// `index >= 1` are the turning/unfolding pages).
  final BookOpenSheetBuilder sheetBuilder;

  /// The reader or destination subtree.
  final Widget child;

  @override
  State<BookOpenSheetProvider> createState() => _BookOpenSheetProviderState();
}

class _BookOpenSheetProviderState extends State<BookOpenSheetProvider> {
  ModalRoute<Object?>? _route;

  Widget _delegate(BuildContext context, int index, bool isBack) =>
      widget.sheetBuilder(context, index, isBack);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ModalRoute<Object?>? nextRoute = ModalRoute.of(context);
    if (!identical(nextRoute, _route)) {
      if (_route != null) {
        BookOpenRegistry.removeSheetProvider(_route!, _delegate);
      }
      _route = nextRoute;
      if (_route != null) {
        BookOpenRegistry.addSheetProvider(_route!, _delegate);
      }
    }
  }

  @override
  void dispose() {
    if (_route != null) {
      BookOpenRegistry.removeSheetProvider(_route!, _delegate);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
