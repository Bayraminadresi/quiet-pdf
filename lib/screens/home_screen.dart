import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/search_text.dart';

import '../services/library.dart';
import '../services/opener.dart';
import '../services/pdf_actions.dart';
import '../services/settings_service.dart';
import '../strings.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final SettingsService settings;
  final Library library;
  final Opener opener;

  /// Language or theme changed: the whole app rebuilds.
  final VoidCallback onAppChanged;

  const HomeScreen({
    super.key,
    required this.settings,
    required this.library,
    required this.opener,
    required this.onAppChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Matches of the home search inside one file.
class _FileHits {
  final RecentDoc doc;
  final List<TextHit> hits;
  final int count;
  const _FileHits(this.doc, this.hits, this.count);
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;
  int _searchRun = 0;
  String _searched = '';
  final List<_FileHits> _inside = [];
  final List<RecentDoc> _unreadable = [];
  int _scanned = 0;
  int _toScan = 0;

  @override
  void initState() {
    super.initState();
    widget.opener.changes.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.opener.changes.removeListener(_onChanged);
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {});
    // The list changed (a file was opened or removed): refresh the results.
    final q = cleanQuery(_query.text);
    if (q.length >= 2) _startInsideSearch(q);
  }

  void _onQuery(String text) {
    _debounce?.cancel();
    final q = cleanQuery(text);
    if (q.length < 2) {
      _searchRun++;
      setState(() {
        _searched = '';
        _inside.clear();
        _unreadable.clear();
        _toScan = 0;
      });
      return;
    }
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 300), () => _startInsideSearch(q));
  }

  /// Searches the text of every listed file, one file after another.
  Future<void> _startInsideSearch(String q) async {
    final run = ++_searchRun;
    final docs = widget.library.docs;
    setState(() {
      _searched = q;
      _inside.clear();
      _unreadable.clear();
      _scanned = 0;
      _toScan = docs.length;
    });
    for (final d in docs) {
      final pages = await widget.library.textIndex.pages(d.id, d.path);
      if (!mounted || run != _searchRun) return;
      setState(() {
        _scanned++;
        if (pages == null) {
          _unreadable.add(d);
        } else {
          final (hits, count) = findInPages(pages, q);
          if (count > 0) _inside.add(_FileHits(d, hits, count));
        }
      });
    }
  }

  Future<void> _remove(RecentDoc doc) async {
    var withNotes = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(S.removeTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(S.removeText),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: withNotes,
                onChanged: (v) => setLocal(() => withNotes = v ?? false),
                title: Text(S.removeWithNotes),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(S.cancel)),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(S.remove)),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await widget.library.remove(doc.id, deleteNotes: withNotes);
    if (mounted) setState(() {});
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          settings: widget.settings,
          library: widget.library,
          onAppChanged: widget.onAppChanged,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final docs = widget.library.docs;
    return Scaffold(
      appBar: AppBar(
        title: const Text(S.appName),
        actions: [IconButton(tooltip: S.settings, icon: const Icon(Icons.settings_outlined), onPressed: _openSettings)],
      ),
      body: SafeArea(child: docs.isEmpty ? _empty(context) : _list(context, docs)),
    );
  }

  Widget _openButton() => FilledButton.icon(
    style: FilledButton.styleFrom(minimumSize: const Size(240, 56)),
    onPressed: widget.opener.pick,
    icon: const Icon(Icons.folder_open_outlined),
    label: Text(S.openPdf),
  );

  Widget _tips(ColorScheme scheme) => Card.filled(
    margin: EdgeInsets.zero,
    child: Column(
      children: [
        ListTile(leading: Icon(Icons.share_outlined, color: scheme.primary), title: Text(S.tipShare)),
        ListTile(leading: Icon(Icons.wifi_off, color: scheme.primary), title: Text(S.tipOffline)),
        ListTile(leading: Icon(Icons.block, color: scheme.primary), title: Text(S.tipNoAds)),
      ],
    ),
  );

  Widget _empty(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            children: [
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
                child: Icon(Icons.chrome_reader_mode_outlined, size: 56, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(height: 24),
              Text(S.homeTitle, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                S.homeText,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 28),
              _openButton(),
              const SizedBox(height: 28),
              _tips(scheme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, List<RecentDoc> docs) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final q = cleanQuery(_query.text);
    final searching = q.length >= 2;
    final folded = foldForSearch(q);
    final byName = searching ? [for (final d in docs) if (foldForSearch(d.name).contains(folded)) d] : docs;
    Widget header(String text) => Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
      child: Text(text, style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary)),
    );
    Widget docsCard(List<RecentDoc> list) => Card.filled(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, d) in list.indexed) ...[
            if (i > 0) Divider(height: 1, indent: 72, color: scheme.outlineVariant),
            _docTile(theme, scheme, d),
          ],
        ],
      ),
    );
    final scanning = _toScan > 0 && _scanned < _toScan;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            SearchBar(
              controller: _query,
              hintText: S.homeSearchHint,
              elevation: const WidgetStatePropertyAll(0),
              backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
              padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
              leading: Icon(Icons.search, color: scheme.onSurfaceVariant),
              trailing: [
                if (_query.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _query.clear();
                      _onQuery('');
                    },
                  ),
              ],
              onChanged: _onQuery,
            ),
            const SizedBox(height: 20),
            if (!searching) ...[
              Center(child: _openButton()),
              const SizedBox(height: 24),
              header(S.recent),
              docsCard(docs),
            ] else ...[
              if (byName.isNotEmpty) ...[header(S.resultFiles), docsCard(byName), const SizedBox(height: 20)],
              header(S.resultInside),
              if (scanning) ...[
                LinearProgressIndicator(value: _scanned / _toScan, minHeight: 3),
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 10),
                  child: Text(S.searchingFiles(_scanned, _toScan), style: theme.textTheme.bodySmall),
                ),
              ],
              for (final f in _inside) ...[_insideCard(theme, scheme, f), const SizedBox(height: 10)],
              if (!scanning && _searched == q && _inside.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(S.noResults, style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
                ),
              for (final d in _unreadable)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('${d.title}: ${S.unreadable}', style: theme.textTheme.bodySmall),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _insideCard(ThemeData theme, ColorScheme scheme, _FileHits f) {
    final more = f.count - f.hits.length;
    return Card.filled(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
              child: Icon(Icons.picture_as_pdf_outlined, size: 22, color: scheme.onPrimaryContainer),
            ),
            title: Text(f.doc.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: more > 0 ? Text(S.moreMatches(more)) : null,
            onTap: () => widget.opener.openRecent(f.doc, page: f.hits.first.page),
          ),
          for (final h in f.hits)
            InkWell(
              onTap: () => widget.opener.openRecent(f.doc, page: h.page),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(72, 2, 16, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        S.pageShort(h.page),
                        style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSecondaryContainer),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                          children: [
                            TextSpan(text: h.snippet.substring(0, h.matchStart)),
                            TextSpan(
                              text: h.snippet.substring(h.matchStart, h.matchEnd),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                                backgroundColor: const Color(0x66FFD54F),
                              ),
                            ),
                            TextSpan(text: h.snippet.substring(h.matchEnd)),
                          ],
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _docTile(ThemeData theme, ColorScheme scheme, RecentDoc d) {
    final notes = widget.library.cachedNotes(d.id);
    final parts = <String>[
      if (d.pageCount > 0) S.progress(d.lastPage, d.pageCount),
      formatSize(d.size),
      if (notes != null && !notes.isEmpty) 
        S.notesCount(notes.highlights.length, notes.bookmarks.length, notes.drawnPages.length),
    ];
    final progress = d.pageCount > 0 ? d.lastPage / d.pageCount : 0.0;
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
        child: Icon(Icons.picture_as_pdf_outlined, size: 22, color: scheme.onPrimaryContainer),
      ),
      title: Text(d.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 2),
          Text(parts.join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
          if (d.pageCount > 0) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(value: progress.clamp(0.0, 1.0), minHeight: 3),
            ),
          ],
        ],
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (v) => switch (v) {
          'save' => PdfActions.save(context, widget.library, d),
          'share' => PdfActions.share(context, widget.library, d),
          _ => _remove(d),
        },
        itemBuilder: (_) => [
          PopupMenuItem(value: 'save', child: Text(S.saveToFiles)),
          PopupMenuItem(value: 'share', child: Text(S.share)),
          PopupMenuItem(value: 'remove', child: Text(S.removeFromList)),
        ],
      ),
      onTap: () => widget.opener.openRecent(d),
    );
  }
}

String formatSize(int bytes) {
  if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
  return '$bytes B';
}

