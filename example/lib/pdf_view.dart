import 'package:flutter/material.dart';
import 'package:turnable_page/turnable_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  TurnablePdf.initPDFLoaders();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Turnable PDF Demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: const PDFView(),
    );
  }
}

class PDFView extends StatefulWidget {
  const PDFView({super.key});

  @override
  State<PDFView> createState() => _PDFViewState();
}

class _PDFViewState extends State<PDFView> {
  final _controller = TurnablePdfController();
  final _query = TextEditingController();
  final _download = ValueNotifier<double?>(null);
  PdfPageRotation _rotation = PdfPageRotation.none;

  @override
  void dispose() {
    _controller.dispose();
    _query.dispose();
    _download.dispose();
    super.dispose();
  }

  Future<void> _showOutline() async {
    final outline = await _controller.loadOutline();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => outline.isEmpty
          ? const Center(child: Text('This PDF has no outline'))
          : ListView(children: _outlineTiles(context, outline, 0)),
    );
  }

  List<Widget> _outlineTiles(
    BuildContext context,
    List<PdfOutlineNode> nodes,
    int depth,
  ) => [
    for (final node in nodes) ...[
      ListTile(
        contentPadding: EdgeInsets.only(left: 16.0 + depth * 16, right: 16),
        title: Text(node.title),
        trailing: node.dest == null ? null : Text('${node.dest!.pageNumber}'),
        onTap: () {
          Navigator.pop(context);
          _controller.goToOutline(node);
        },
      ),
      ..._outlineTiles(context, node.children, depth + 1),
    ],
  ];

  Future<void> _askPage() async {
    final input = TextEditingController();
    final page = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Go to page (1-${_controller.documentPageCount})'),
        content: TextField(
          controller: input,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (v) => Navigator.pop(context, int.tryParse(v)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, int.tryParse(input.text)),
            child: const Text('Go'),
          ),
        ],
      ),
    );
    input.dispose();
    if (page != null) _controller.goToPageNumber(page);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _query,
          decoration: const InputDecoration(
            hintText: 'Search the PDF',
            border: InputBorder.none,
          ),
          textInputAction: TextInputAction.search,
          onSubmitted: (q) => _controller.search(q),
        ),
        actions: [
          ListenableBuilder(
            listenable: _controller,
            builder: (context, _) => Row(
              children: [
                if (_controller.isSearching)
                  const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (_controller.searchQuery != null)
                  Text(
                    '${_controller.currentMatchIndex + 1}/${_controller.matchCount}',
                  ),
                IconButton(
                  tooltip: 'Previous match',
                  icon: const Icon(Icons.keyboard_arrow_up),
                  onPressed: _controller.matchCount == 0
                      ? null
                      : () => _controller.previousMatch(),
                ),
                IconButton(
                  tooltip: 'Next match',
                  icon: const Icon(Icons.keyboard_arrow_down),
                  onPressed: _controller.matchCount == 0
                      ? null
                      : () => _controller.nextMatch(),
                ),
                IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _query.clear();
                    _controller.clearSearch();
                  },
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Rotate pages',
            icon: const Icon(Icons.rotate_right),
            onPressed: () => setState(() {
              _rotation =
                  PdfPageRotation.values[(_rotation.index + 1) %
                      PdfPageRotation.values.length];
            }),
          ),
          IconButton(
            tooltip: 'Outline',
            icon: const Icon(Icons.list),
            onPressed: _showOutline,
          ),
          IconButton(
            tooltip: 'Go to page',
            icon: const Icon(Icons.numbers),
            onPressed: _askPage,
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.2,
            colors: [Colors.brown[50]!, Colors.brown[100]!, Colors.brown[200]!],
            stops: const [0.0, 0.7, 1.0],
          ),
        ),
        child: Stack(
          children: [
            TurnablePdf.network(
              'https://showcase.apryse.com/gallery/WebviewerDemoDoc.pdf',
              controller: _controller,
              pageViewMode: PageViewMode.single,
              settings: FlipSettings(),
              timeout: const Duration(seconds: 30),
              onDownloadProgress: (received, [total]) {
                _download.value = total == null || total == 0
                    ? null
                    : received / total;
              },
              loadingBuilder: (context, source) => ValueListenableBuilder(
                valueListenable: _download,
                builder: (context, progress, _) => SizedBox(
                  width: 200,
                  child: LinearProgressIndicator(value: progress),
                ),
              ),
              pageOptions: TurnablePdfPageOptions(rotation: _rotation),
            ),
            _buildBookmark(context),
          ],
        ),
      ),
    );
  }

  Widget _buildBookmark(BuildContext context) {
    return Positioned(
      right: MediaQuery.of(context).size.width * 0.17,
      child: Container(
        width: 20,
        height: 80,
        decoration: BoxDecoration(
          color: Colors.red[600],
          borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(4),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 2,
              offset: const Offset(1, 2),
            ),
          ],
        ),
        child: CustomPaint(painter: BookmarkPainter()),
      ),
    );
  }
}

class BookmarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.red[800]!
      ..style = PaintingStyle.fill;

    // Draw bookmark notch at bottom
    final path = Path();
    path.moveTo(0, size.height - 10);
    path.lineTo(size.width / 2, size.height);
    path.lineTo(size.width, size.height - 10);
    path.lineTo(size.width, size.height - 15);
    path.lineTo(0, size.height - 15);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
