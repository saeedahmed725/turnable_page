import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../style/book_open_style.dart';

/// A widget state that can be found by tag and measured on screen.
///
/// Internal to the transition; implemented by the source and target states.
mixin BookOpenEndpoint<T extends StatefulWidget> on State<T> {
  /// The tag this endpoint is registered under.
  Object get tag;

  ModalRoute<Object?>? _route;

  /// The route this endpoint lives in, cached from the last dependency change.
  ModalRoute<Object?>? get route => _route;

  /// Must be called from [State.didChangeDependencies].
  void updateRoute() {
    _route = ModalRoute.of(context);
  }

  /// The endpoint's rect in global coordinates, or `null` when it is not
  /// laid out or not attached.
  Rect? get globalRect {
    if (!mounted) return null;
    final RenderObject? object = context.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize) {
      return null;
    }
    return MatrixUtils.transformRect(
      object.getTransformTo(null),
      Offset.zero & object.size,
    );
  }

  /// The endpoint's layout size, ignoring transforms, or `null` when it is
  /// not laid out.
  Size? get layoutSize {
    if (!mounted) return null;
    final RenderObject? object = context.findRenderObject();
    if (object is! RenderBox || !object.hasSize) return null;
    return object.size;
  }
}

/// Tracks mounted sources and targets by tag.
///
/// Internal: not exported from the public library.
class BookOpenRegistry {
  BookOpenRegistry._();

  static final Map<Object, List<BookOpenEndpoint>> _sources = {};
  static final Map<Object, List<BookOpenEndpoint>> _targets = {};
  static final Map<Route<Object?>, List<BookOpenSheetBuilder>> _sheetProviders =
      {};

  /// Registers a sheet content provider bound to [route].
  ///
  /// Used by destination reader widgets (such as `TurnablePage` via
  /// `BookOpenSheetProvider`) to supply real book pages automatically when
  /// [BookOpenStyle.sheetBuilder] is not explicitly specified.
  static void addSheetProvider(
    Route<Object?> route,
    BookOpenSheetBuilder provider,
  ) {
    final List<BookOpenSheetBuilder> list = _sheetProviders.putIfAbsent(
      route,
      () => [],
    );
    if (!list.contains(provider)) list.add(provider);
  }

  /// Unregisters a previously registered sheet content provider.
  static void removeSheetProvider(
    Route<Object?> route,
    BookOpenSheetBuilder provider,
  ) {
    final List<BookOpenSheetBuilder>? list = _sheetProviders[route];
    if (list == null) return;
    list.remove(provider);
    if (list.isEmpty) _sheetProviders.remove(route);
  }

  /// Returns the most recently registered sheet provider for [route], or `null`.
  static BookOpenSheetBuilder? findSheetProvider(Route<Object?> route) {
    final List<BookOpenSheetBuilder>? list = _sheetProviders[route];
    if (list == null || list.isEmpty) return null;
    return list.last;
  }

  /// Registers a source endpoint.
  static void addSource(BookOpenEndpoint endpoint) =>
      _add(_sources, endpoint.tag, endpoint);

  /// Unregisters a source endpoint.
  static void removeSource(Object tag, BookOpenEndpoint endpoint) =>
      _remove(_sources, tag, endpoint);

  /// Registers a target endpoint.
  static void addTarget(BookOpenEndpoint endpoint) =>
      _add(_targets, endpoint.tag, endpoint);

  /// Unregisters a target endpoint.
  static void removeTarget(Object tag, BookOpenEndpoint endpoint) =>
      _remove(_targets, tag, endpoint);

  /// Finds the source for [tag] that lives outside [route].
  ///
  /// Sources in inactive routes, or that are not laid out, are skipped. When
  /// several match, the most recently registered one wins.
  static BookOpenEndpoint? findSource(Object tag, Route<Object?> route) {
    final List<BookOpenEndpoint>? list = _sources[tag];
    if (list == null) return null;
    for (final BookOpenEndpoint endpoint in list.reversed) {
      final ModalRoute<Object?>? owner = endpoint.route;
      if (!endpoint.mounted || identical(owner, route)) continue;
      if (owner != null && !owner.isActive) continue;
      if (endpoint.globalRect == null) continue;
      return endpoint;
    }
    return null;
  }

  /// Finds the target for [tag] that lives inside [route].
  static BookOpenEndpoint? findTarget(Object tag, Route<Object?> route) {
    final List<BookOpenEndpoint>? list = _targets[tag];
    if (list == null) return null;
    for (final BookOpenEndpoint endpoint in list.reversed) {
      if (endpoint.mounted && identical(endpoint.route, route)) {
        return endpoint;
      }
    }
    return null;
  }

  static void _add(
    Map<Object, List<BookOpenEndpoint>> map,
    Object tag,
    BookOpenEndpoint endpoint,
  ) {
    final List<BookOpenEndpoint> list = map.putIfAbsent(tag, () => []);
    if (!list.contains(endpoint)) list.add(endpoint);
  }

  static void _remove(
    Map<Object, List<BookOpenEndpoint>> map,
    Object tag,
    BookOpenEndpoint endpoint,
  ) {
    final List<BookOpenEndpoint>? list = map[tag];
    if (list == null) return;
    list.remove(endpoint);
    if (list.isEmpty) map.remove(tag);
  }
}

/// Runs [callback] now, or after the current frame when called during a
/// build, layout or paint.
void runOutsideBuild(VoidCallback callback) {
  final SchedulerPhase phase = SchedulerBinding.instance.schedulerPhase;
  if (phase == SchedulerPhase.persistentCallbacks ||
      phase == SchedulerPhase.midFrameMicrotasks) {
    SchedulerBinding.instance.addPostFrameCallback((_) => callback());
  } else {
    callback();
  }
}
