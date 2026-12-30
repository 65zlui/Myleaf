import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/responsive_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep decoded image memory bounded (default is 100 MB / 1000 images).
  PaintingBinding.instance.imageCache
    ..maximumSize = 64
    ..maximumSizeBytes = 16 << 20;
  runApp(const ProviderScope(child: MyleafApp()));
}

class MyleafApp extends StatefulWidget {
  const MyleafApp({super.key});

  @override
  State<MyleafApp> createState() => _MyleafAppState();
}

class _MyleafAppState extends State<MyleafApp> {
  ThemeMode _themeMode = ThemeMode.light;

  void _toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'myleaf',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF66BB6A),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: ResponsiveShell(
        isDark: _themeMode == ThemeMode.dark,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}
