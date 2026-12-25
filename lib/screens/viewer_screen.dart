import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../models/drawing.dart';
import '../models/notes.dart';
import '../models/search_text.dart';
import '../services/doc_notes_controller.dart';
import '../services/library.dart';
import '../services/native_bridge.dart';
import '../services/pdf_actions.dart';
import '../services/settings_service.dart';
import '../strings.dart';
import '../widgets/drawing_layer.dart';
import '../widgets/highlight_sheet.dart';
import '../widgets/menu_labels.dart';
import '../widgets/notes_sheet.dart';
import '../widgets/page_colors.dart';
import '../widgets/page_thumb.dart';
import 'reader_screen.dart';
import 'thumbnails_screen.dart';

class ViewerScreen extends StatefulWidget {
  final RecentDoc doc;
  final SettingsService settings;
  final Library library;

  /// Opens on this page instead of the last read one (for example from a search result).
  final int? startPage;

  const ViewerScreen({super.key, required this.doc, required this.settings, required this.library, this.startPage});

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  final PdfViewerController _controller = PdfViewerController();
  final TextEditingController _searchText = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  PdfTextSearchSession? _searcher;
  Timer? _searchDebounce;
  DocNotesController? _notes;
  Future<List<PdfOutlineNode>>? _outline;

  /// Structured text of pages that have highlights, for painting them.
  final Map<int, PdfPageText> _texts = {};
  final Set<int> _loadingTexts = {};

  late int _page = _initialPage;
  int _pageCount = 0;
  bool _ready = false;
  bool _chrome = true;
  bool _searching = false;
  bool _drawing = false;

  /// Null means the eraser.
  DrawTool? _tool = DrawTool.pen;
  String? _password;

  /// Height of the bars that lie over the pages. The pages keep their place when the bars come and go.
  EdgeInsets _bars = EdgeInsets.zero;
  double? _sliderValue;
  Timer? _saveTimer;
  int _passwordAttempts = 0;

  /// The page number thumb on the right: always on with the bars, in full screen only while the page moves.
  final ValueNotifier<bool> _thumb = ValueNotifier(true);
  Timer? _thumbTimer;
  Offset _lastScroll = Offset.zero;

  int get _initialPage {
    final d = widget.doc;
    final start = widget.startPage;
    if (start != null && start >= 1 && (d.pageCount == 0 || start <= d.pageCount)) return start;
    return (d.pageCount > 0 && d.lastPage >= 1 && d.lastPage <= d.pageCount) ? d.lastPage : 1;
  }

  PageColors get _colors => PageColors.of(widget.settings.pageColor);

  @override
  void initState() {
    super.initState();
    _loadNotes();
    if (widget.settings.keepScreenOn) NativeBridge.setKeepScreenOn(true);
  }

  Future<void> _loadNotes() async {
    final n = await widget.library.notes(widget.doc.id);
    if (!mounted) return;
    setState(() {
      _notes = DocNotesController(library: widget.library, docId: widget.doc.id, title: widget.doc.title, notes: n)
        ..addListener(_onNotesChanged);
    });
    if (_ready) _controller.invalidate();
  }

  void _onNotesChanged() {
    if (!mounted) return;
    setState(() {});
    if (_ready) _controller.invalidate();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _thumbTimer?.cancel();
    _controller.removeListener(_onViewMoved);
    _thumb.dispose();
    _searchDebounce?.cancel();
    if (widget.settings.keepScreenOn) NativeBridge.setKeepScreenOn(false);
    if (_pageCount > 0) {
      unawaited(widget.library.updateProgress(widget.doc.id, page: _page, pageCount: _pageCount));
    }
    _notes?.removeListener(_onNotesChanged);
    _searcher?.removeListener(_onSearchChanged);
    _searcher?.dispose();
    _searchText.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // Viewer callbacks

  void _onReady(PdfDocument document, PdfViewerController controller) {
    // Scans a text-only index first and loads character positions only for pages that match.
    _controller
      ..removeListener(_onViewMoved)
      ..addListener(_onViewMoved);
    final searcher = PdfTextSearchSession(
      controller,
      useCompactText: true,
      contextLength: 0,
      onNavigateToMatch: _showMatch,
    )
      ..addListener(_onSearchChanged);
    setState(() {
      _ready = true;
      _pageCount = document.pages.length;
      _searcher = searcher;
      _outline = document.loadOutline().catchError((_) => <PdfOutlineNode>[]);
      if (_page > _pageCount) _page = 1;
    });
    // The viewer starts with the page under the top bar, or beside it when page sizes were still unknown.
    _goTo(_page, animate: false);
    widget.library.updateProgress(widget.doc.id, page: _page, pageCount: _pageCount);
    // Prepare the text for searching from the home screen, once per file.
    if (!widget.library.textIndex.has(widget.doc.id)) {
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (mounted && _ready) widget.library.textIndex.fromDocument(widget.doc.id, document);
      });
    }
  }

  void _onPageChanged(int? page) {
    if (page == null || page == _page) return;
    setState(() => _page = page);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), () {
      widget.library.updateProgress(widget.doc.id, page: _page, pageCount: _pageCount);
    });
  }

  void _setChrome(bool on) {
    _thumbTimer?.cancel();
    setState(() => _chrome = on);
    _thumb.value = on;
  }

  void _onViewMoved() {
    if (!mounted || !_controller.isReady) return;
    final m = _controller.value;
    final pos = Offset(m.x, m.y);
    final moved = (pos - _lastScroll).distance > 0.5;
    _lastScroll = pos;
    if (!moved || _chrome) return;
    // Can be called while a frame is being laid out, so change the value afterwards.
    scheduleMicrotask(() {
      if (!mounted || _chrome) return;
      _thumb.value = true;
      _thumbTimer?.cancel();
      _thumbTimer = Timer(const Duration(milliseconds: 700), () => _thumb.value = _chrome);
    });
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  Future<String?> _askPassword() async {
    _passwordAttempts++;
    final ctl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(S.passwordTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_passwordAttempts > 1 ? S.passwordWrong : S.passwordText),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              autofocus: true,
              obscureText: true,
              decoration: InputDecoration(labelText: S.password, border: const OutlineInputBorder()),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(S.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: Text(S.open)),
        ],
      ),
    );
    ctl.dispose();
    _password = result;
    if (result == null && mounted) Navigator.of(context).maybePop();
    return result;
  }

  // Highlights on the page

  PdfPageText? _textFor(PdfPage page) {
    final t = _texts[page.pageNumber];
    if (t != null) return t;
    if (_loadingTexts.add(page.pageNumber)) {
      page.loadStructuredText(ensureLoaded: true).then((value) {
        _texts[page.pageNumber] = value;
        _loadingTexts.remove(page.pageNumber);
        if (mounted && _ready) _controller.invalidate();
      }).catchError((_) {
        _loadingTexts.remove(page.pageNumber);
      });
    }
    return null;
  }

  Iterable<Rect> _highlightRects(Highlight h, PdfPageText text, PdfPage page, Rect pageRect) sync* {
    if (h.end > text.fullText.length || text.fragments.isEmpty) return;
    final range = PdfPageTextRange(pageText: text, start: h.start, end: h.end);
    if (range.firstFragmentIndex < 0 || range.lastFragmentIndex < 0) return;
    for (final f in range.enumerateFragmentBoundingRects()) {
      yield f.bounds.toRectInDocument(page: page, pageRect: pageRect);
    }
  }

  void _paintHighlights(ui.Canvas canvas, Rect pageRect, PdfPage page) {
    final notes = _notes;
    if (notes == null) return;
    final hs = notes.notes.onPage(page.pageNumber);
    if (hs.isEmpty) return;
    final text = _textFor(page);
    if (text == null) return;
    final night = widget.settings.pageColor == PageColor.night;
    for (final h in hs) {
      final paint = Paint()
        ..color = Color(h.color.argb).withValues(alpha: night ? 0.45 : 0.5)
        ..blendMode = night ? BlendMode.srcOver : BlendMode.multiply;
      for (final r in _highlightRects(h, text, page, pageRect)) {
        canvas.drawRect(r.inflate(0.5), paint);
      }
    }
  }

  void _paintDrawings(ui.Canvas canvas, Rect pageRect, PdfPage page) {
    final strokes = _notes?.notes.strokesOn(page.pageNumber);
    if (strokes == null || strokes.isEmpty) return;
    canvas
      ..save()
      ..clipRect(pageRect)
      ..translate(pageRect.left, pageRect.top)
      ..scale(pageRect.width / page.width, pageRect.height / page.height);
    for (final s in strokes) {
      paintStroke(canvas, s, night: widget.settings.pageColor == PageColor.night);
    }
    canvas.restore();
  }

  static const double _doubleTapZoom = 2.2;

  /// Double tap: makes the place under the finger bigger, or shows the page at its normal size again.
  void _zoomAt(Offset at, Offset place) {
    if (!_ready) return;
    final pages = _controller.layout.pageLayouts;
    final under = pages.indexWhere((r) => r.contains(place));
    final page = under < 0 ? _page : under + 1;
    final normal = _controller.calcMatrixForPage(pageNumber: page, anchor: _pageAnchor).entry(0, 0);
    final zoomedIn = _controller.currentZoom > normal * 1.1;
    if (_fit && zoomedIn) return _goTo(page);
    final zoom = zoomedIn ? normal : math.min(normal * _doubleTapZoom, _controller.maxScale);
    if (!_fit) {
      final m = Matrix4.diagonal3Values(zoom, zoom, zoom)
        ..setEntry(0, 3, at.dx - place.dx * zoom)
        ..setEntry(1, 3, at.dy - place.dy * zoom);
      _controller.goTo(m);
      return;
    }
    // Keep to this page: no strip of the next page and no empty space where the page can fill the screen.
    final view = _controller.viewSize / zoom;
    final r = pages[page - 1];
    double middle(double wanted, double start, double end, double size) =>
        end - start <= size ? (start + end) / 2 : wanted.clamp(start + size / 2, end - size / 2);
    final center = place + (view.center(Offset.zero) - at / zoom);
    _controller.setZoom(
      Offset(middle(center.dx, r.left, r.right, view.width), middle(center.dy, r.top, r.bottom, view.height)),
      zoom,
    );
  }

  /// Highlight under a tap, if any.
  Highlight? _highlightAt(Offset docPos) {
    final notes = _notes;
    if (notes == null || !_ready) return null;
    final layouts = _controller.layout.pageLayouts;
    for (var i = 0; i < layouts.length; i++) {
      final rect = layouts[i];
      if (!rect.contains(docPos)) continue;
      final page = _controller.pages[i];
      final text = _texts[page.pageNumber];
      if (text == null) return null;
      for (final h in notes.notes.onPage(page.pageNumber)) {
        for (final r in _highlightRects(h, text, page, rect)) {
          if (r.inflate(4).contains(docPos)) return h;
        }
      }
      return null;
    }
    return null;
  }

  Future<void> _highlightSelection(PdfTextSelectionDelegate selection, {required bool withNote}) async {
    final notes = _notes;
    if (notes == null) return;
    final ranges = await selection.getSelectedTextRanges();
    await selection.clearTextSelection();
    Highlight? first;
    for (final r in ranges) {
      _texts[r.pageNumber] ??= r.pageText;
      final h = await notes.addHighlight(page: r.pageNumber, start: r.start, end: r.end, text: r.text);
      first ??= h;
    }
    if (!mounted) return;
    if (first == null) {
      _snack(S.noTextToHighlight);
      return;
    }
    if (withNote) {
      await _editHighlight(first, focusNote: true);
    } else {
      _snack(S.highlightSaved);
    }
  }

  Future<void> _editHighlight(Highlight h, {bool focusNote = false}) async {
    final notes = _notes;
    if (notes == null) return;
    final edit = await showHighlightSheet(context, h, focusNote: focusNote);
    if (edit == null) return;
    if (edit.deleted) {
      await notes.delete(h);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(S.highlightDeleted),
          action: SnackBarAction(label: S.undo, onPressed: () => notes.restore(h)),
        ),
      );
    } else {
      await notes.replace(edit.updated!);
    }
  }

  void _customizeMenu(PdfViewerContextMenuBuilderParams params, List<ContextMenuButtonItem> items) {
    for (var i = 0; i < items.length; i++) {
      items[i] = localizeMenuItem(items[i]);
    }
    if (params.contextMenuFor == PdfViewerPart.selectedText && params.textSelectionDelegate.hasSelectedText) {
      final sel = params.textSelectionDelegate;
      items.insertAll(0, [
        ContextMenuButtonItem(
          label: S.highlight,
          onPressed: () {
            params.dismissContextMenu();
            _highlightSelection(sel, withNote: false);
          },
        ),
        ContextMenuButtonItem(
          label: S.highlightNote,
          onPressed: () {
            params.dismissContextMenu();
            _highlightSelection(sel, withNote: true);
          },
        ),
      ]);
    }
  }

  bool _onTap(BuildContext context, PdfViewerController controller, PdfViewerGeneralTapHandlerDetails d) {
    if (_drawing) return true;
    if (d.type == PdfViewerGeneralTapType.doubleTap) {
      _zoomAt(d.localPosition, d.documentPosition);
      return true;
    }
    if (d.type != PdfViewerGeneralTapType.tap) return false;
    if (d.tapOn == PdfViewerPart.selectedText) return false;
    final h = _highlightAt(d.documentPosition);
    if (h != null) {
      _editHighlight(h);
      return true;
    }
    if (controller.textSelectionDelegate.hasSelectedText) return false;
    // Only when asked for in Settings: a tap near the left or right edge turns the page.
    if (_paged && _ready && widget.settings.edgeTap) {
      final w = controller.viewSize.width;
      final x = d.localPosition.dx;
      if (x < w * 0.22) {
        _goTo(_page - 1);
        return true;
      }
      if (x > w * 0.78) {
        _goTo(_page + 1);
        return true;
      }
    }
    if (!_searching) _setChrome(!_chrome);
    return false;
  }

  bool get _paged => widget.settings.paged;
  bool get _horizontal => widget.settings.scrollDir == ScrollDir.right;

  /// Each page fits the screen, instead of one long strip of pages as wide as the screen.
  bool get _fit => _horizontal || _paged;

  /// The whole page where pages fit the screen, also when zoomed in; otherwise its top, as wide as the screen.
  PdfPageAnchor get _pageAnchor => _fit ? PdfPageAnchor.all : PdfPageAnchor.top;

  /// The bars lie over the pages, so showing them does not resize and move the pages. Only drawing and
  /// searching with pages that fit the screen need the free space between the bars.
  bool get _barsOver => !(_fit && (_drawing || _searching));

  /// Keeps the strip of pages on the screen, with room for the bars before the first and after the last page.
  /// The room is always there, whether the bars are shown or not.
  Matrix4 _keepInside(Matrix4 m, Size view, PdfPageLayout layout, PdfViewerController? controller) {
    final zoom = m.entry(0, 0);
    final width = layout.documentSize.width * zoom;
    final height = layout.documentSize.height * zoom;
    final free = view.height - _bars.vertical;
    final x = width <= view.width ? (view.width - width) / 2 : m.entry(0, 3).clamp(view.width - width, 0.0);
    final y = height <= free
        ? _bars.top + (free - height) / 2
        : m.entry(1, 3).clamp(view.height - _bars.bottom - height, _bars.top);
    return m.clone()
      ..setEntry(0, 3, x)
      ..setEntry(1, 3, y);
  }

  void _onLinkTap(PdfLink link) {
    final dest = link.dest;
    if (dest != null) {
      final before = _controller.value.clone();
      _goToDest(dest);
      // Easy to touch by accident, so there is a way back.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(S.jumpedToPage),
            action: SnackBarAction(label: S.goBack, onPressed: () => _ready ? _controller.goTo(before) : null),
          ),
        );
      return;
    }
    final url = link.url;
    if (url != null) NativeBridge.openUrl(url.toString());
  }

  // Drawing

  void _startDrawing() {
    if (!_ready || _notes == null) return;
    _controller.textSelectionDelegate.clearTextSelection();
    _setChrome(true);
    setState(() => _drawing = true);
    if (!widget.settings.drawTipShown) {
      widget.settings.setDrawTipShown();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(S.drawTip), duration: const Duration(seconds: 6)));
    }
  }

  void _stopDrawing() => setState(() => _drawing = false);

  Future<void> _clearPage() async {
    final notes = _notes;
    if (notes == null || notes.notes.strokesOn(_page).isEmpty) return;
    await notes.clearDrawings(_page);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(S.pageCleared),
          action: SnackBarAction(label: S.undo, onPressed: notes.undoDrawing),
        ),
      );
  }

  // Actions

  void _startSearch() {
    _setChrome(true);
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _searchFocus.requestFocus());
  }

  void _stopSearch() {
    _searcher?.resetTextSearch();
    _searchText.clear();
    setState(() => _searching = false);
  }

  /// Waits until typing pauses, so the document is not scanned again for every letter.
  void _onSearchInput(String text) {
    _searchDebounce?.cancel();
    final q = cleanQuery(text);
    if (q.length < 2) {
      _searcher?.resetTextSearch();
      setState(() {});
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 280), () => _runSearch(q));
  }

  void _runSearch(String q) {
    final s = _searcher;
    if (s == null || !mounted) return;
    s.startTextSearch(searchPattern(q), goToFirstMatch: true, searchImmediately: true, startPageNumber: _page);
  }

  Future<void> _openThumbnails() async {
    if (!_ready) return;
    final page = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => ThumbnailsScreen(
          document: _controller.document,
          currentPage: _page,
          bookmarks: _notes?.notes.bookmarks ?? const {},
          drawnPages: _notes?.notes.drawnPages ?? const {},
          pageColor: widget.settings.pageColor,
        ),
      ),
    );
    if (page != null && mounted) _goTo(page);
  }

  Future<void> _setDir(ScrollDir dir) async {
    if (widget.settings.scrollDir == dir) return;
    final page = _page;
    await widget.settings.setScrollDir(dir);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _ready) _goTo(page);
    });
  }

  Future<void> _togglePaged() async {
    final page = _page;
    await widget.settings.setPaged(!_paged);
    setState(() {});
    // The layout changes; stay on the same page.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _ready) _goTo(page);
    });
  }

  Future<void> _goToPageDialog() async {
    if (_pageCount == 0) return;
    final ctl = TextEditingController(text: '$_page');
    final page = await showDialog<int>(
      context: context,
      builder: (ctx) {
        void submit() {
          final n = int.tryParse(ctl.text.trim());
          if (n != null && n >= 1 && n <= _pageCount) Navigator.pop(ctx, n);
        }

        return AlertDialog(
          title: Text(S.goToPage),
          content: TextField(
            controller: ctl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(hintText: S.goToPageHint(_pageCount), border: const OutlineInputBorder()),
            onSubmitted: (_) => submit(),
            onTap: () => ctl.selection = TextSelection(baseOffset: 0, extentOffset: ctl.text.length),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(S.cancel)),
            FilledButton(onPressed: submit, child: Text(S.ok)),
          ],
        );
      },
    );
    ctl.dispose();
    if (page != null) _goTo(page);
  }

  /// Shows a page: whole when pages fit the screen, otherwise with its top just below the top bar.
  void _goTo(int page, {bool animate = true}) {
    if (!_ready) return;
    final n = page.clamp(1, _pageCount);
    final time = animate ? const Duration(milliseconds: 200) : Duration.zero;
    if (_fit) {
      _controller.goToPage(pageNumber: n, anchor: _pageAnchor, duration: time);
      return;
    }
    final m = _controller.calcMatrixForPage(pageNumber: n, anchor: PdfPageAnchor.top);
    final top = _controller.layout.pageLayouts[n - 1].top * m.entry(0, 0);
    _controller.goTo(m.clone()..setEntry(1, 3, _bars.top + 8 - top), duration: time);
  }

  /// Follows a link or a contents entry without changing the zoom.
  void _goToDest(PdfDest dest) {
    if (!_ready || dest.pageNumber < 1 || dest.pageNumber > _pageCount) return;
    final params = dest.params;
    final height = switch (dest.command) {
      PdfDestCommand.xyz when params != null && params.length >= 2 => params[1],
      PdfDestCommand.fitH || PdfDestCommand.fitBH when params != null && params.isNotEmpty => params[0],
      _ => null,
    };
    if (_fit || height == null) return _goTo(dest.pageNumber);
    final page = _controller.pages[dest.pageNumber - 1];
    final rect = _controller.layout.pageLayouts[dest.pageNumber - 1];
    final y = rect.top + (page.height - height.clamp(0.0, page.height)) / page.height * rect.height;
    final m = _controller.value.clone();
    _controller.goTo(m..setEntry(1, 3, _bars.top + 8 - y * m.entry(0, 0)));
  }

  /// Brings a search match to a place that neither the search bar nor the keyboard covers.
  Future<void> _showMatch(PdfViewerController c, PdfTextSearchResult match) async {
    final rect = c.calcRectForRectInsidePage(pageNumber: match.pageNumber, rect: match.bounds);
    if (_fit) {
      // Go to the page itself first: moving only as far as the match would stop between two pages.
      if (c.pageNumber != match.pageNumber) {
        await c.goToPage(pageNumber: match.pageNumber, anchor: _pageAnchor);
      }
      return c.ensureVisible(rect);
    }
    final m = c.value.clone();
    final zoom = m.entry(0, 0);
    final view = c.viewSize;
    final bottom = view.height - (mounted ? MediaQuery.viewInsetsOf(context).bottom : 0) - 24;
    final top = rect.top * zoom + m.entry(1, 3);
    if (top < _bars.top + 16 || top + rect.height * zoom > bottom) {
      m.setEntry(1, 3, _bars.top + (bottom - _bars.top) * 0.3 - rect.top * zoom);
    }
    final left = rect.left * zoom + m.entry(0, 3);
    if (left < 0 || left + rect.width * zoom > view.width) {
      m.setEntry(0, 3, view.width / 2 - rect.center.dx * zoom);
    }
    await c.goTo(m);
  }

  Future<void> _openNotes({int tab = 0}) async {
    final notes = _notes;
    final outline = _outline;
    if (notes == null || outline == null) return;
    final action = await showNotesSheet(context, outline: outline, notes: notes.notes, initialTab: tab);
    if (!mounted || action == null) return;
    switch (action) {
      case GoToDest(:final dest):
        _goToDest(dest);
      case GoToPage(:final page):
        _goTo(page);
      case EditHighlight(:final highlight):
        _goTo(highlight.page);
        await _editHighlight(highlight);
      case RemoveBookmark(:final page):
        await notes.removeBookmark(page);
      case Export(:final kind):
        await notes.export(context, share: kind == ExportKind.share);
    }
  }

  Future<void> _toggleBookmark() async {
    final notes = _notes;
    if (notes == null) return;
    final adding = !notes.isBookmarked(_page);
    await notes.toggleBookmark(_page);
    if (adding) _snack(S.bookmarkAdded);
  }

  Future<void> _setPageColor(PageColor c) async {
    await widget.settings.setPageColor(c);
    setState(() {});
    _controller.invalidate();
  }

  Future<void> _openReader() async {
    final notes = _notes;
    if (!_ready || notes == null) return;
    final page = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          document: _controller.document,
          title: widget.doc.title,
          startPage: _page,
          settings: widget.settings,
          notes: notes,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
    if (page != null && page != _page) _goTo(page);
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
  }

  // UI

  @override
  Widget build(BuildContext context) {
    final colors = _colors;
    final searcher = _searcher;
    final notes = _notes;
    final safe = MediaQuery.viewPaddingOf(context);
    _bars = EdgeInsets.only(
      top: safe.top + kToolbarHeight,
      bottom: safe.bottom + (_drawing ? DrawingBar.height : _pageBarHeight),
    );
    final tool = _tool;
    return PopScope(
      canPop: !_searching && !_drawing,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_searching) _stopSearch();
        if (_drawing) _stopDrawing();
      },
      child: Scaffold(
        backgroundColor: colors.background,
        extendBody: _barsOver,
        extendBodyBehindAppBar: _barsOver,
        // The keyboard of a note or of the page number must not move the pages either.
        resizeToAvoidBottomInset: !_barsOver,
        appBar: _drawing
            ? _drawingAppBar()
            : _chrome
            ? (_searching ? _searchBar(searcher) : _appBar())
            : null,
        bottomNavigationBar: _drawing
            ? DrawingBar(
                tool: _tool,
                settings: widget.settings,
                onTool: (t) => setState(() => _tool = t),
                onChanged: () => setState(() {}),
              )
            : _chrome && !_searching && _pageCount > 0
            ? _pageBar()
            : null,
        body: PdfViewer.file(
          widget.doc.path,
          controller: _controller,
          initialPageNumber: _initialPage,
          passwordProvider: _askPassword,
          params: PdfViewerParams(
            backgroundColor: colors.background,
            // Sideways, each page fills the screen; downwards, pages keep the screen width.
            layoutStrategy: SequentialPagesLayout(
              scrollDirection: _horizontal ? Axis.horizontal : Axis.vertical,
              fitMode: _fit ? PdfFitMode.fit : PdfFitMode.none,
            ),
            normalizeMatrix: _fit ? null : _keepInside,
            // While drawing, one finger draws and two fingers move the page.
            panEnabled: !_drawing,
            textSelectionParams: PdfTextSelectionParams(enabled: !_drawing),
            paging: _paged ? const PdfPaging() : null,
            pageImageColorFilter: colors.filter,
            onViewerReady: _onReady,
            onPageChanged: _onPageChanged,
            pagePaintCallbacks: [_paintHighlights, _paintDrawings, ?searcher?.pageTextMatchPaintCallback],
            customizeContextMenuItems: _customizeMenu,
            onGeneralTap: _onTap,
            linkHandlerParams: _drawing ? null : PdfLinkHandlerParams(onLinkTap: _onLinkTap),
            matchTextColor: Colors.orange.withValues(alpha: 0.35),
            activeMatchTextColor: Colors.deepOrange.withValues(alpha: 0.55),
            viewerOverlayBuilder: (context, size, handleLinkTap) => [
              if (_drawing && notes != null)
                Positioned.fill(
                  child: DrawingLayer(
                    controller: _controller,
                    tool: tool,
                    argb: widget.settings.drawColor(tool ?? DrawTool.pen),
                    width: widget.settings.drawWidth(tool ?? DrawTool.pen),
                    night: widget.settings.pageColor == PageColor.night,
                    onLine: (page, points) => notes.addStroke(
                      page: page,
                      tool: tool!,
                      argb: widget.settings.drawColor(tool),
                      width: widget.settings.drawWidth(tool),
                      points: points,
                    ),
                    onErase: notes.eraseAt,
                    onEraseEnd: notes.endErase,
                  ),
                )
              else
                PageThumb(
                  controller: _controller,
                  margins: _fit ? EdgeInsets.zero : _bars,
                  track: _barsOver ? _bars : EdgeInsets.zero,
                  child: ValueListenableBuilder<bool>(
                  valueListenable: _thumb,
                  builder: (context, shown, child) => IgnorePointer(
                    ignoring: !shown,
                    child: AnimatedOpacity(
                      opacity: shown ? 1 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: child,
                    ),
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
                      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3)],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$_page',
                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSecondaryContainer),
                    ),
                  ),
                ),
              ),
            ],
            errorBannerBuilder: (context, error, stackTrace, documentRef) => Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline, size: 48, color: colors.ink),
                    const SizedBox(height: 12),
                    Text(S.loadFailed, textAlign: TextAlign.center, style: TextStyle(color: colors.ink)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _appBar() {
    final bookmarked = _notes?.isBookmarked(_page) ?? false;
    final color = widget.settings.pageColor;
    return AppBar(
      title: Text(widget.doc.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(tooltip: S.search, icon: const Icon(Icons.search), onPressed: _ready ? _startSearch : null),
        IconButton(
          tooltip: S.readingMode,
          icon: const Icon(Icons.chrome_reader_mode_outlined),
          onPressed: _ready ? _openReader : null,
        ),
        IconButton(
          tooltip: bookmarked ? S.bookmarkRemove : S.bookmarkAdd,
          icon: Icon(bookmarked ? Icons.bookmark : Icons.bookmark_border),
          onPressed: _ready ? _toggleBookmark : null,
        ),
        PopupMenuButton<String>(
          onSelected: (v) {
            switch (v) {
              case 'notes':
                _openNotes();
              case 'goto':
                _goToPageDialog();
              case 'pages':
                _openThumbnails();
              case 'paged':
                _togglePaged();
              case 'down':
                _setDir(ScrollDir.down);
              case 'right':
                _setDir(ScrollDir.right);
              case 'print':
                PdfActions.print(context, widget.library, widget.doc, password: _password);
              case 'save':
                PdfActions.save(context, widget.library, widget.doc, password: _password);
              case 'share':
                PdfActions.share(context, widget.library, widget.doc, password: _password);
              case 'normal':
                _setPageColor(PageColor.normal);
              case 'sepia':
                _setPageColor(PageColor.sepia);
              case 'night':
                _setPageColor(PageColor.night);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'save',
              child: ListTile(leading: const Icon(Icons.save_alt), title: Text(S.saveToFiles)),
            ),
            PopupMenuItem(
              value: 'share',
              child: ListTile(leading: const Icon(Icons.share_outlined), title: Text(S.share)),
            ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: 'notes',
              enabled: _ready,
              child: ListTile(leading: const Icon(Icons.toc), title: Text(S.contentsAndNotes)),
            ),
            PopupMenuItem(
              value: 'pages',
              enabled: _ready,
              child: ListTile(leading: const Icon(Icons.grid_view), title: Text(S.pages)),
            ),
            PopupMenuItem(
              value: 'goto',
              enabled: _ready,
              child: ListTile(leading: const Icon(Icons.pin_outlined), title: Text(S.goToPage)),
            ),
            PopupMenuItem(
              value: 'print',
              enabled: _ready,
              child: ListTile(leading: const Icon(Icons.print_outlined), title: Text(S.print)),
            ),
            const PopupMenuDivider(),
            PopupMenuItem(enabled: false, height: 32, child: Text(S.scrollDir)),
            CheckedPopupMenuItem(value: 'down', checked: !_horizontal, enabled: _ready, child: Text(S.scrollDown)),
            CheckedPopupMenuItem(value: 'right', checked: _horizontal, enabled: _ready, child: Text(S.scrollRight)),
            CheckedPopupMenuItem(value: 'paged', checked: _paged, enabled: _ready, child: Text(S.pagesMode)),
            const PopupMenuDivider(),
            PopupMenuItem(enabled: false, height: 32, child: Text(S.pageColor)),
            for (final (value, c, label) in [
              ('normal', PageColor.normal, S.colorNormal),
              ('sepia', PageColor.sepia, S.colorSepia),
              ('night', PageColor.night, S.colorNight),
            ])
              CheckedPopupMenuItem(value: value, checked: color == c, child: Text(label)),
          ],
        ),
      ],
    );
  }

  PreferredSizeWidget _drawingAppBar() {
    final notes = _notes;
    return AppBar(
      automaticallyImplyLeading: false,
      title: Text(S.draw),
      actions: [
        IconButton(
          tooltip: S.undo,
          icon: const Icon(Icons.undo),
          onPressed: notes != null && notes.canUndo ? notes.undoDrawing : null,
        ),
        IconButton(
          tooltip: S.redo,
          icon: const Icon(Icons.redo),
          onPressed: notes != null && notes.canRedo ? notes.redoDrawing : null,
        ),
        IconButton(
          tooltip: S.clearPage,
          icon: const Icon(Icons.delete_outline),
          onPressed: notes != null && notes.notes.strokesOn(_page).isNotEmpty ? _clearPage : null,
        ),
        const SizedBox(width: 4),
        FilledButton(onPressed: _stopDrawing, child: Text(S.done)),
        const SizedBox(width: 12),
      ],
    );
  }

  PreferredSizeWidget _searchBar(PdfTextSearchSession? s) {
    final count = s == null || !s.hasMatches ? 0 : s.matches.length;
    final current = s?.currentIndex;
    final String status;
    final typed = cleanQuery(_searchText.text);
    if (s == null || typed.isEmpty) {
      status = '';
    } else if (typed.length < 2) {
      status = S.searchMinChars;
    } else if (count == 0) {
      status = s.isSearching || (_searchDebounce?.isActive ?? false) ? S.searching : S.noMatches;
    } else {
      status = '${(current ?? 0) + 1}/$count${s.isSearching ? '…' : ''}';
    }
    return AppBar(
      leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: _stopSearch),
      title: TextField(
        controller: _searchText,
        focusNode: _searchFocus,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(hintText: S.searchHint, border: InputBorder.none),
        onChanged: _onSearchInput,
        onSubmitted: (_) => s?.goToNextMatch(),
      ),
      actions: [
        if (status.isNotEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(status, style: Theme.of(context).textTheme.bodySmall),
            ),
          ),
        IconButton(
          icon: const Icon(Icons.keyboard_arrow_up),
          onPressed: count > 0 ? () => s?.goToPrevMatch() : null,
        ),
        IconButton(
          icon: const Icon(Icons.keyboard_arrow_down),
          onPressed: count > 0 ? () => s?.goToNextMatch() : null,
        ),
      ],
    );
  }

  static const double _pageBarHeight = 56;

  Widget _pageBar() {
    final t = Theme.of(context);
    final shown = (_sliderValue ?? _page.toDouble()).round();
    return Material(
      color: t.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: _pageBarHeight,
          child: Row(
            children: [
              TextButton(
                onPressed: _goToPageDialog,
                child: Text(S.pageOf(shown, _pageCount), style: t.textTheme.labelLarge),
              ),
              Expanded(
                child: _pageCount > 1
                    ? Slider(
                        min: 1,
                        max: _pageCount.toDouble(),
                        value: (_sliderValue ?? _page.toDouble()).clamp(1, _pageCount.toDouble()),
                        onChanged: (v) => setState(() => _sliderValue = v),
                        onChangeEnd: (v) {
                          setState(() => _sliderValue = null);
                          _goTo(v.round());
                        },
                      )
                    : const SizedBox(),
              ),
              IconButton(tooltip: S.pages, icon: const Icon(Icons.grid_view), onPressed: _openThumbnails),
              IconButton(tooltip: S.contentsAndNotes, icon: const Icon(Icons.toc), onPressed: _openNotes),
              IconButton(tooltip: S.draw, icon: const Icon(Icons.draw_outlined), onPressed: _startDrawing),
            ],
          ),
        ),
      ),
    );
  }
}
