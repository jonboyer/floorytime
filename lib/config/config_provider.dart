import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app_config.dart';
import '../state/floor_plan_provider.dart';

/// Loads the default config from the bundled asset file.
final defaultConfigProvider = FutureProvider<AppConfig>((ref) async {
  final jsonString =
      await rootBundle.loadString('assets/config/default_config.json');
  final json = jsonDecode(jsonString) as Map<String, dynamic>;
  return AppConfig.fromJson(json);
});

/// The effective config: asset defaults merged with per-document overrides.
///
/// Falls back to [const AppConfig()] while the asset is loading.
final configProvider = Provider<AppConfig>((ref) {
  final defaultConfig = ref.watch(defaultConfigProvider).maybeWhen(
        data: (config) => config,
        orElse: () => const AppConfig(),
      );
  final planConfig = ref.watch(floorPlanProvider.select((p) => p.config));
  return defaultConfig.overriddenBy(planConfig);
});
