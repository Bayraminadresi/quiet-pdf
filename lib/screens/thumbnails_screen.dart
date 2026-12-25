import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../services/settings_service.dart';
import '../strings.dart';
import '../widgets/page_colors.dart';

/// All pages as small pictures. Tapping one pops with its page number.
class ThumbnailsScreen extends StatefulWidget {
  final PdfDocument document;
  final int currentPage;
  final Set<int> bookmarks;
  final Set<int> drawnPages;
  final PageColor pageColor;

  const ThumbnailsScreen({
    super.key,
    required this.document,
    required this.currentPage,
    required this.bookmarks,
    required this.drawnPages,
    required this.pageColor,
  });

  @override
  State<ThumbnailsScreen> createState() => _ThumbnailsScreenState();
}

class _ThumbnailsScreenState extends State<ThumbnailsScreen> {
  static const double _spacing = 12;
  static const double _labelHeight = 26;
  ScrollController? _scroll;

  int get _count => widget.document.pages.length;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = PageColors.of(widget.pageColor);
    return Scaffold(
      appBar: AppBar(title: Text('${S.pages} · $_count')),
      body: LayoutBuilder(
        builder: (context, c) {
          final columns = (c.maxWidth / 130).floor().clamp(3, 6);
          final cellWidth = (c.maxWidth - _spacing * (columns + 1)) / columns;
          // Most pages are portrait; A4 is 1 : 1.414.
          final cellHeight = cellWidth * 1.414 + _labelHeight;
          final row = (widget.currentPage - 1) ~/ columns;
          // Start with the current page near the top.
          _scroll ??= ScrollController(
            initialScrollOffset: (row * (cellHeight + _spacing) - cellHeight * 0.5).clamp(0, double.infinity),
          );
          return GridView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(_spacing),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: _spacing,
              crossAxisSpacing: _spacing,
              childAspectRatio: cellWidth / cellHeight,
            ),
            itemCount: _count,
            itemBuilder: (context, i) {
              final page = i + 1;
              final current = page == widget.currentPage;
              Widget picture = PdfPageView(
                document: widget.document,
                pageNumber: page,
                maximumDpi: 72,
                backgroundColor: Colors.white,
              );
              final filter = colors.filter;
              if (filter != null) picture = ColorFiltered(colorFilter: filter, child: picture);
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => Navigator.pop(context, page),
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: colors.background,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: current ? scheme.primary : scheme.outlineVariant,
                            width: current ? 3 : 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            picture,
                            if (widget.drawnPages.contains(page))
                              Positioned(
                                bottom: 2,
                                right: 4,
                                child: Icon(Icons.draw_outlined, size: 20, color: scheme.primary),
                              ),
                            if (widget.bookmarks.contains(page))
                              Positioned(
                                top: 0,
                                right: 4,
                                child: Icon(Icons.bookmark, size: 22, color: scheme.primary),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(
                      height: _labelHeight,
                      child: Center(
                        child: Text(
                          '$page',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: current ? FontWeight.w700 : FontWeight.w400,
                            color: current ? scheme.primary : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
