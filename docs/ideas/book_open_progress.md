# Book Open Transition — implementation progress

> Spec: [book_open_route.md](book_open_route.md) · Branch: `feat/book-open-transition` · Status: **step 1–2 done, not committed**

## Done

### Step 1 — skeleton, source, target, registry ✅

| File | What it does |
|---|---|
| `lib/book_open_transition.dart` | Transition-only entry point: `import 'package:turnable_page/book_open_transition.dart';` |
| `lib/turnable_page.dart` | Re-exports the transition, so reader users get it too |
| `lib/src/transition/source/book_open_source.dart` | `BookOpenSource(tag, child)` — marks any widget as the cover. Hidden (keeps its space) while in flight and while the route is open; shown again when the route is fully closed. Hide calls are counted, so nested/overlapping transitions stay balanced. Does not handle gestures. |
| `lib/src/transition/target/book_open_target.dart` | `BookOpenTarget(tag, child)` — marks where the cover lands inside the destination. Optional. |
| `lib/src/transition/core/book_open_registry.dart` | Internal (not exported). Tracks sources/targets by tag. Source lookup skips sources inside the route being opened, in inactive routes, or not laid out; most recently registered wins. Target lookup only matches targets inside the route. Works across nested navigators. |

### Step 2 — `BookOpenRoute` with Lift + Fly + Reveal ✅

| File | What it does |
|---|---|
| `lib/src/transition/route/book_open_route.dart` | `BookOpenRoute<T>(tag, builder, style)` — a `PageRoute` (Navigator 1.0). Not opaque: the previous screen stays visible behind the barrier. |
| `lib/src/transition/core/book_open_transition_layer.dart` | Router-agnostic layer that paints the barrier, the destination and the flying cover from a route + its animation. Will also back `BookOpenPage` and `transitionsBuilder` later. |
| `lib/src/transition/core/book_open_phases.dart` | `BookOpenPhases` — `lift`, `fly`, `reveal`, `barrier` as `Interval`s; any phase can be `null` to skip it. |
| `lib/src/transition/style/book_open_style.dart` | `BookOpenStyle` — `duration`, `reverseDuration`, `phases`, `liftScale`, `barrierColor`, `barrierBlur`, `shadowColor`, `shadowBlur`, `coverFit`, `respectReduceMotion`. Immutable, `copyWith`, `==`. |

Behaviour:

- **Lift** — cover scales to `liftScale` with a growing shadow; undone while flying.
- **Fly** — cover moves from the source rect to the target rect, keeping its aspect ratio (`coverFit`, default `contain`). Without a target it lands centered in the route.
- **Reveal** — destination cross-fades in over the cover; the flying copy is removed at the end.
- **Barrier** — previous screen dims (`barrierColor`) and blurs (`barrierBlur`).
- **Reverse** — on pop the source is looked up again, so the cover returns to where it is *now* (even after scrolling or a rebuild).
- **Fallbacks** — fade + slight scale when there is no source, the source is off-screen, or `fly` is `null`; plain fade when the platform asks for reduced motion.
- The flying cover is rebuilt in the overlay with the source's inherited themes (`InheritedTheme.capture`), so text covers keep their style.

### Tests ✅

`flutter test` → **123/123 passing** (9 new).

| File | Covers |
|---|---|
| `test/transition/book_open_route_test.dart` | flight from source to target and handoff · exact landing rect on the target · landing centered without a target · pop flies back and shows the source · missing source → fade, no errors · reduce motion skips the flight · text/Card as cover · source in a nested navigator, route on the root navigator |
| `test/transition/boundary_test.dart` | Files under `lib/src/transition/` import only `dart:`, `package:flutter/` or each other — never the reader |

### Example ✅

- `example/lib/book_open_demo.dart` — run with `flutter run -t lib/book_open_demo.dart` (from `example/`).
  - "Trending this week": gradient covers → `TurnablePage` reader wrapped in `BookOpenTarget`.
  - "Not a book — any widget works": text cards → a normal screen.
- `.claude/launch.json` — new `book-open-demo` config (Flutter web server on port 8085).
- Verified in the browser: open/close works, no console errors.

## Known issues

- A faint copy of the cover title shows briefly under the cover when the book opens — to investigate.
- `example/analysis_options.yaml` was changed by Flutter tooling (adds build/platform excludes); not part of this work — revert or keep.

## Next

| Step | Status |
|---|---|
| 3. **Open** phase — 3D cover rotation, `coverBackBuilder`, `DefaultPageStack` | ⏳ next |
| 4. **Zoom** phase + destination snapshot + jump-free handoff | ⬜ |
| 5. `BookOpenPage` + `transitionsBuilder` (Navigator 2.0 / go_router / auto_route) | ⬜ |
| 6. `BookOpenOverlay` + `BookOpenController` (no-route mode) | ⬜ |
| 7. Theme extension, callbacks (`onPhaseChanged`, `progress`), RTL spine, iOS back-swipe | ⬜ |
| 8. `BookOpenAware` + integration inside `TurnablePage` | ⬜ |
| 9. Docs, README section, CHANGELOG, release | ⬜ |
