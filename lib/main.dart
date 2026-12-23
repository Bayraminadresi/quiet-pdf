import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/library.dart';
import 'services/native_bridge.dart';
import 'services/opener.dart';
import 'services/pdf_fonts.dart';
import 'services/settings_service.dart';
import 'strings.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  final support = await getApplicationSupportDirectory();
  await PdfFonts.register(Directory(p.join(support.path, 'fonts-2.1.5')));
  final settings = SettingsService();
  await settings.load();
  final library = Library();
  await library.load();
  await library.preloadNotes();
  NativeBridge.docsDir = library.docsDir.path;
  runApp(QuietPdfApp(settings: settings, library: library));
}

class QuietPdfApp extends StatefulWidget {
  final SettingsService settings;
  final Library library;
  const QuietPdfApp({super.key, required this.settings, required this.library});

  @override
  State<QuietPdfApp> createState() => _QuietPdfAppState();
}

class _QuietPdfAppState extends State<QuietPdfApp> {
  late final Opener _opener = Opener(
    navigatorKey: navigatorKey,
    settings: widget.settings,
    library: widget.library,
  );

  @override
  void initState() {
    super.initState();
    // A PDF sent while the app is running.
    NativeBridge.listen(_opener.openPending);
    // A PDF that started the app.
    WidgetsBinding.instance.addPostFrameCallback((_) => _opener.openPending(NativeBridge.importIncoming()));
  }

  /// Rebuilds the whole app after a language or theme change.
  void _refresh() => setState(() {});

  ThemeData _theme(Brightness b) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3949AB), brightness: b),
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: S.appName,
      debugShowCheckedModeBanner: false,
      themeMode: widget.settings.themeMode,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: widget.settings.onboardingDone
          ? _home()
          : Builder(
              builder: (context) => OnboardingScreen(
                settings: widget.settings,
                onLanguageChanged: _refresh,
                onDone: () async {
                  await widget.settings.setOnboardingDone(true);
                  if (!context.mounted) return;
                  Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => _home()));
                },
              ),
            ),
    );
  }

  Widget _home() =>
      HomeScreen(settings: widget.settings, library: widget.library, opener: _opener, onAppChanged: _refresh);
}
