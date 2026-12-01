import 'package:material_ui/material_ui.dart';

import '../strings.dart';

/// Gives the standard text menu items (Copy, Select all, Share…) the app's own language.
ContextMenuButtonItem localizeMenuItem(ContextMenuButtonItem item) {
  final label = switch (item.type) {
    ContextMenuButtonType.copy => S.copy,
    ContextMenuButtonType.selectAll => S.selectAll,
    ContextMenuButtonType.share => S.share,
    ContextMenuButtonType.lookUp => S.lookUp,
    ContextMenuButtonType.searchWeb => S.searchWeb,
    _ => null,
  };
  return label == null ? item : item.copyWith(label: label);
}
