import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../models/notes.dart';
import '../strings.dart';

/// What the user chose in the contents & notes sheet.
sealed class NotesAction {}

class GoToDest extends NotesAction {
  final PdfDest dest;
  GoToDest(this.dest);
}

class GoToPage extends NotesAction {
  final int page;
  GoToPage(this.page);
}

class EditHighlight extends NotesAction {
  final Highlight highlight;
  EditHighlight(this.highlight);
}

class RemoveBookmark extends NotesAction {
  final int page;
  RemoveBookmark(this.page);
}

enum ExportKind { save, share }

class Export extends NotesAction {
  final ExportKind kind;
  Export(this.kind);
}

/// Tabs: contents (PDF outline), highlights, bookmarks.
Future<NotesAction?> showNotesSheet(
  BuildContext context, {
  required Future<List<PdfOutlineNode>> outline,
  required DocNotes notes,
  required int initialTab,
}) {
  return showModalBottomSheet<NotesAction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 1,
      builder: (ctx, scroll) => _NotesSheet(outline: outline, notes: notes, initialTab: initialTab, scroll: scroll),
    ),
  );
}

class _NotesSheet extends StatelessWidget {
  final Future<List<PdfOutlineNode>> outline;
  final DocNotes notes;
  final int initialTab;
  final ScrollController scroll;

  const _NotesSheet({required this.outline, required this.notes, required this.initialTab, required this.scroll});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return DefaultTabController(
      length: 3,
      initialIndex: initialTab,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TabBar(
                  tabs: [
                    Tab(text: S.contents),
                    Tab(text: S.highlights),
                    Tab(text: S.bookmarks),
                  ],
                ),
              ),
              PopupMenuButton<ExportKind>(
                tooltip: S.export,
                icon: const Icon(Icons.ios_share),
                onSelected: (k) => Navigator.pop(context, Export(k)),
                itemBuilder: (_) => [
                  PopupMenuItem(value: ExportKind.save, child: Text(S.exportSave)),
                  PopupMenuItem(value: ExportKind.share, child: Text(S.exportShare)),
                ],
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _contents(context),
                _highlights(context, t),
                _bookmarks(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(String text) => ListView(
    controller: scroll,
    children: [
      Padding(padding: const EdgeInsets.all(32), child: Text(text, textAlign: TextAlign.center)),
    ],
  );

  Widget _contents(BuildContext context) {
    return FutureBuilder<List<PdfOutlineNode>>(
      future: outline,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final flat = <(PdfOutlineNode, int)>[];
        void walk(List<PdfOutlineNode> nodes, int depth) {
          for (final n in nodes) {
            flat.add((n, depth));
            walk(n.children, depth + 1);
          }
        }

        walk(snap.data ?? const [], 0);
        if (flat.isEmpty) return _empty(S.noContents);
        return ListView.builder(
          controller: scroll,
          itemCount: flat.length,
          itemBuilder: (context, i) {
            final (n, depth) = flat[i];
            final dest = n.dest;
            return ListTile(
              dense: depth > 0,
              contentPadding: EdgeInsets.only(left: 16.0 + depth * 16, right: 16),
              title: Text(
                n.title.trim().isEmpty ? '—' : n.title.trim(),
                style: depth == 0 ? const TextStyle(fontWeight: FontWeight.w600) : null,
              ),
              trailing: dest == null ? null : Text('${dest.pageNumber}'),
              onTap: dest == null ? null : () => Navigator.pop(context, GoToDest(dest)),
            );
          },
        );
      },
    );
  }

  Widget _highlights(BuildContext context, ThemeData t) {
    final hs = notes.sorted;
    if (hs.isEmpty) return _empty(S.noHighlights);
    return ListView.separated(
      controller: scroll,
      itemCount: hs.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final h = hs[i];
        return ListTile(
          leading: Container(width: 6, height: 40, color: Color(h.color.argb)),
          title: Text(h.text, maxLines: 3, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            [S.page(h.page), if (h.note.trim().isNotEmpty) h.note.trim()].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.pop(context, EditHighlight(h)),
          ),
          onTap: () => Navigator.pop(context, GoToPage(h.page)),
        );
      },
    );
  }

  Widget _bookmarks(BuildContext context) {
    final bs = notes.sortedBookmarks;
    if (bs.isEmpty) return _empty(S.noBookmarks);
    return ListView.builder(
      controller: scroll,
      itemCount: bs.length,
      itemBuilder: (context, i) => ListTile(
        leading: const Icon(Icons.bookmark),
        title: Text(S.page(bs[i])),
        trailing: IconButton(
          tooltip: S.bookmarkRemove,
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context, RemoveBookmark(bs[i])),
        ),
        onTap: () => Navigator.pop(context, GoToPage(bs[i])),
      ),
    );
  }
}
