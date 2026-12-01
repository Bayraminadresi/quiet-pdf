import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../models/notes.dart';
import '../reflow/page_text.dart';
import '../reflow/reflow.dart';
import '../services/doc_notes_controller.dart';
import '../services/settings_service.dart';
import '../strings.dart';
import '../widgets/highlight_sheet.dart';
import '../widgets/menu_labels.dart';
import '../widgets/page_colors.dart';

/// Reading mode: the text of the PDF, reflowed to fit the screen.
/// Pops with the page that was on screen, so page view can follow.
class ReaderScreen extends StatefulWidget {
  final PdfDocument document;
  final String title;
  final int startPage;
  final SettingsService settings;
  final DocNotesController notes;

  const ReaderScreen({
    super.key,
    required this.document,
    required this.title,
    required this.startPage,
    required this.settings,
    required this.notes,
  });

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _PageContent {
  final String fullText;
  final List<Paragraph> paragraphs;
  const _PageContent(this.fullText, this.paragraphs);
}

class _ReaderScreenState extends State<ReaderScreen> {
  final Key _centerKey = const ValueKey('start');
  final Map<int, Future<_PageContent>> _pages = {};
  final Map<int, GlobalKey> _blockKeys = {};
  late int _page = widget.startPage;
  bool _trackScheduled = false;

  int get _pageCount => widget.document.pages.length;
  PageColors get _colors => PageColors.of(widget.settings.pageColor);

  @override
  void initState() {
    super.initState();
    widget.notes.addListener(_onNotes);
    if (!widget.settings.readerTipShown) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showTip());
    }
  }

  @override
  void dispose() {
    widget.notes.removeListener(_onNotes);
    super.dispose();
  }

  void _onNotes() {
    if (mounted) setState(() {});
  }

  Future<void> _showTip() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(S.readingMode),
        content: Text(S.readingModeTip),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(S.gotIt))],
      ),
    );
    await widget.settings.setReaderTipShown();
  }

  Future<_PageContent> _load(int page) => _pages.putIfAbsent(page, () async {
    try {
      final text = await widget.document.pages[page - 1].loadStructuredText(ensureLoaded: true);
      return _PageContent(text.fullText, paragraphsFromPageText(text));
    } catch (_) {
      return const _PageContent('', []);
    }
  });

  /// Finds the page block at the top of the screen.
  void _scheduleTrack() {
    if (_trackScheduled) return;
    _trackScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _trackScheduled = false;
      if (!mounted) return;
      final top = MediaQuery.paddingOf(context).top + kToolbarHeight + 24;
      int? best;
      double bestTop = double.negativeInfinity;
      for (final e in _blockKeys.entries) {
        final box = e.value.currentContext?.findRenderObject();
        if (box is! RenderBox || !box.attached || !box.hasSize) continue;
        final y = box.localToGlobal(Offset.zero).dy;
        if (y <= top && y + box.size.height > top && y > bestTop) {
          best = e.key;
          bestTop = y;
        }
      }
      if (best != null && best != _page) setState(() => _page = best!);
    });
  }

  Future<void> _showTextOptions() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final s = widget.settings;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(S.textSize, style: Theme.of(ctx).textTheme.titleSmall),
                  Row(
                    children: [
                      const Text('A', style: TextStyle(fontSize: 14)),
                      Expanded(
                        child: Slider(
                          min: SettingsService.minTextSize,
                          max: SettingsService.maxTextSize,
                          divisions: (SettingsService.maxTextSize - SettingsService.minTextSize).round() ~/ 2,
                          value: s.textSize,
                          label: '${s.textSize.round()}',
                          onChanged: (v) async {
                            await s.setTextSize(v);
                            setLocal(() {});
                            setState(() {});
                          },
                        ),
                      ),
                      const Text('A', style: TextStyle(fontSize: 26)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(S.pageColor, style: Theme.of(ctx).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  SegmentedButton<PageColor>(
                    segments: [
                      ButtonSegment(value: PageColor.normal, label: Text(S.colorNormal)),
                      ButtonSegment(value: PageColor.sepia, label: Text(S.colorSepia)),
                      ButtonSegment(value: PageColor.night, label: Text(S.colorNight)),
                    ],
                    selected: {s.pageColor},
                    onSelectionChanged: (v) async {
                      await s.setPageColor(v.first);
                      setLocal(() {});
                      setState(() {});
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = _colors;
    final dark = widget.settings.pageColor == PageColor.night;
    final base = Theme.of(context);
    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: base.colorScheme.primary,
        brightness: dark ? Brightness.dark : Brightness.light,
        surface: colors.paper,
        onSurface: colors.ink,
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_page);
      },
      child: Theme(
        data: theme,
        child: Scaffold(
          backgroundColor: colors.paper,
          appBar: AppBar(
            backgroundColor: colors.paper,
            foregroundColor: colors.ink,
            title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [
              Center(
                child: Text(S.pageOf(_page, _pageCount), style: TextStyle(color: colors.ink.withValues(alpha: 0.7))),
              ),
              IconButton(tooltip: S.textSize, icon: const Icon(Icons.format_size), onPressed: _showTextOptions),
              IconButton(
                tooltip: S.pageMode,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                onPressed: () => Navigator.of(context).pop(_page),
              ),
            ],
          ),
          body: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              _scheduleTrack();
              return false;
            },
            child: CustomScrollView(
              center: _centerKey,
              slivers: [
                // Pages before the start page grow upwards.
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => _block(widget.startPage - 1 - i),
                    childCount: widget.startPage - 1,
                  ),
                ),
                SliverList(
                  key: _centerKey,
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => _block(widget.startPage + i),
                    childCount: _pageCount - widget.startPage + 1,
                  ),
                ),
                SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 48)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _block(int page) {
    final key = _blockKeys.putIfAbsent(page, GlobalKey.new);
    final colors = _colors;
    final size = widget.settings.textSize;
    return Center(
      key: key,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: FutureBuilder<_PageContent>(
            future: _load(page),
            builder: (context, snap) {
              final header = Padding(
                padding: const EdgeInsets.only(top: 20, bottom: 8),
                child: Row(
                  children: [
                    Expanded(child: Divider(color: colors.ink.withValues(alpha: 0.15))),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        '$page',
                        style: TextStyle(fontSize: 12, color: colors.ink.withValues(alpha: 0.5)),
                      ),
                    ),
                    Expanded(child: Divider(color: colors.ink.withValues(alpha: 0.15))),
                  ],
                ),
              );
              final content = snap.data;
              if (content == null) {
                // Rough height so the list does not jump much while text loads.
                return Column(children: [header, SizedBox(height: size * 12)]);
              }
              if (content.paragraphs.isEmpty) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    Text(
                      S.noTextOnPage,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontStyle: FontStyle.italic, color: colors.ink.withValues(alpha: 0.6)),
                    ),
                  ],
                );
              }
              final highlights = widget.notes.notes.onPage(page);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  for (final p in content.paragraphs)
                    Padding(
                      padding: EdgeInsets.only(bottom: size * 0.8, top: p.isHeading ? size * 0.4 : 0),
                      child: _paragraph(page, content, p, highlights),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _paragraph(int page, _PageContent content, Paragraph p, List<Highlight> highlights) {
    final colors = _colors;
    final size = widget.settings.textSize;
    final style = TextStyle(
      fontSize: p.isHeading ? size * 1.2 : size,
      height: p.isHeading ? 1.35 : 1.55,
      fontWeight: p.isHeading ? FontWeight.w700 : FontWeight.w400,
      color: colors.ink,
    );
    final night = widget.settings.pageColor == PageColor.night;

    // Group characters into runs with the same highlight.
    final spans = <TextSpan>[];
    Highlight? runHighlight;
    var runStart = 0;
    Highlight? highlightAt(int i) {
      final m = p.map[i];
      final at = m >= 0 ? m : (i > 0 ? p.map[i - 1] : -1);
      if (at < 0) return null;
      for (final h in highlights) {
        if (at >= h.start && at < h.end) return h;
      }
      return null;
    }

    void flush(int end) {
      if (end <= runStart) return;
      final h = runHighlight;
      spans.add(
        TextSpan(
          text: p.text.substring(runStart, end),
          style: h == null
              ? null
              : TextStyle(
                  backgroundColor: Color(h.color.argb).withValues(alpha: night ? 0.45 : 0.55),
                  color: night ? Colors.white : Colors.black,
                ),
        ),
      );
    }

    for (var i = 0; i < p.text.length; i++) {
      final h = highlights.isEmpty ? null : highlightAt(i);
      if (i == 0) {
        runHighlight = h;
        continue;
      }
      if (h?.id != runHighlight?.id) {
        flush(i);
        runStart = i;
        runHighlight = h;
      }
    }
    flush(p.text.length);

    return SelectableText.rich(
      TextSpan(style: style, children: spans),
      contextMenuBuilder: (context, state) => _menu(context, state, page, content, p),
    );
  }

  Widget _menu(BuildContext context, EditableTextState state, int page, _PageContent content, Paragraph p) {
    final sel = state.textEditingValue.selection;
    final items = <ContextMenuButtonItem>[];
    if (sel.isValid && !sel.isCollapsed) {
      final range = p.sourceRange(sel.start, sel.end);
      if (range != null) {
        Future<void> add({required bool withNote}) async {
          state.hideToolbar();
          state.userUpdateTextEditingValue(
            state.textEditingValue.copyWith(selection: TextSelection.collapsed(offset: sel.end)),
            SelectionChangedCause.toolbar,
          );
          final (s, e) = range;
          final h = await widget.notes.addHighlight(
            page: page,
            start: s,
            end: e,
            text: content.fullText.substring(s, e.clamp(s, content.fullText.length)),
          );
          if (h == null || !mounted) return;
          if (withNote) {
            final edit = await showHighlightSheet(this.context, h, focusNote: true);
            if (edit == null) return;
            if (edit.deleted) {
              await widget.notes.delete(h);
            } else {
              await widget.notes.replace(edit.updated!);
            }
          } else {
            ScaffoldMessenger.of(this.context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(S.highlightSaved), duration: const Duration(seconds: 2)));
          }
        }

        items.add(ContextMenuButtonItem(label: S.highlight, onPressed: () => add(withNote: false)));
        items.add(ContextMenuButtonItem(label: S.highlightNote, onPressed: () => add(withNote: true)));
      }
    }
    items.addAll(state.contextMenuButtonItems.map(localizeMenuItem));
    return AdaptiveTextSelectionToolbar.buttonItems(anchors: state.contextMenuAnchors, buttonItems: items);
  }
}
