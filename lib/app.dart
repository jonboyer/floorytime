import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'state/theme_provider.dart';
import 'theme/floorplan_colors.dart';
import 'ui/screens/editor_screen.dart';

class FloorytimeApp extends ConsumerWidget {
  const FloorytimeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp(
      title: 'Floorytime',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: const EditorScreen(),
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF8B7355),
      brightness: brightness,
    );
    return ThemeData.from(colorScheme: colorScheme).copyWith(
      extensions: [FloorplanColors.fromBrightness(brightness)],
    );
  }
}
