import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../models/notes.dart';
import '../models/search_text.dart';
import '../services/doc_notes_controller.dart';
import '../services/library.dart';
import '../services/native_bridge.dart';
import '../services/pdf_actions.dart';
import '../services/settings_service.dart';
import '../strings.dart';
import '../widgets/highlight_sheet.dart';
import '../widgets/menu_labels.dart';
import '../widgets/notes_sheet.dart';
import '../widgets/page_colors.dart';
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
  double? _sliderValue;
  Timer? _saveTimer;
  int _passwordAttempts = 0;

  /// The page number thumb on the right: always on with the bars, in full screen only while the page moves.
  final ValueNotifier<bool> _thumb = ValueNotifier(true);
  Timer? _thumbTimer;
  Offset _lastScroll = Offset.zero;
  DateTime _chromeChanged = DateTime.fromMillisecondsSinceEpoch(0);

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
    final searcher = PdfTextSearchSession(controller, useCompactText: true, contextLength: 0)
      ..addListener(_onSearchChanged);
    setState(() {
      _ready = true;
      _pageCount = document.pages.length;
      _searcher = searcher;
      _outline = document.loadOutline().catchError((_) => <PdfOutlineNode>[]);
      if (_page > _pageCount) _page = 1;
    });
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
    _chromeChanged = DateTime.now();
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
    // Hiding the bars resizes the view and may shift it; that is not scrolling.
    if (DateTime.now().difference(_chromeChanged) < const Duration(milliseconds: 400)) return;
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
    if (d.type != PdfViewerGeneralTapType.tap) return false;
    if (d.tapOn == PdfViewerPart.selectedText) return false;
    final h = _highlightAt(d.documentPosition);
    if (h != null) {
      _editHighlight(h);
      return true;
    }
    if (controller.textSelectionDelegate.hasSelectedText) return false;
    // Page by page: a tap near the left or right edge turns the page, like in a book.
    if (_paged && _ready) {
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

  void _onLinkTap(PdfLink link) {
    final dest = link.dest;
    if (dest != null) {
      _controller.goToDest(dest);
      return;
    }
    final url = link.url;
    if (url != null) NativeBridge.openUrl(url.toString());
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
          pageColor: widget.settings.pageColor,
        ),
      ),
    );
    if (page != null && mounted) _goTo(page);
  }

  Future<void> _print() async {
    final ok = await NativeBridge.printPdf(widget.doc.path, widget.doc.title);
    if (!ok && mounted) _snack(S.printFailed);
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

  void _goTo(int page) {
    if (!_ready) return;
    _controller.goToPage(pageNumber: page.clamp(1, _pageCount), anchor: PdfPageAnchor.top);
  }

  Future<void> _openNotes({int tab = 0}) async {
    final notes = _notes;
    final outline = _outline;
    if (notes == null || outline == null) return;
    final action = await showNotesSheet(context, outline: outline, notes: notes.notes, initialTab: tab);
    if (!mounted || action == null) return;
    switch (action) {
      case GoToDest(:final dest):
        _controller.goToDest(dest);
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
    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _searching) _stopSearch();
      },
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: _chrome ? (_searching ? _searchBar(searcher) : _appBar()) : null,
        bottomNavigationBar: _chrome && !_searching && _pageCount > 0 ? _pageBar() : null,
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
              fitMode: _horizontal || _paged ? PdfFitMode.fit : PdfFitMode.none,
            ),
            paging: _paged ? const PdfPaging() : null,
            pageImageColorFilter: colors.filter,
            onViewerReady: _onReady,
            onPageChanged: _onPageChanged,
            pagePaintCallbacks: [_paintHighlights, ?searcher?.pageTextMatchPaintCallback],
            customizeContextMenuItems: _customizeMenu,
            onGeneralTap: _onTap,
            linkHandlerParams: PdfLinkHandlerParams(onLinkTap: _onLinkTap),
            matchTextColor: Colors.orange.withValues(alpha: 0.35),
            activeMatchTextColor: Colors.deepOrange.withValues(alpha: 0.55),
            viewerOverlayBuilder: (context, size, handleLinkTap) => [
              PdfViewerScrollThumb(
                controller: _controller,
                orientation: ScrollbarOrientation.right,
                thumbSize: const Size(44, 28),
                thumbBuilder: (context, thumbSize, pageNumber, controller) => ValueListenableBuilder<bool>(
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
                      '${pageNumber ?? ''}',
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
                _print();
              case 'save':
                PdfActions.save(context, widget.doc);
              case 'share':
                PdfActions.share(context, widget.doc);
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

  Widget _pageBar() {
    final t = Theme.of(context);
    final shown = (_sliderValue ?? _page.toDouble()).round();
    return Material(
      color: t.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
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
            ],
          ),
        ),
      ),
    );
  }
}
