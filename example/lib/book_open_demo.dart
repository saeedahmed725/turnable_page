// Book-open transition demo.
//
// Run with:  flutter run -t lib/book_open_demo.dart
//
// Shows both built-in animation styles via BookOpenAnimationStyle:
//   1. unfold — cover opens outward, pages unfold inward from spine (GIF style)
//   2. flip   — cover and pages flip outward in 3D around the spine
//
// Notice that book covers do NOT pass a manual sheetBuilder: TurnablePage
// automatically supplies its real pages to BookOpenRoute!
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:turnable_page/turnable_page.dart';

void main() => runApp(const BookOpenDemoApp());

class BookOpenDemoApp extends StatelessWidget {
  const BookOpenDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Book Open Transition',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3D5AFE)),
        scaffoldBackgroundColor: const Color(0xFFF7F8FC),
      ),
      home: const _LibraryScreen(),
    );
  }
}

class _Book {
  const _Book(this.id, this.title, this.author, this.colors, this.blurb);

  final String id;
  final String title;
  final String author;
  final List<Color> colors;
  final String blurb;
}

const _books = [
  _Book(
    'b1',
    'Where I End',
    'P. Norton',
    [Color(0xFF1FA39A), Color(0xFFF2643B)],
    'The tide drew back along the limestone pier as the first lanterns flickered to life above the harbor.',
  ),
  _Book(
    'b2',
    'The Pear',
    'S. Wiener',
    [Color(0xFFF46FA3), Color(0xFF2747A8)],
    'Every orchard keeps its own calendar, written not in numbers but in frost, blossom, and late-summer rain.',
  ),
  _Book(
    'b3',
    'Monkey Grip',
    'H. Garner',
    [Color(0xFFF0A33A), Color(0xFF23B0C9)],
    'Through open terrace doors drifted the sound of bicycles rattling down the narrow brick lane.',
  ),
  _Book(
    'b4',
    'Two Towers',
    'J. Tolkien',
    [Color(0xFFF7931E), Color(0xFF151515)],
    'Aragorn sped on up the hill. Every now and again he bent to the ground, listening for the distant horn.',
  ),
  _Book(
    'b5',
    'Night Sea',
    'A. Moreno',
    [Color(0xFF3B2A6B), Color(0xFF7A4FD1)],
    'Far beyond the breakwater, the dark water held the reflection of constellations no map had ever named.',
  ),
];

const _notes = [
  ('n1', 'Recipe', 'Lemon olive oil cake'),
  ('n2', 'Journal', 'A walk by the river'),
  ('n3', 'Ideas', 'Things to build next'),
];

class _LibraryScreen extends StatefulWidget {
  const _LibraryScreen();

  @override
  State<_LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<_LibraryScreen> {
  BookOpenAnimationStyle _animationStyle = BookOpenAnimationStyle.unfold;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 20),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Trending this week',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  SegmentedButton<BookOpenAnimationStyle>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: BookOpenAnimationStyle.unfold,
                        label: Text('1 · Unfold'),
                      ),
                      ButtonSegment(
                        value: BookOpenAnimationStyle.flip,
                        label: Text('2 · Flip'),
                      ),
                    ],
                    selected: {_animationStyle},
                    onSelectionChanged: (selection) {
                      setState(() => _animationStyle = selection.first);
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilterChip(
                  label: const Text('Slow motion ×10'),
                  selected: timeDilation > 1.0,
                  onSelected: (on) =>
                      setState(() => timeDilation = on ? 10.0 : 1.0),
                ),
              ),
            ),
            SizedBox(
              height: 240,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _books.length,
                separatorBuilder: (_, _) => const SizedBox(width: 16),
                itemBuilder: (context, i) => _CoverTile(
                  book: _books[i],
                  animationStyle: _animationStyle,
                ),
              ),
            ),
            const SizedBox(height: 32),
            const _SectionTitle('Not a book — any widget works'),
            for (final (id, label, title) in _notes)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    BookOpenRoute<void>(
                      tag: id,
                      style: BookOpenStyle(
                        animationStyle: _animationStyle,
                        riffleCount: 2,
                      ),
                      builder: (_) =>
                          _NoteScreen(id: id, label: label, title: title),
                    ),
                  ),
                  child: BookOpenSource(
                    tag: id,
                    child: _NoteCard(label: label, title: title),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Text(
        text,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _CoverTile extends StatelessWidget {
  const _CoverTile({required this.book, required this.animationStyle});

  final _Book book;
  final BookOpenAnimationStyle animationStyle;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // Notice: no sheetBuilder needed! TurnablePage automatically supplies
      // its own pages to BookOpenRoute via BookOpenSheetProvider.
      onTap: () => Navigator.of(context).push(
        BookOpenRoute<void>(
          tag: book.id,
          style: BookOpenStyle(
            animationStyle: animationStyle,
            riffleCount: 3,
            pageStackDepth: 8,
            // Same radius as the cover below.
            bookCornerRadius: 6,
          ),
          builder: (_) => _ReaderScreen(book: book),
        ),
      ),
      child: BookOpenSource(
        tag: book.id,
        child: SizedBox(width: 160, height: 240, child: _Cover(book: book)),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.book});

  final _Book book;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: book.colors,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              book.author.toUpperCase(),
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 10,
                letterSpacing: 1.5,
              ),
            ),
            const Spacer(),
            Text(
              book.title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                height: 1.05,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderScreen extends StatelessWidget {
  const _ReaderScreen({required this.book});

  final _Book book;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isCompact = constraints.maxWidth < 600;
        final Widget reader = BookOpenTarget(
          tag: book.id,
          child: TurnablePage(
            pageCount: 12,
            aspectRatio: isCompact
                ? constraints.maxWidth / constraints.maxHeight
                : 2 / 3,
            settings: FlipSettings(
              pageViewMode: PageViewMode.single,
              pageBackgroundColor: const Color(0xFFFBF8F1),
              flipOnTap: true,
            ),
            builder: (context, index, _) => _TextPage(
              book: book,
              pageNumber: index + 1,
              topPadding: isCompact ? 68 : 28,
            ),
          ),
        );

        return Scaffold(
          backgroundColor: isCompact
              ? const Color(0xFFFBF8F1)
              : Colors.transparent,
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (isCompact)
                reader
              else
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 28,
                    ),
                    child: AspectRatio(aspectRatio: 2 / 3, child: reader),
                  ),
                ),
              Positioned(
                top: 12,
                left: 12,
                child: SafeArea(
                  child: IconButton(
                    tooltip: 'Close book',
                    style: IconButton.styleFrom(
                      backgroundColor: isCompact
                          ? const Color(0x14000000)
                          : const Color(0x55000000),
                      foregroundColor: isCompact
                          ? const Color(0xFF1F1D1A)
                          : Colors.white,
                    ),
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TextPage extends StatelessWidget {
  const _TextPage({
    required this.book,
    required this.pageNumber,
    this.topPadding = 28,
  });

  final _Book book;
  final int pageNumber;
  final double topPadding;

  static const _paragraphs = [
    'Before sunrise the harbor fell completely still, as if the water itself were listening for the distant bell on the headland. Lamps along the upper terrace went out one by one, leaving only the pale silver band along the horizon.',
    'On the wooden table lay an old notebook bound in faded linen, its corners softened by years of salt air. Between the folded leaves rested a hand-drawn chart with narrow ink annotations along every cove and channel.',
    'Nothing moved except a slow ribbon of mist drifting between the moored boats. Somewhere past the breakwater a gull called twice, and the watchman turned the collar of his coat against the morning chill.',
    'By noon the wind had shifted west, filling the sails with clean air and pushing the hull steadily out into open water where the coast became a thin blue line behind them.',
  ];

  @override
  Widget build(BuildContext context) {
    final String p1 = _paragraphs[(pageNumber - 1) % _paragraphs.length];
    final String p2 = _paragraphs[pageNumber % _paragraphs.length];
    final String p3 = _paragraphs[(pageNumber + 1) % _paragraphs.length];

    return ColoredBox(
      color: const Color(0xFFFBF8F1),
      child: Padding(
        padding: EdgeInsets.fromLTRB(28, topPadding, 28, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chapter $pageNumber',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: Color(0xFF1B1917),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Text(
                '${book.blurb}\n\n$p1\n\n$p2\n\n$p3',
                overflow: TextOverflow.fade,
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.68,
                  color: Color(0xFF2B2825),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                '$pageNumber / 12',
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF8C857B),
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.label, required this.title});

  final String label;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 4),
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}

class _NoteScreen extends StatelessWidget {
  const _NoteScreen({
    required this.id,
    required this.label,
    required this.title,
  });

  final String id;
  final String label;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(label)),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BookOpenTarget(
              tag: id,
              child: _NoteCard(label: label, title: title),
            ),
            const SizedBox(height: 20),
            const Text('The card above is the landing spot of the transition.'),
          ],
        ),
      ),
    );
  }
}
