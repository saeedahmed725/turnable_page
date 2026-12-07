// Book-open transition demo.
//
// Run with:  flutter run -t lib/book_open_demo.dart
//
// Shows that the transition is generic: book covers open into a
// TurnablePage reader, and plain text cards open into an ordinary screen.
import 'package:flutter/material.dart';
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
  const _Book(this.id, this.title, this.author, this.colors);

  final String id;
  final String title;
  final String author;
  final List<Color> colors;
}

const _books = [
  _Book('b1', 'Where I End', 'P. Norton', [
    Color(0xFF1FA39A),
    Color(0xFFF2643B),
  ]),
  _Book('b2', 'The Pear', 'S. Wiener', [Color(0xFFF46FA3), Color(0xFF2747A8)]),
  _Book('b3', 'Monkey Grip', 'H. Garner', [
    Color(0xFFF0A33A),
    Color(0xFF23B0C9),
  ]),
  _Book('b4', 'Two Towers', 'J. Tolkien', [
    Color(0xFFF7931E),
    Color(0xFF151515),
  ]),
  _Book('b5', 'Night Sea', 'A. Moreno', [Color(0xFF3B2A6B), Color(0xFF7A4FD1)]),
];

const _notes = [
  ('n1', 'Recipe', 'Lemon olive oil cake'),
  ('n2', 'Journal', 'A walk by the river'),
  ('n3', 'Ideas', 'Things to build next'),
];

class _LibraryScreen extends StatelessWidget {
  const _LibraryScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 24),
          children: [
            const _SectionTitle('Trending this week'),
            SizedBox(
              height: 240,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _books.length,
                separatorBuilder: (_, _) => const SizedBox(width: 16),
                itemBuilder: (context, i) => _CoverTile(book: _books[i]),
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
        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _CoverTile extends StatelessWidget {
  const _CoverTile({required this.book});

  final _Book book;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        BookOpenRoute<void>(
          tag: book.id,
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
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: AspectRatio(
            aspectRatio: 2 / 3,
            child: BookOpenTarget(
              tag: book.id,
              child: TurnablePage(
                pageCount: 12,
                aspectRatio: 2 / 3,
                builder: (context, index, _) => index == 0
                    ? _Cover(book: book)
                    : _TextPage(title: book.title, index: index),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TextPage extends StatelessWidget {
  const _TextPage({required this.title, required this.index});

  final String title;
  final int index;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFFBF8F1),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chapter $index',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Text(
                '$title — page $index. ' * 12,
                overflow: TextOverflow.fade,
                style: const TextStyle(fontSize: 14, height: 1.6),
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
