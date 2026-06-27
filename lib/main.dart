import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_settings.dart';
import 'checkbox_formatter.dart';
import 'note_controller.dart';
import 's3_service.dart';
import 'settings_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.load();
  runApp(CannesApp(initialSettings: settings));
}

class CannesApp extends StatefulWidget {
  const CannesApp({super.key, required this.initialSettings});

  final AppSettings initialSettings;

  @override
  State<CannesApp> createState() => _CannesAppState();
}

class _CannesAppState extends State<CannesApp> {
  late AppSettings _settings = widget.initialSettings;
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'cannes',
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: ThemeMode.dark,
      home: _settings.isComplete
          ? HomeShell(
              // Keyed so the whole shell (and its controllers) rebuilds when
              // the connection settings change.
              key: ValueKey(_settingsSignature),
              settings: _settings,
              onEditSettings: _openSettings,
            )
          : WelcomeScreen(onConfigure: _openSettings),
    );
  }

  static const _background = Color(0xFF222733);

  ThemeData _theme(Brightness brightness) {
    final base = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF3A6EA5),
        brightness: brightness,
      ),
      useMaterial3: true,
    );
    return base.copyWith(
      scaffoldBackgroundColor: _background,
      textTheme: GoogleFonts.sairaTextTheme(base.textTheme),
    );
  }

  String get _settingsSignature =>
      '${_settings.bucket}|${_settings.region}|${_settings.prefix}|'
      '${_settings.accessKey}|${_settings.pollSeconds}';

  Future<void> _openSettings() async {
    final result = await _navigatorKey.currentState!.push<AppSettings>(
      MaterialPageRoute(
        builder: (_) => SettingsPage(initial: _settings),
      ),
    );
    if (result != null) setState(() => _settings = result);
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.onConfigure});

  final VoidCallback onConfigure;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('cannes',
                    style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 12),
                Text(
                  'Notes synced through your own S3 bucket. '
                  'Enter your bucket and IAM credentials to get started.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: onConfigure,
                  icon: const Icon(Icons.settings),
                  label: const Text('Configure S3'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One note page (Today / Backlog / Archive).
class _Page {
  const _Page(this.title, this.fileKey, this.icon, {this.addable = false});
  final String title;
  final String fileKey;
  final IconData icon;

  /// Whether this page shows the "+" FAB for adding checklist items.
  final bool addable;
}

const _pages = <_Page>[
  _Page('Today', 'today.txt', Icons.today, addable: true),
  _Page('Backlog', 'backlog.txt', Icons.inbox, addable: true),
  _Page('Archive', 'archive.txt', Icons.archive),
];

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.settings,
    required this.onEditSettings,
  });

  final AppSettings settings;
  final VoidCallback onEditSettings;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final S3Service _s3 = S3Service(widget.settings);
  late final List<NoteController> _controllers;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    final poll = Duration(seconds: widget.settings.pollSeconds);
    _controllers = [
      for (final p in _pages)
        NoteController(s3: _s3, fileKey: p.fileKey, pollInterval: poll),
    ];
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.save(); // best-effort flush of any pending edit
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 600;
    final page = _pages[_index];
    final body = NotePage(
      key: ValueKey(page.fileKey),
      title: page.title,
      controller: _controllers[_index],
    );
    final fab = page.addable
        ? FloatingActionButton(
            tooltip: 'Add item',
            onPressed: _controllers[_index].addChecklistItem,
            child: const Icon(Icons.add),
          )
        : null;

    if (wide) {
      return Scaffold(
        floatingActionButton: fab,
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              labelType: NavigationRailLabelType.all,
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: IconButton(
                      tooltip: 'Settings',
                      icon: const Icon(Icons.settings),
                      onPressed: widget.onEditSettings,
                    ),
                  ),
                ),
              ),
              destinations: [
                for (final p in _pages)
                  NavigationRailDestination(
                    icon: Icon(p.icon),
                    label: Text(p.title),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(page.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: widget.onEditSettings,
          ),
        ],
      ),
      floatingActionButton: fab,
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final p in _pages)
            NavigationDestination(icon: Icon(p.icon), label: p.title),
        ],
      ),
    );
  }
}

class NotePage extends StatelessWidget {
  const NotePage({
    super.key,
    required this.title,
    required this.controller,
  });

  final String title;
  final NoteController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        if (controller.loading) {
          return const Center(child: CircularProgressIndicator());
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (controller.error != null) _ErrorBanner(controller: controller),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true):
                        () => controller.moveItem(up: true),
                    const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true):
                        () => controller.moveItem(up: false),
                  },
                  child: TextField(
                    controller: controller.text,
                    focusNode: controller.focusNode,
                    inputFormatters: const [CheckboxNormalizer()],
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    keyboardType: TextInputType.multiline,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Write your ${title.toLowerCase()} notes…',
                    ),
                    style: GoogleFonts.robotoMono(height: 1.4, fontSize: 15),
                  ),
                ),
              ),
            ),
            _StatusBar(controller: controller),
          ],
        );
      },
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.controller});
  final NoteController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(Icons.cloud_off, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              controller.error!,
              style: TextStyle(color: scheme.onErrorContainer, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: controller.refresh,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.controller});
  final NoteController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, label) = _status();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 14, color: scheme.outline),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(color: scheme.outline, fontSize: 12)),
        ],
      ),
    );
  }

  (IconData, String) _status() {
    if (controller.saving) return (Icons.sync, 'Saving…');
    if (controller.dirty) return (Icons.edit, 'Editing…');
    return (Icons.cloud_done, 'Synced');
  }
}
