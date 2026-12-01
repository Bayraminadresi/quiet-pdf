import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/notes.dart';
import '../strings.dart';

/// Result of editing a highlight: the updated highlight, or null when deleted.
class HighlightEdit {
  final Highlight? updated;
  const HighlightEdit(this.updated);
  bool get deleted => updated == null;
}

/// Bottom sheet to change a highlight's color and note, or delete it.
Future<HighlightEdit?> showHighlightSheet(BuildContext context, Highlight h, {bool focusNote = false}) {
  return showModalBottomSheet<HighlightEdit>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _HighlightSheet(highlight: h, focusNote: focusNote),
  );
}

class _HighlightSheet extends StatefulWidget {
  final Highlight highlight;
  final bool focusNote;
  const _HighlightSheet({required this.highlight, required this.focusNote});

  @override
  State<_HighlightSheet> createState() => _HighlightSheetState();
}

class _HighlightSheetState extends State<_HighlightSheet> {
  late HighlightColor _color = widget.highlight.color;
  late final TextEditingController _note = TextEditingController(text: widget.highlight.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, HighlightEdit(widget.highlight.copyWith(color: _color, note: _note.text.trim())));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final h = widget.highlight;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(S.editHighlight, style: t.textTheme.titleMedium),
                const Spacer(),
                Text(S.page(h.page), style: t.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Color(_color.argb).withValues(alpha: 0.25),
                border: Border(left: BorderSide(color: Color(_color.argb), width: 4)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(h.text, maxLines: 8, overflow: TextOverflow.ellipsis, style: t.textTheme.bodyMedium),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (final c in HighlightColor.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: _ColorDot(color: c, selected: c == _color, onTap: () => setState(() => _color = c)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _note,
              autofocus: widget.focusNote,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: S.note, hintText: S.noteHint, border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                IconButton(
                  tooltip: S.deleteHighlight,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => Navigator.pop(context, const HighlightEdit(null)),
                ),
                IconButton(
                  tooltip: S.copy,
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: h.text));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.copied)));
                  },
                ),
                const Spacer(),
                TextButton(onPressed: () => Navigator.pop(context), child: Text(S.cancel)),
                const SizedBox(width: 8),
                FilledButton(onPressed: _save, child: Text(S.save)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  final HighlightColor color;
  final bool selected;
  final VoidCallback onTap;
  const _ColorDot({required this.color, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return InkResponse(
      onTap: onTap,
      radius: 24,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Color(color.argb),
          shape: BoxShape.circle,
          border: Border.all(color: selected ? t.colorScheme.onSurface : Colors.transparent, width: 3),
        ),
        child: selected ? const Icon(Icons.check, size: 20, color: Colors.black87) : null,
      ),
    );
  }
}
