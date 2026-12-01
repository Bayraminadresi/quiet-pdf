import 'package:material_ui/material_ui.dart';

import '../services/settings_service.dart';

/// Colors for PDF pages and reading mode in each [PageColor].
class PageColors {
  final Color paper;
  final Color ink;
  final Color background;

  /// Applied to rendered PDF pages; null keeps the original colors.
  final ColorFilter? filter;

  const PageColors({required this.paper, required this.ink, required this.background, this.filter});

  static PageColors of(PageColor c) => switch (c) {
    PageColor.normal => const PageColors(
      paper: Color(0xFFFFFFFF),
      ink: Color(0xFF1F1F1F),
      background: Color(0xFFE6E6E6),
    ),
    // White becomes warm paper, black stays dark brown.
    PageColor.sepia => const PageColors(
      paper: Color(0xFFF4ECD8),
      ink: Color(0xFF3B2F22),
      background: Color(0xFFE0D5BC),
      filter: ColorFilter.matrix(<double>[
        0.957, 0, 0, 0, 0, //
        0, 0.925, 0, 0, 0, //
        0, 0, 0.847, 0, 0, //
        0, 0, 0, 1, 0, //
      ]),
    ),
    // Inverted brightness: white pages become dark grey, text becomes light grey.
    PageColor.night => const PageColors(
      paper: Color(0xFF1C1C1E),
      ink: Color(0xFFD6D6D6),
      background: Color(0xFF000000),
      filter: ColorFilter.matrix(<double>[
        -0.83, 0, 0, 0, 240, //
        0, -0.83, 0, 0, 240, //
        0, 0, -0.83, 0, 240, //
        0, 0, 0, 1, 0, //
      ]),
    ),
  };
}

String pageColorLabel(PageColor c, {required String normal, required String sepia, required String night}) =>
    switch (c) {
      PageColor.normal => normal,
      PageColor.sepia => sepia,
      PageColor.night => night,
    };
