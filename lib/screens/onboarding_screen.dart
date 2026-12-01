import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/notes.dart';
import '../services/settings_service.dart';
import '../strings.dart';
import '../widgets/page_colors.dart';

/// First-run tour. Each page shows a small drawing of the feature it explains:
/// welcome and language, reading mode, highlights, page colors, privacy.
/// Also reachable from Settings.
class OnboardingScreen extends StatefulWidget {
  final SettingsService settings;
  final VoidCallback onDone;
  final VoidCallback onLanguageChanged;

  const OnboardingScreen({
    super.key,
    required this.settings,
    required this.onDone,
    required this.onLanguageChanged,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pages = PageController();
  int _index = 0;
  static const int _count = 5;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_index == _count - 1) {
      widget.onDone();
    } else {
      _pages.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    }
  }

  Future<void> _setLanguage(AppLang lang) async {
    await widget.settings.setLanguage(lang);
    widget.onLanguageChanged();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final last = _index == _count - 1;
    final pages = <_TourPage>[
      _TourPage(
        panel: scheme.primaryContainer,
        art: const _WelcomeArt(),
        title: S.welcomeTitle,
        text: S.welcomeText,
        extra: _languageChoice(scheme, theme),
      ),
      _TourPage(panel: scheme.secondaryContainer, art: const _ReflowArt(), title: S.tour1Title, text: S.tour1Text),
      _TourPage(panel: scheme.tertiaryContainer, art: const _HighlightArt(), title: S.tour2Title, text: S.tour2Text),
      _TourPage(panel: scheme.primaryContainer, art: const _PageColorsArt(), title: S.tour3Title, text: S.tour3Text),
      _TourPage(
        panel: scheme.secondaryContainer,
        art: const _PrivacyArt(),
        title: S.privacyTitle,
        text: S.privacyText,
      ),
    ];
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: AnimatedOpacity(
                    opacity: last ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: TextButton(onPressed: last ? null : widget.onDone, child: Text(S.tourSkip)),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: _count,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) => _buildPage(theme, scheme, pages[i]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 8, 20, 20),
              child: Row(
                children: [
                  for (var i = 0; i < _count; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _index ? 28 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _index ? scheme.primary : scheme.outlineVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  const Spacer(),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 52), padding: const EdgeInsets.symmetric(horizontal: 24)),
                    onPressed: _next,
                    iconAlignment: IconAlignment.end,
                    icon: Icon(last ? Icons.menu_book_outlined : Icons.arrow_forward),
                    label: Text(last ? S.tourStart : S.tourNext),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPage(ThemeData theme, ColorScheme scheme, _TourPage p) {
    return LayoutBuilder(
      builder: (context, c) {
        // The drawing takes what is left after the text, but never less than a third of the page.
        final textHeight = p.extra == null ? 190.0 : 250.0;
        final artHeight = math.max(c.maxHeight * 0.34, c.maxHeight - textHeight - 24);
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: artHeight,
                  width: double.infinity,
                  decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(32)),
                  padding: const EdgeInsets.all(24),
                  child: FittedBox(child: SizedBox(width: 280, height: 230, child: p.art)),
                ),
                const SizedBox(height: 28),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.title, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      Text(p.text, style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant, height: 1.45)),
                      if (p.extra != null) ...[const SizedBox(height: 16), p.extra!],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _languageChoice(ColorScheme scheme, ThemeData theme) {
    Widget option(AppLang lang, String label) {
      final selected = S.lang == lang;
      return Expanded(
        child: Material(
          color: selected ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: selected ? scheme.primary : Colors.transparent, width: 2),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _setLanguage(lang),
            child: SizedBox(
              height: 56,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    size: 20,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Text(label, style: theme.textTheme.titleMedium),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [option(AppLang.en, S.langEnglish), const SizedBox(width: 12), option(AppLang.tr, S.langTurkish)],
    );
  }
}

class _TourPage {
  final Color panel;
  final Widget art;
  final String title;
  final String text;
  final Widget? extra;
  const _TourPage({required this.panel, required this.art, required this.title, required this.text, this.extra});
}

// Drawings. Each one is laid out on a 280 x 230 canvas and scaled to fit its panel.

/// A text line in a drawing.
class _Line extends StatelessWidget {
  final double width;
  final double height;
  final Color color;
  final Color? highlight;
  const _Line(this.width, this.height, this.color, {this.highlight});

  @override
  Widget build(BuildContext context) {
    final line = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height / 2)),
    );
    if (highlight == null) return line;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: height * 0.5, vertical: height * 0.45),
      decoration: BoxDecoration(color: highlight, borderRadius: BorderRadius.circular(height * 0.4)),
      child: line,
    );
  }
}

/// A sheet of paper with text lines.
class _Sheet extends StatelessWidget {
  final double width;
  final double height;
  final Color paper;
  final Color ink;
  final List<double> lines;
  final double lineHeight;
  final double gap;
  final double radius;
  final Map<int, Color> highlights;
  const _Sheet({
    required this.width,
    required this.height,
    required this.paper,
    required this.ink,
    required this.lines,
    this.lineHeight = 5,
    this.gap = 7,
    this.radius = 10,
    this.highlights = const {},
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      padding: EdgeInsets.all(width * 0.11),
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, f) in lines.indexed) ...[
            if (i > 0) SizedBox(height: gap),
            _Line((width * 0.78) * f, lineHeight, ink.withValues(alpha: 0.75), highlight: highlights[i]),
          ],
        ],
      ),
    );
  }
}

class _WelcomeArt extends StatelessWidget {
  const _WelcomeArt();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(36),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: const CustomPaint(size: Size(140, 140), painter: _LogoPainter()),
        ),
        const SizedBox(height: 22),
        Text(
          S.appName,
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: scheme.onPrimaryContainer, letterSpacing: 0.3),
        ),
      ],
    );
  }
}

/// The app icon: indigo square, white page with a folded corner, text lines, one highlighted.
class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 108;
    canvas.scale(s);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 108, 108), const Radius.circular(28)),
      Paint()..color = const Color(0xFF3949AB),
    );
    final page = Path()
      ..moveTo(39, 30)
      ..lineTo(61, 30)
      ..lineTo(71, 40)
      ..lineTo(71, 78)
      ..quadraticBezierTo(71, 80, 69, 80)
      ..lineTo(39, 80)
      ..quadraticBezierTo(37, 80, 37, 78)
      ..lineTo(37, 32)
      ..quadraticBezierTo(37, 30, 39, 30)
      ..close();
    canvas.drawPath(page, Paint()..color = Colors.white);
    final fold = Path()
      ..moveTo(61, 30)
      ..lineTo(61, 38)
      ..quadraticBezierTo(61, 40, 63, 40)
      ..lineTo(71, 40)
      ..close();
    canvas.drawPath(fold, Paint()..color = const Color(0xFFC5CAE9));
    // Highlight under the third line, so the line stays crisp on top of it.
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(41.5, 58.5, 25, 6), const Radius.circular(1.5)),
      Paint()..color = const Color(0xFFFFD54F),
    );
    final ink = Paint()..color = const Color(0xFF3949AB);
    for (final r in const [
      Rect.fromLTWH(43, 47, 22, 3),
      Rect.fromLTWH(43, 54, 22, 3),
      Rect.fromLTWH(43, 61, 22, 3),
      Rect.fromLTWH(43, 68, 14, 3),
    ]) {
      canvas.drawRect(r, ink);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A tiny, crowded PDF page turning into large text on a phone.
class _ReflowArt extends StatelessWidget {
  const _ReflowArt();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const ink = Color(0xFF2B2B2B);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const _Sheet(
          width: 92,
          height: 124,
          paper: Colors.white,
          ink: ink,
          lineHeight: 2.6,
          gap: 4.2,
          radius: 6,
          lines: [1, 0.95, 1, 0.9, 1, 0.97, 0.6, 1, 0.93, 1, 0.8, 0.98, 1, 0.55],
        ),
        const SizedBox(width: 12),
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: scheme.onSecondaryContainer, shape: BoxShape.circle),
          child: Icon(Icons.arrow_forward, size: 22, color: scheme.secondaryContainer),
        ),
        const SizedBox(width: 12),
        Container(
          width: 112,
          height: 200,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(color: const Color(0xFF1F1F24), borderRadius: BorderRadius.circular(20)),
          child: Container(
            padding: const EdgeInsets.fromLTRB(11, 14, 11, 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const _Line(36, 6, Color(0xFF9E9E9E)),
                    const Spacer(),
                    Text('Aa', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: scheme.primary)),
                  ],
                ),
                const SizedBox(height: 14),
                for (final f in const [1.0, 0.86, 1.0, 0.7, 0.95, 0.6]) ...[
                  _Line(80 * f, 8, ink.withValues(alpha: 0.8)),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A page with two highlights and a note.
class _HighlightArt extends StatelessWidget {
  const _HighlightArt();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 20,
          top: 10,
          child: _Sheet(
            width: 200,
            height: 200,
            paper: Colors.white,
            ink: const Color(0xFF2B2B2B),
            lineHeight: 7,
            gap: 12,
            radius: 14,
            lines: const [1, 0.92, 0.75, 1, 0.88, 0.6, 0.95],
            highlights: {
              2: Color(HighlightColor.yellow.argb).withValues(alpha: 0.85),
              4: Color(HighlightColor.green.argb).withValues(alpha: 0.8),
            },
          ),
        ),
        Positioned(
          right: 6,
          bottom: 12,
          child: Material(
            elevation: 6,
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sticky_note_2_outlined, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text(S.demoNote, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          right: 18,
          top: 18,
          child: Column(
            children: [
              for (final c in HighlightColor.values) ...[
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Color(c.argb),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Three fanned pages: normal, sepia and night.
class _PageColorsArt extends StatelessWidget {
  const _PageColorsArt();

  @override
  Widget build(BuildContext context) {
    Widget page(PageColor c, double angle, double dx) {
      final colors = PageColors.of(c);
      return Transform.translate(
        offset: Offset(dx, 0),
        child: Transform.rotate(
          angle: angle,
          child: _Sheet(
            width: 112,
            height: 150,
            paper: colors.paper,
            ink: colors.ink,
            lineHeight: 5,
            gap: 9,
            lines: const [1, 0.9, 1, 0.7, 0.95, 0.85, 0.5],
          ),
        ),
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        page(PageColor.normal, -0.18, -70),
        page(PageColor.sepia, 0, 0),
        page(PageColor.night, 0.18, 70),
        const Positioned(
          right: 18,
          top: 6,
          child: Icon(Icons.dark_mode, size: 34, color: Color(0xFFFFD54F)),
        ),
      ],
    );
  }
}

/// A shield with the privacy promises around it.
class _PrivacyArt extends StatelessWidget {
  const _PrivacyArt();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget chip(IconData icon, String label) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: scheme.primary),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurface)),
        ],
      ),
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 104,
          height: 104,
          decoration: BoxDecoration(color: scheme.onSecondaryContainer, shape: BoxShape.circle),
          child: Icon(Icons.shield_outlined, size: 56, color: scheme.secondaryContainer),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            chip(Icons.wifi_off, S.chipNoInternet),
            chip(Icons.block, S.chipNoAds),
            chip(Icons.person_off_outlined, S.chipNoAccount),
            chip(Icons.code, S.chipOpenSource),
          ],
        ),
      ],
    );
  }
}
