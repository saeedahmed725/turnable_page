part of 'turnable_pdf.dart';

/// One occurrence of the search query in the document.
///
/// See [TurnablePdfController.search].
@immutable
class PdfSearchMatch {
  const PdfSearchMatch({
    required this.pageIndex,
    required this.start,
    required this.end,
    required this.text,
    required this.rects,
  });

  /// Page of the match (0-based, like [PageFlipController.currentPageIndex]).
  final int pageIndex;

  /// 1-based page number, as PDF readers show it.
  int get pageNumber => pageIndex + 1;

  /// Start of the match in the page text (inclusive).
  final int start;

  /// End of the match in the page text (exclusive).
  final int end;

  /// The matched text.
  final String text;

  /// The boxes covering the match, one per line, in PDF points with the
  /// origin at the top-left corner of the page.
  final List<Rect> rects;

  @override
  String toString() => 'PdfSearchMatch(page: $pageNumber, "$text")';
}

/// Controller for [TurnablePdf]: everything a [PageFlipController] does
/// (turning, jumping, auto-play, zoom) plus what a PDF reader needs —
/// text search with highlighted matches, jumping between matches, the
/// outline (table of contents), and going to PDF destinations.
///
/// Pass it as the `controller` of [TurnablePdf.asset], [TurnablePdf.network]
/// or [TurnablePdf.file]. It is a [ChangeNotifier]: listeners are told when
/// the page changes, the document loads, and the search results change.
///
/// ```dart
/// final controller = TurnablePdfController();
///
/// TurnablePdf.asset('assets/book.pdf', controller: controller);
///
/// await controller.search('flutter'); // turns to the first match
/// await controller.nextMatch();
/// await controller.goToPageNumber(12);
/// ```
class TurnablePdfController extends PageFlipController {
  TurnablePdfController({this.animateNavigation = true});

  /// Whether [goToPageNumber], [goToDest], [goToOutline] and the search
  /// navigation turn the page with an animation (default) or jump to it.
  /// Each of those methods can override it with its `animate` argument.
  bool animateNavigation;

  PdfDocument? _document;
  final Map<int, PdfPageText> _textCache = {};
  List<PdfOutlineNode>? _outline;

  /// Bumped on search changes only; the page overlays listen to it so a
  /// page turn does not repaint every highlight.
  final ChangeNotifier _searchChanges = ChangeNotifier();

  // ───────────────────────────────────────────────────────────────────────────
  // DOCUMENT
  // ───────────────────────────────────────────────────────────────────────────

  /// The loaded document, or `null` while it loads (or on error).
  PdfDocument? get document => _document;

  /// Whether a document is loaded.
  bool get isDocumentLoaded => _document != null;

  /// Number of pages in the document (0 until it is loaded). Unlike
  /// [pageCount] it does not wait for the book's first layout.
  int get documentPageCount => _document?.pages.length ?? 0;

  void _attachDocument(PdfDocument document) {
    if (identical(_document, document)) return;
    _resetDocumentState();
    _document = document;
    _notifyAll();
  }

  void _detachDocument(PdfDocument document) {
    if (!identical(_document, document)) return;
    _resetDocumentState();
    _document = null;
    _notifyAll();
  }

  void _resetDocumentState() {
    _searchSession++;
    _textCache.clear();
    _outline = null;
    _query = null;
    _matches = const [];
    _matchesByPage = const {};
    _currentMatchIndex = -1;
    _isSearching = false;
    _searchProgress = 0;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // NAVIGATION
  // ───────────────────────────────────────────────────────────────────────────

  /// Shows the page at [pageIndex] (0-based). Completes with `true` once it
  /// is visible, `false` when the index is out of range or no book is
  /// attached. A page already visible (also as the other half of a
  /// two-page spread) is not turned to.
  Future<bool> showPage(int pageIndex, {bool? animate}) async {
    if (!hasClients || pageIndex < 0 || pageIndex >= pageCount) return false;
    if (isPageVisible(pageIndex)) return true;
    if (animate ?? animateNavigation) return animateToPage(pageIndex);
    return jumpToPage(pageIndex);
  }

  /// Shows the page with the 1-based [pageNumber], as a PDF reader numbers
  /// pages.
  Future<bool> goToPageNumber(int pageNumber, {bool? animate}) =>
      showPage(pageNumber - 1, animate: animate);

  /// Shows the page a [PdfDest] (from a link or the outline) points to.
  Future<bool> goToDest(PdfDest? dest, {bool? animate}) async {
    if (dest == null) return false;
    return goToPageNumber(dest.pageNumber, animate: animate);
  }

  /// Shows the page an outline entry points to. See [loadOutline].
  Future<bool> goToOutline(PdfOutlineNode node, {bool? animate}) =>
      goToDest(node.dest, animate: animate);

  /// Loads the document outline (table of contents / bookmarks). Empty when
  /// the document has none or is not loaded yet.
  Future<List<PdfOutlineNode>> loadOutline() async {
    final doc = _document;
    if (doc == null) return const [];
    final cached = _outline;
    if (cached != null) return cached;
    final outline = await doc.loadOutline();
    if (!identical(doc, _document)) return const [];
    return _outline = outline;
  }

  /// The text of the page at [pageIndex] (0-based), or `null` when there is
  /// no such page.
  Future<String?> getPageText(int pageIndex) async =>
      (await _loadPageText(pageIndex))?.fullText;

  Future<PdfPageText?> _loadPageText(int pageIndex) async {
    final doc = _document;
    if (doc == null || pageIndex < 0 || pageIndex >= doc.pages.length) {
      return null;
    }
    final cached = _textCache[pageIndex];
    if (cached != null) return cached;
    final text = await doc.pages[pageIndex].loadStructuredText(
      ensureLoaded: true,
    );
    if (!identical(doc, _document)) return null;
    return _textCache[pageIndex] = text;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // SEARCH
  // ───────────────────────────────────────────────────────────────────────────

  int _searchSession = 0;
  Pattern? _query;
  List<PdfSearchMatch> _matches = const [];
  Map<int, List<PdfSearchMatch>> _matchesByPage = const {};
  int _currentMatchIndex = -1;
  bool _isSearching = false;
  double _searchProgress = 0;

  /// The pattern of the last [search], or `null` when there is none.
  Pattern? get searchQuery => _query;

  /// All the matches found so far, in page order.
  List<PdfSearchMatch> get searchMatches => _matches;

  /// Number of matches found so far.
  int get matchCount => _matches.length;

  /// Index in [searchMatches] of the selected match, `-1` when none.
  int get currentMatchIndex => _currentMatchIndex;

  /// The selected match, highlighted differently from the others.
  PdfSearchMatch? get currentMatch =>
      _currentMatchIndex >= 0 && _currentMatchIndex < _matches.length
      ? _matches[_currentMatchIndex]
      : null;

  /// Whether a search is still reading the pages.
  bool get isSearching => _isSearching;

  /// How much of the document the running search has read, from 0 to 1.
  double get searchProgress => _searchProgress;

  /// The matches on the page at [pageIndex] (0-based).
  List<PdfSearchMatch> matchesOnPage(int pageIndex) =>
      _matchesByPage[pageIndex] ?? const [];

  /// Searches the whole document for [query] (a [String] or a [RegExp]) and
  /// highlights every match.
  ///
  /// Results arrive page by page: listeners are notified as matches are
  /// found and [searchProgress] grows. A new search, [clearSearch], or a new
  /// document cancels the running one. When it ends, the first match on or
  /// after the current page is selected and, with [goToFirstMatch], turned
  /// to.
  ///
  /// [caseInsensitive] applies to a [String] query only; give a [RegExp] its
  /// own flags. An empty query clears the search.
  ///
  /// Completes with all the matches (empty when cancelled).
  Future<List<PdfSearchMatch>> search(
    Pattern query, {
    bool caseInsensitive = true,
    bool goToFirstMatch = true,
    bool? animate,
  }) async {
    if (query is String && query.isEmpty) {
      clearSearch();
      return const [];
    }
    final doc = _document;
    if (doc == null) return const [];

    final session = ++_searchSession;
    final startPage = hasClients ? currentPageIndex : 0;
    _query = query;
    _matches = [];
    _matchesByPage = {};
    _currentMatchIndex = -1;
    _isSearching = true;
    _searchProgress = 0;
    _notifySearch();

    final total = doc.pages.length;
    final found = <PdfSearchMatch>[];
    final byPage = <int, List<PdfSearchMatch>>{};
    for (var i = 0; i < total; i++) {
      final text = await _loadPageText(i);
      if (session != _searchSession) return const [];
      if (text != null) {
        final pageHeight = doc.pages[i].height;
        final onPage = <PdfSearchMatch>[];
        await for (final range in text.allMatches(
          query,
          caseInsensitive: caseInsensitive,
        )) {
          onPage.add(
            PdfSearchMatch(
              pageIndex: i,
              start: range.start,
              end: range.end,
              text: range.text,
              rects: _lineRects(text, range.start, range.end, pageHeight),
            ),
          );
        }
        if (session != _searchSession) return const [];
        if (onPage.isNotEmpty) {
          found.addAll(onPage);
          byPage[i] = onPage;
          _matches = List.unmodifiable(found);
          _matchesByPage = Map.unmodifiable(byPage);
        }
      }
      _searchProgress = (i + 1) / total;
      // Keeps listeners informed without a rebuild for every page.
      if ((i + 1) % 8 == 0 || i == total - 1) _notifySearch();
    }

    _isSearching = false;
    if (found.isNotEmpty) {
      final first = found.indexWhere((m) => m.pageIndex >= startPage);
      _currentMatchIndex = first < 0 ? 0 : first;
    }
    _notifySearch();
    if (goToFirstMatch && currentMatch != null) {
      await showPage(currentMatch!.pageIndex, animate: animate);
    }
    return _matches;
  }

  /// Selects the match at [index] in [searchMatches] and shows its page.
  Future<bool> goToMatch(int index, {bool? animate}) async {
    if (index < 0 || index >= _matches.length) return false;
    _currentMatchIndex = index;
    _notifySearch();
    return showPage(_matches[index].pageIndex, animate: animate);
  }

  /// Selects the next match (wrapping to the first) and shows its page.
  Future<bool> nextMatch({bool? animate}) {
    if (_matches.isEmpty) return Future.value(false);
    return goToMatch(
      (_currentMatchIndex + 1) % _matches.length,
      animate: animate,
    );
  }

  /// Selects the previous match (wrapping to the last) and shows its page.
  Future<bool> previousMatch({bool? animate}) {
    if (_matches.isEmpty) return Future.value(false);
    final n = _matches.length;
    return goToMatch((_currentMatchIndex - 1 + n) % n, animate: animate);
  }

  /// Cancels a running search and removes the highlights.
  void clearSearch() {
    _searchSession++;
    if (_query == null && _matches.isEmpty && !_isSearching) return;
    _query = null;
    _matches = const [];
    _matchesByPage = const {};
    _currentMatchIndex = -1;
    _isSearching = false;
    _searchProgress = 0;
    _notifySearch();
  }

  void _notifySearch() {
    if (isDisposed) return;
    _searchChanges.notifyListeners();
    notifyListenersSafely();
  }

  void _notifyAll() => _notifySearch();

  @override
  void dispose() {
    _searchSession++;
    _searchChanges.dispose();
    super.dispose();
  }

  /// Boxes for the characters [start]..[end) of [text], merged per line and
  /// flipped to a top-left origin.
  static List<Rect> _lineRects(
    PdfPageText text,
    int start,
    int end,
    double pageHeight,
  ) {
    final rects = <Rect>[];
    Rect? line;
    final last = math.min(end, text.charRects.length);
    for (var i = start; i < last; i++) {
      final r = text.charRects[i];
      final rect = Rect.fromLTRB(
        r.left,
        pageHeight - r.top,
        r.right,
        pageHeight - r.bottom,
      );
      if (rect.width <= 0 || rect.height <= 0) continue;
      if (line == null) {
        line = rect;
        continue;
      }
      final overlap =
          math.min(line.bottom, rect.bottom) - math.max(line.top, rect.top);
      if (overlap > math.min(line.height, rect.height) * 0.5) {
        line = line.expandToInclude(rect);
      } else {
        rects.add(line);
        line = rect;
      }
    }
    if (line != null) rects.add(line);
    return rects;
  }
}

/// Paints the search highlights of one page.
class _SearchHighlights extends StatelessWidget {
  const _SearchHighlights({
    required this.controller,
    required this.pageIndex,
    required this.pageWidth,
    required this.pageHeight,
    required this.color,
    required this.activeColor,
  });

  final TurnablePdfController controller;
  final int pageIndex;
  final double pageWidth;
  final double pageHeight;
  final Color color;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: controller._searchChanges,
        builder: (context, _) {
          final matches = controller.matchesOnPage(pageIndex);
          if (matches.isEmpty) return const SizedBox.expand();
          return CustomPaint(
            size: Size.infinite,
            painter: _SearchHighlightPainter(
              matches: matches,
              active: controller.currentMatch,
              pageWidth: pageWidth,
              pageHeight: pageHeight,
              color: color,
              activeColor: activeColor,
            ),
          );
        },
      ),
    );
  }
}

class _SearchHighlightPainter extends CustomPainter {
  _SearchHighlightPainter({
    required this.matches,
    required this.active,
    required this.pageWidth,
    required this.pageHeight,
    required this.color,
    required this.activeColor,
  });

  final List<PdfSearchMatch> matches;
  final PdfSearchMatch? active;
  final double pageWidth;
  final double pageHeight;
  final Color color;
  final Color activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (pageWidth <= 0 || pageHeight <= 0) return;
    // The page is fitted and centered in the box (BoxFit.contain).
    final scale = math.min(size.width / pageWidth, size.height / pageHeight);
    final ox = (size.width - pageWidth * scale) / 2;
    final oy = (size.height - pageHeight * scale) / 2;
    final paint = Paint()..color = color;
    final activePaint = Paint()..color = activeColor;
    final pad = 1.0 * scale;
    for (final m in matches) {
      final p = identical(m, active) ? activePaint : paint;
      for (final r in m.rects) {
        final rect = Rect.fromLTRB(
          ox + r.left * scale - pad,
          oy + r.top * scale - pad,
          ox + r.right * scale + pad,
          oy + r.bottom * scale + pad,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(2 * scale)),
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SearchHighlightPainter old) =>
      !identical(old.matches, matches) ||
      !identical(old.active, active) ||
      old.color != color ||
      old.activeColor != activeColor ||
      old.pageWidth != pageWidth ||
      old.pageHeight != pageHeight;
}
