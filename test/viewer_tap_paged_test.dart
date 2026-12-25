import 'support/tap_cases.dart';

void main() => tapCases(const {
  'page by page, down': {'paged': true},
  'page by page, right': {'paged': true, 'scroll_dir': 'right'},
});
