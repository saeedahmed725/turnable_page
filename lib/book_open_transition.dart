/// A generic "cover → open book" route transition.
///
/// Mark any widget as a source with [BookOpenSource], optionally mark where it
/// should land with [BookOpenTarget], and push a [BookOpenRoute] with the same
/// tag. The cover lifts, flies to the center, opens in 3D with riffling pages,
/// and zooms seamlessly into the destination.
///
/// This library does not depend on the page-flip reader; import it on its own
/// when only the transition is needed:
///
/// ```dart
/// import 'package:turnable_page/book_open_transition.dart';
/// ```
library;

export 'src/transition/core/book_open_phases.dart';
export 'src/transition/integration/book_open_sheet_provider.dart';
export 'src/transition/route/book_open_route.dart';
export 'src/transition/source/book_open_source.dart' show BookOpenSource;
export 'src/transition/style/book_open_style.dart';
export 'src/transition/style/default_page_stack.dart';
export 'src/transition/target/book_open_target.dart';
