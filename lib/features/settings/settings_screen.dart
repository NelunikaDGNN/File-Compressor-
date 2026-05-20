import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/compress_settings.dart';
import '../../main.dart';

// ✅ Provider so compress screens can read default settings
final defaultSettingsProvider = StateProvider<CompressSettings>((ref) {
  return CompressSettings(); // overridden on load
});

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _defaultQuality = 85;
  OutputFormat _defaultFormat = OutputFormat.jpeg;
  bool _darkMode = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _defaultQuality = prefs.getInt('default_quality') ?? 85;
      _defaultFormat = OutputFormat.values[prefs.getInt('default_format') ?? 0];
      _darkMode = prefs.getBool('dark_mode') ?? false;
    });

    // ✅ Sync defaultSettingsProvider so compress screens use saved defaults
    ref.read(defaultSettingsProvider.notifier).state = CompressSettings(
      quality: _defaultQuality,
      outputFormat: _defaultFormat,
    );
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('default_quality', _defaultQuality);
    await prefs.setInt('default_format', _defaultFormat.index);
    await prefs.setBool('dark_mode', _darkMode);

    // ✅ Update defaultSettingsProvider live
    ref.read(defaultSettingsProvider.notifier).state = CompressSettings(
      quality: _defaultQuality,
      outputFormat: _defaultFormat,
    );

    _showSnackBar('Settings saved');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      ),
      body: ListView(
        children: [
          // ✅ Dark mode toggle updates theme instantly via provider
          SwitchListTile(
            title: const Text('Dark Mode'),
            subtitle: const Text('Enable dark theme'),
            value: _darkMode,
            onChanged: (value) {
              setState(() {
                _darkMode = value;
              });
              // ✅ Updates MaterialApp theme immediately
              ref.read(themeModeProvider.notifier).state =
                  value ? ThemeMode.dark : ThemeMode.light;
              _saveSettings();
            },
          ),
          const Divider(),
          ListTile(
            title: const Text('Default Quality'),
            subtitle: Text('$_defaultQuality%'),
            trailing: SizedBox(
              width: 200,
              child: Slider(
                value: _defaultQuality.toDouble(),
                min: 1,
                max: 100,
                divisions: 99,
                onChanged: (value) {
                  setState(() {
                    _defaultQuality = value.toInt();
                  });
                  _saveSettings();
                },
              ),
            ),
          ),
          ListTile(
            title: const Text('Default Output Format'),
            trailing: DropdownButton<OutputFormat>(
              value: _defaultFormat,
              items: OutputFormat.values.map((format) {
                return DropdownMenuItem(
                  value: format,
                  child: Text(format.toString().split('.').last.toUpperCase()),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _defaultFormat = value;
                  });
                  _saveSettings();
                }
              },
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.info_outline, color: Colors.blue),
            title: const Text('About'),
            subtitle: const Text('Image Compressor v1.0.0'),
            onTap: _showAboutDialog,
          ),
        ],
      ),
    );
  }

  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (context) => AboutDialog(
        applicationName: 'Image Compressor',
        applicationVersion: '1.0.0',
        applicationLegalese: '© 2024 Image Compressor App',
        children: const [
          SizedBox(height: 16),
          Text('A powerful image compression app with:'),
          SizedBox(height: 8),
          Text('• Quality slider (1-100%)'),
          Text('• Batch compression'),
          Text('• Format conversion (JPEG/PNG/WebP)'),
          Text('• Target file size mode'),
          Text('• Compression history'),
        ],
      ),
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 1)),
    );
  }
}