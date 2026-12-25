import 'package:material_ui/material_ui.dart';

import '../services/app_share.dart';
import '../services/library.dart';
import '../services/native_bridge.dart';
import '../services/settings_service.dart';
import '../strings.dart';
import 'home_screen.dart' show formatSize;
import 'onboarding_screen.dart';

class SettingsScreen extends StatefulWidget {
  final SettingsService settings;
  final Library library;
  final VoidCallback onAppChanged;

  const SettingsScreen({super.key, required this.settings, required this.library, required this.onAppChanged});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  SettingsService get _s => widget.settings;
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

  Widget _header(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );

  Widget _block(String title, Widget child) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(title), const SizedBox(height: 8), SizedBox(width: double.infinity, child: child)],
    ),
  );

  Future<void> _shareApp() async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.link),
              title: Text(S.shareAppLink),
              onTap: () => Navigator.pop(c, 0),
            ),
            ListTile(
              leading: const Icon(Icons.android),
              title: Text(S.shareAppApk),
              subtitle: Text(S.shareAppApkSub),
              onTap: () => Navigator.pop(c, 1),
            ),
          ],
        ),
      ),
    );
    try {
      if (choice == 0) await AppShare.shareLink();
      if (choice == 1) await AppShare.shareApk();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.shareFailed)));
    }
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

  void _changed() {
    widget.onAppChanged();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final usage = _usage;
    return Scaffold(
      appBar: AppBar(title: Text(S.settings)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          _header(S.language),
          _block(
            S.language,
            SegmentedButton<AppLang>(
              segments: const [
                ButtonSegment(value: AppLang.en, label: Text(S.langEnglish)),
                ButtonSegment(value: AppLang.tr, label: Text(S.langTurkish)),
              ],
              selected: {S.lang},
              onSelectionChanged: (v) async {
                await _s.setLanguage(v.first);
                _changed();
              },
            ),
          ),
          _header(S.appearance),
          _block(
            S.theme,
            SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(
                  value: ThemeMode.system,
                  icon: const Icon(Icons.brightness_auto_outlined),
                  label: Text(S.themeSystem),
                ),
                ButtonSegment(value: ThemeMode.light, icon: const Icon(Icons.light_mode_outlined), label: Text(S.themeLight)),
                ButtonSegment(value: ThemeMode.dark, icon: const Icon(Icons.dark_mode_outlined), label: Text(S.themeDark)),
              ],
              selected: {_s.themeMode},
              onSelectionChanged: (v) async {
                await _s.setThemeMode(v.first);
                _changed();
              },
            ),
          ),
          _block(
            S.pageColor,
            SegmentedButton<PageColor>(
              segments: [
                ButtonSegment(value: PageColor.normal, label: Text(S.colorNormal)),
                ButtonSegment(value: PageColor.sepia, label: Text(S.colorSepia)),
                ButtonSegment(value: PageColor.night, label: Text(S.colorNight)),
              ],
              selected: {_s.pageColor},
              onSelectionChanged: (v) async {
                await _s.setPageColor(v.first);
                setState(() {});
              },
            ),
          ),
          _header(S.reading),
          _block(
            S.scrollDir,
            SegmentedButton<ScrollDir>(
              segments: [
                ButtonSegment(value: ScrollDir.down, icon: const Icon(Icons.south), label: Text(S.dirDown)),
                ButtonSegment(value: ScrollDir.right, icon: const Icon(Icons.east), label: Text(S.dirRight)),
              ],
              selected: {_s.scrollDir},
              onSelectionChanged: (v) async {
                await _s.setScrollDir(v.first);
                setState(() {});
              },
            ),
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            secondary: const Icon(Icons.auto_stories_outlined),
            title: Text(S.pagedTitle),
            subtitle: Text(S.pagedSub),
            value: _s.paged,
            onChanged: (v) async {
              await _s.setPaged(v);
              setState(() {});
            },
          ),
          if (_s.paged)
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              secondary: const Icon(Icons.touch_app_outlined),
              title: Text(S.edgeTap),
              subtitle: Text(S.edgeTapSub),
              value: _s.edgeTap,
              onChanged: (v) async {
                await _s.setEdgeTap(v);
                setState(() {});
              },
            ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            secondary: const Icon(Icons.light_mode_outlined),
            title: Text(S.keepScreenOn),
            subtitle: Text(S.keepScreenOnSub),
            value: _s.keepScreenOn,
            onChanged: (v) async {
              await _s.setKeepScreenOn(v);
              setState(() {});
            },
          ),
          const SizedBox(height: 8),
          _block(
            S.readingModeText,
            Row(
              children: [
                const Text('A', style: TextStyle(fontSize: 14)),
                Expanded(
                  child: Slider(
                    min: SettingsService.minTextSize,
                    max: SettingsService.maxTextSize,
                    divisions: (SettingsService.maxTextSize - SettingsService.minTextSize).round() ~/ 2,
                    value: _s.textSize,
                    label: '${_s.textSize.round()}',
                    onChanged: (v) async {
                      await _s.setTextSize(v);
                      setState(() {});
                    },
                  ),
                ),
                const Text('A', style: TextStyle(fontSize: 26)),
              ],
            ),
          ),
          _header(S.storage),
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(usage == null ? '…' : S.storageText(formatSize(usage.$1), usage.$2)),
            subtitle: Text(S.storageWhy),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: Text(S.clearAll),
            onTap: _clearAll,
          ),
          _header(S.about),
          ListTile(
            leading: const Icon(Icons.slideshow_outlined),
            title: Text(S.showTour),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (c) => OnboardingScreen(
                  settings: _s,
                  onLanguageChanged: _changed,
                  onDone: () => Navigator.of(c).pop(),
                ),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.ios_share),
            title: Text(S.shareApp),
            onTap: _shareApp,
          ),
          ListTile(
            leading: const Icon(Icons.code),
            title: Text(S.sourceCode),
            subtitle: const Text(S.githubUrl),
            onTap: () => NativeBridge.openUrl(S.githubUrl),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(S.version),
            subtitle: const Text('${S.appVersion} · ${S.license}'),
          ),
        ],
      ),
    );
  }
}
