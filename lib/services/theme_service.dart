import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeService extends ChangeNotifier {
  ThemeService();
  static final instance = ThemeService();
  static const preferenceKey = 'khidma.theme';
  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;
  Future<void> load() async {
    final stored = (await SharedPreferences.getInstance()).getString(
      preferenceKey,
    );
    _mode = ThemeMode.values.firstWhere(
      (value) => value.name == stored,
      orElse: () => ThemeMode.system,
    );
    notifyListeners();
  }

  Future<void> setMode(ThemeMode value) async {
    await (await SharedPreferences.getInstance()).setString(
      preferenceKey,
      value.name,
    );
    _mode = value;
    notifyListeners();
  }
}

/// A compact action for Profile's trailing app-bar position.
class ThemeToggleButton extends StatefulWidget {
  const ThemeToggleButton({super.key, this.service});
  final ThemeService? service;
  @override
  State<ThemeToggleButton> createState() => _ThemeToggleButtonState();
}

class _ThemeToggleButtonState extends State<ThemeToggleButton> {
  bool _saving = false;
  @override
  Widget build(BuildContext context) {
    final controller = widget.service ?? ThemeService.instance;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return IconButton(
          key: const ValueKey('profile-theme-toggle'),
          tooltip: dark ? 'Switch to light mode' : 'Switch to dark mode',
          icon: Icon(
            dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          ),
          onPressed: _saving
              ? null
              : () async {
                  setState(() => _saving = true);
                  try {
                    await controller.setMode(
                      dark ? ThemeMode.light : ThemeMode.dark,
                    );
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Unable to save appearance. Please try again.',
                          ),
                        ),
                      );
                    }
                  } finally {
                    if (mounted) setState(() => _saving = false);
                  }
                },
        );
      },
    );
  }
}
