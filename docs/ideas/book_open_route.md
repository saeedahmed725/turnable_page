# Idea: Book Open Transition — a generic "cover → open book" route

> Reference: [book_open_reference.gif](book_open_reference.gif) — broken down frame by frame in [book_open_frames.png](book_open_frames.png)

## Summary

A production-ready Flutter transition, usable by **any** developer in **any** app: a source widget (a "cover") **flies** from wherever it is to the center of the screen, **opens** in 3D around its spine, and the camera **zooms** into the content behind it until that content fills the screen. Popping plays it in reverse.

The reference GIF shows a book app, but nothing in the package is tied to books, images, `TurnablePage`, or any routing package. The cover can be any widget, the destination can be any widget, and the transition works with any navigation setup.

---

## Design principles (non-negotiable)

1. **Any widget in, any widget out.** The cover is a `Widget`, never an image URL or `ImageProvider`. The destination is a `WidgetBuilder`, never a specific reader widget.
2. **Ships inside `turnable_page`, but stays independent of it.** It is part of the same package (no separate package), yet the transition code never imports `TurnablePage` or any of its internals. It works with any destination widget; `TurnablePage` integrates with it only through a small public interface, like any third-party widget would.
3. **Router-agnostic.** Works with plain `Navigator.push`, Navigator 2.0 `Page`s, `go_router`, `auto_route`, `beamer`, nested navigators, and without any route at all (in-place overlay).
4. **Every visual is overridable.** Each part has a sensible default and a builder to replace it: cover back side, page stack, barrier, shadow, curves, timing.
5. **No new dependencies.** The transition code uses the Flutter SDK only and adds nothing to `pubspec.yaml`.
6. **Platform-correct.** RTL (spine on the right), Android/iOS/web/desktop, iOS back-swipe gesture, accessibility "reduce motion", any screen size and orientation.
7. **Safe fallbacks.** If the source is gone (scrolled away, rebuilt, deep link with no source), the transition degrades gracefully instead of throwing.

---

## The animation (timeline)

From the GIF (129 frames, ~5.6 s for the whole loop). Default total duration: ~1400 ms, split into phases by `Interval`s.

| # | Phase | What happens | Default share |
|---|---|---|---|
| 1 | **Lift** | Source scales `1.0 → 1.05`, shadow grows, background starts dimming + blurring | 0.00 – 0.10 |
| 2 | **Fly** | Source rect → target "closed" rect (center), `easeOutCubic` | 0.10 – 0.35 |
| 3 | **Open** | Cover rotates `rotateY 0 → openAngle` around the spine with perspective; page stack appears behind it; top pages fan out with a slight stagger | 0.35 – 0.70 |
| 4 | **Zoom** | Opened content scales up to the final destination rect; barrier fades out | 0.70 – 1.00 |
| 5 | **Handoff** | The flying shuttle is removed and the real destination is shown in exactly the same rect — no jump | at 1.00 |
| ↩ | **Reverse** | Pop plays 4 → 1 backwards; content closes and flies back to its source | — |

Every phase can be disabled (e.g. no Lift, or Fly + Zoom without Open for a simple "card expand").

---

## Public API

### 1. Mark the source — `BookOpenSource`

Works like `Hero`: a tag links the source to the destination. It does **not** handle taps — the developer keeps full control over gestures.

```dart
BookOpenSource(
  tag: item.id,              // any Object
  child: anyWidget,          // image, card, gradient, Lottie, video thumbnail...
)
```

### 2. Mark the destination — `BookOpenTarget` (optional)

The destination tells the transition where its final rect is. Without it, the final rect is the full route area.

```dart
BookOpenTarget(
  tag: item.id,
  child: anyReaderWidget,    // TurnablePage, PageView, PDF viewer, plain Scaffold...
)
```

### 3. Navigate — pick whatever routing you use

```dart
// Navigator 1.0
Navigator.of(context).push(
  BookOpenRoute(
    tag: item.id,
    builder: (context) => ReaderScreen(item),
  ),
);

// Navigator 2.0 / go_router / auto_route — a Page
GoRoute(
  path: '/book/:id',
  pageBuilder: (context, state) => BookOpenPage(
    key: state.pageKey,
    tag: state.pathParameters['id']!,
    child: ReaderScreen(...),
  ),
);

// Any router that takes a transitionsBuilder (CustomTransitionPage, etc.)
CustomTransitionPage(
  child: ReaderScreen(...),
  transitionDuration: BookOpenTransition.defaultDuration,
  transitionsBuilder: BookOpenTransition.transitionsBuilder(tag: id),
);

// No route at all — open in place (dialogs, overlays, same-screen expand)
final controller = BookOpenController(vsync: this);
BookOpenOverlay(
  controller: controller,
  tag: item.id,
  builder: (context) => Preview(item),
);
controller.open(); / controller.close();
```

### 4. Customize — `BookOpenStyle`

Passed per route, or app-wide through a `ThemeExtension` (`BookOpenTheme`).

| Option | Default | Description |
|---|---|---|
| `duration` / `reverseDuration` | `1400ms` / same | Total animation time |
| `phases` | `BookOpenPhases.standard` | Intervals for lift / fly / open / zoom; any phase can be `null` to skip it |
| `curves` | per phase | Curve for each phase |
| `spineSide` | from `Directionality` | `left` (LTR) or `right` (RTL) |
| `openAngle` | `-160°` | How far the cover swings open |
| `perspective` | `0.001` | 3D depth |
| `liftScale` | `1.05` | Scale during Lift |
| `barrierColor` | `Colors.black54` | Dim color; `null` for none |
| `barrierBlur` | `8` | Blur sigma; `0` for none |
| `coverBackBuilder` | plain paper color | What the inside of the cover looks like while rotating |
| `pageStackBuilder` | `DefaultPageStack` (CustomPainter) | Page edges behind the cover; `null` hides it |
| `pageStackDepth` | `12` | Number of visible page edges (can be tied to real page count) |
| `shadowBuilder` | soft drop shadow | Shadow under the flying cover |
| `contentPreviewBuilder` | snapshot of destination | What is visible inside the book during Zoom |
| `fallback` | `BookOpenFallback.fadeScale` | Used when the source is missing |
| `respectReduceMotion` | `true` | Uses a simple fade when the OS asks for reduced motion |

### 5. Hooks — `BookOpenCallbacks`

No built-in sounds or haptics in the core package; developers wire their own.

```dart
onPhaseChanged: (BookOpenPhase phase, bool reverse) { ... } // play sound, haptic, analytics
onOpened: () { ... }
onClosed: () { ... }
progress: ValueListenable<double>                         // drive custom UI in sync
```

### 6. Optional integration interface — `BookOpenAware`

For destination widgets that want to react to the handoff (e.g. `turnable_page` riffling to the last-read page, or a video starting playback):

```dart
abstract class BookOpenAware {
  Future<void> prepareForOpen();        // pre-render / pre-load before the transition starts
  void didFinishOpen();                 // handoff completed
  Future<void> prepareForClose();       // snapshot current state before reverse
}
```

`TurnablePage` implements this interface; the transition code (`lib/src/transition/`) never imports anything from the reader side (`lib/src/widgets/`, `flip/`, `render/`, ...). The dependency only goes one way: reader → transition.

---

## Architecture

Lives inside the existing `turnable_page` package:

```
turnable_page/
  lib/
    turnable_page.dart                     // existing exports + re-exports the transition
    book_open_transition.dart              // transition-only entry point:
                                           //   import 'package:turnable_page/book_open_transition.dart';
    src/
      transition/                          // NEW — must not import other lib/src folders
        source/book_open_source.dart       // tag registry, measures source rect, hides source while flying
        target/book_open_target.dart       // reports final rect
        route/book_open_route.dart         // PageRoute (Navigator 1.0)
        route/book_open_page.dart          // Page (Navigator 2.0 / go_router / auto_route)
        route/transitions_builder.dart     // for CustomTransitionPage-style routers
        overlay/book_open_overlay.dart     // in-place mode + BookOpenController
        core/book_open_shuttle.dart        // the flying + opening widget
        core/book_open_phases.dart         // Intervals and curves
        core/rect_resolver.dart            // source/target rect lookup across navigators
        style/book_open_style.dart         // style + ThemeExtension
        style/default_page_stack.dart      // default CustomPainter
        integration/book_open_aware.dart   // optional interface for destinations
      widgets/turnable_page.dart           // existing — implements BookOpenAware
  example/                                 // existing example + new transition demos (see below)
  test/transition/
```

- Developers who only want the transition import `book_open_transition.dart` and never touch the reader.
- Developers using the reader get everything from `turnable_page.dart`.
- A lint/test guards the boundary: no file under `src/transition/` may import from another `src/` folder.

Key decisions:

- **Own rect resolution instead of Flutter `Hero`.** `Hero` cannot express multi-phase 3D opening and gives limited control over timing, so tags are resolved through our own registry (scoped per `Navigator`, supports nested navigators).
- **One animation, many intervals.** The route's `animation` drives everything; reverse is free and the iOS back-swipe gesture can scrub it interactively.
- **Snapshots for smoothness.** Before the transition starts, the destination is laid out off-screen and captured (`RepaintBoundary.toImage`) so the Zoom phase never stutters. If capture is not possible (web/HTML renderer, platform views), fall back to live rendering.
- **Source hidden during flight** (like `Hero`), restored on completion/cancel.

---

## Example app (shows it is generic)

1. **Book store** — the reference design: carousel of covers → `TurnablePage` reader.
2. **Photo album** — grid of `Container`s with gradients → full-screen `PageView`.
3. **Recipe cards** — a `Card` with text only (no image) → recipe details screen.
4. **go_router demo** — same transition with deep links (no source → fallback).
5. **In-place overlay** — tap a card, it opens on top of the same screen.
6. **RTL demo** — Arabic UI, spine on the right.

---

## Creative extras (Phase 2, all optional and generic)

1. **Riffle to page** — via `BookOpenAware`, a destination can animate to a saved position after opening (Continue Reading).
2. **Real thickness** — `pageStackDepth` driven by a value the developer provides (page count, item count).
3. **Long-press peek** — `BookOpenSource(peekOnLongPress: true)` opens the cover partially and closes on release.
4. **Shelf / spine mode** — source shown as a spine; the shuttle rotates it to face the user before opening.
5. **Drag-to-close** — vertical drag on the destination scrubs the reverse animation interactively.
6. **Cover lighting** — optional glare layer driven by drag or device tilt (tilt input supplied by the developer, no sensor dependency in core).

---

## Production checklist

- [ ] No new dependencies added to `pubspec.yaml`
- [ ] `src/transition/` imports nothing from other `src/` folders (boundary test)
- [ ] Null-safe, documented public API (dartdoc on every public member)
- [ ] Works with Navigator 1.0, Navigator 2.0 `Page`, `go_router`, `auto_route`, nested navigators
- [ ] RTL support
- [ ] Reduce-motion support
- [ ] iOS back-swipe gesture supported
- [ ] Source missing / disposed mid-flight handled
- [ ] Rapid push/pop and interrupted animations handled
- [ ] Orientation change and window resize during the transition handled
- [ ] Widget tests for rect resolution, phases, fallback; golden tests for key frames
- [ ] Performance: 60/120 fps on mid-range devices, no rebuild of the source tree per frame
- [ ] Example app covering all modes above
- [ ] README with GIFs, CHANGELOG, pub.dev score 160/160

---

## Implementation plan

1. `lib/src/transition/` skeleton + `book_open_transition.dart` entry point + `BookOpenSource` / `BookOpenTarget` + rect registry.
2. `BookOpenRoute` with **Fly + Fade** only (proves rects, handoff, reverse, fallback).
3. **Open** phase: 3D rotation, `coverBackBuilder`, `DefaultPageStack`.
4. **Zoom** phase + destination snapshot + jump-free handoff.
5. `BookOpenPage` + `transitionsBuilder` (Navigator 2.0 / go_router / auto_route).
6. `BookOpenOverlay` + `BookOpenController` (no-route mode).
7. Style, theme extension, callbacks, RTL, reduce motion.
8. `BookOpenAware` + integration inside `turnable_page`.
9. Tests, example demos, README section, CHANGELOG, release as a new `turnable_page` minor version.

## Decisions

- Feature name / entry point: **`book_open_transition`** (`package:turnable_page/book_open_transition.dart`).
- Ships **inside `turnable_page`** as one package — no separate package.
- Transition code stays generic and independent of the reader (one-way dependency: reader → transition).

## Open questions

- Should the default page stack look like paper (book-specific) or neutral layers, given the package is generic?
