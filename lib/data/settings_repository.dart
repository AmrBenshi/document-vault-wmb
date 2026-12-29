import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/benchmark.dart';

class SettingsRepository {
  const SettingsRepository(this.preferences);

  final SharedPreferences preferences;
  static const _darkKey = 'vault.dark_mode';
  static const _benchmarkKey = 'vault.latest_benchmark.v1';

  static Future<SettingsRepository> open() async =>
      SettingsRepository(await SharedPreferences.getInstance());

  bool? get darkMode {
    try {
      return preferences.getBool(_darkKey);
    } catch (_) {
      return null;
    }
  }

  PipelineBenchmark? get benchmark {
    try {
      final raw = preferences.getString(_benchmarkKey);
      if (raw != null) {
        return PipelineBenchmark.fromJson(
          (jsonDecode(raw) as Map).cast<String, dynamic>(),
        );
      }
    } catch (_) {
      // Invalid or outdated preferences must not block vault startup.
    }
    return null;
  }

  Future<void> saveDarkMode(bool value) async {
    if (!await preferences.setBool(_darkKey, value)) {
      throw StateError('Could not save appearance settings.');
    }
  }

  Future<void> saveBenchmark(PipelineBenchmark value) async {
    if (!await preferences.setString(
      _benchmarkKey,
      jsonEncode(value.toJson()),
    )) {
      throw StateError('Could not save AI measurements.');
    }
  }
}
