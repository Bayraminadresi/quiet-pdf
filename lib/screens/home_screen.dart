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
    if (!widget.settings.languageChosen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _askLanguage());
    }
  }

  @override
  void dispose() {
    widget.opener.changes.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _askLanguage() async {
    final lang = await showDialog<AppLang>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => SimpleDialog(
        title: Text(S.languageTitle),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, AppLang.en),
            child: const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text(S.langEnglish)),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, AppLang.tr),
            child: const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text(S.langTurkish)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(S.languageText, style: Theme.of(ctx).textTheme.bodySmall),
          ),
        ],
      ),
    );
    await widget.settings.setLanguage(lang ?? AppLang.en);
    widget.onAppChanged();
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: widget.opener.pick,
        icon: const Icon(Icons.folder_open),
        label: Text(S.openPdf),
      ),
      body: docs.isEmpty ? _empty(context) : _list(context, docs),
    );
  }

  Widget _empty(BuildContext context) {
    final t = Theme.of(context);
    Widget tip(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: t.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: t.textTheme.bodyMedium)),
        ],
      ),
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 96),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.menu_book_outlined, size: 56, color: t.colorScheme.primary),
              const SizedBox(height: 16),
              Text(S.emptyTitle, style: t.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(S.emptyText, style: t.textTheme.bodyLarge),
              const SizedBox(height: 12),
              tip(Icons.wifi_off, S.tipOffline),
              tip(Icons.block, S.tipNoAds),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, List<RecentDoc> docs) {
    final t = Theme.of(context);
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: docs.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(S.recent, style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.primary)),
          );
        }
        final d = docs[i - 1];
        final notes = widget.library.cachedNotes(d.id);
        final parts = <String>[
          if (d.pageCount > 0) S.progress(d.lastPage, d.pageCount),
          _size(d.size),
          if (notes != null && !notes.isEmpty) S.notesCount(notes.highlights.length, notes.bookmarks.length),
        ];
        final progress = d.pageCount > 0 ? d.lastPage / d.pageCount : 0.0;
        return ListTile(
          leading: Icon(Icons.picture_as_pdf_outlined, size: 32, color: t.colorScheme.primary),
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
      },
    );
  }
}

String formatSize(int bytes) {
  if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
  return '$bytes B';
}

String _size(int bytes) => formatSize(bytes);
