import 'package:material_ui/material_ui.dart';

import '../services/library.dart';
import '../services/native_bridge.dart';
import '../services/settings_service.dart';
import '../strings.dart';
import 'home_screen.dart' show formatSize;

class SettingsScreen extends StatefulWidget {
  final SettingsService settings;
  final Library library;
  final VoidCallback onAppChanged;

  const SettingsScreen({super.key, required this.settings, required this.library, required this.onAppChanged});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  (int, int)? _usage;

  @override
  void initState() {
    super.initState();
    _loadUsage();
  }

  Future<void> _loadUsage() async {
    final u = await widget.library.storageUsage();
    if (mounted) setState(() => _usage = u);
  }

  Future<void> _setLanguage(AppLang lang) async {
    await widget.settings.setLanguage(lang);
    widget.onAppChanged();
    setState(() {});
  }

  Future<void> _setTheme(ThemeMode mode) async {
    await widget.settings.setThemeMode(mode);
    widget.onAppChanged();
    setState(() {});
  }

  Future<void> _clearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(S.clearAllTitle),
        content: Text(S.clearAllText),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(S.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(S.delete)),
        ],
      ),
    );
    if (ok != true) return;
    await widget.library.clearAll();
    await _loadUsage();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.cleared)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(text, style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.primary)),
    );
    final usage = _usage;
    return Scaffold(
      appBar: AppBar(title: Text(S.settings)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          header(S.language),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SegmentedButton<AppLang>(
              segments: const [
                ButtonSegment(value: AppLang.en, label: Text(S.langEnglish)),
                ButtonSegment(value: AppLang.tr, label: Text(S.langTurkish)),
              ],
              selected: {S.lang},
              onSelectionChanged: (s) => _setLanguage(s.first),
            ),
          ),
          header(S.appearance),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(S.theme, style: t.textTheme.bodyMedium),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(value: ThemeMode.system, label: Text(S.themeSystem)),
                ButtonSegment(value: ThemeMode.light, label: Text(S.themeLight)),
                ButtonSegment(value: ThemeMode.dark, label: Text(S.themeDark)),
              ],
              selected: {widget.settings.themeMode},
              onSelectionChanged: (s) => _setTheme(s.first),
            ),
          ),
          header(S.storage),
          ListTile(
            title: Text(usage == null ? '…' : S.storageText(formatSize(usage.$1), usage.$2)),
            subtitle: Text(S.storageWhy),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _clearAll,
                icon: const Icon(Icons.delete_outline),
                label: Text(S.clearAll),
              ),
            ),
          ),
          header(S.privacy),
          ListTile(leading: const Icon(Icons.wifi_off), title: Text(S.privacyText)),
          header(S.about),
          ListTile(title: Text(S.version), trailing: const Text(S.appVersion)),
          ListTile(
            title: Text(S.sourceCode),
            subtitle: const Text(S.githubUrl),
            trailing: const Icon(Icons.open_in_new, size: 20),
            onTap: () => NativeBridge.openUrl(S.githubUrl),
          ),
          ListTile(title: Text(S.licenseLabel), trailing: const Text(S.license)),
        ],
      ),
    );
  }
}
