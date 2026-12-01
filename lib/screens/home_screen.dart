import 'package:material_ui/material_ui.dart';

import '../services/library.dart';
import '../services/opener.dart';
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

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    widget.opener.changes.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.opener.changes.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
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
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Center(child: _openButton()),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(S.recent, style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary)),
            ),
            Card.filled(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (i, d) in docs.indexed) ...[
                    if (i > 0) Divider(height: 1, indent: 72, color: scheme.outlineVariant),
                    _docTile(theme, scheme, d),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _docTile(ThemeData theme, ColorScheme scheme, RecentDoc d) {
    final notes = widget.library.cachedNotes(d.id);
    final parts = <String>[
      if (d.pageCount > 0) S.progress(d.lastPage, d.pageCount),
      formatSize(d.size),
      if (notes != null && !notes.isEmpty) S.notesCount(notes.highlights.length, notes.bookmarks.length),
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
        onSelected: (_) => _remove(d),
        itemBuilder: (_) => [PopupMenuItem(value: 'remove', child: Text(S.removeFromList))],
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

