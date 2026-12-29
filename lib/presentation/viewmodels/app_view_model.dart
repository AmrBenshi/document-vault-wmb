import 'package:material_ui/material_ui.dart';

import '../../data/benchmark_service.dart';
import '../../data/settings_repository.dart';
import '../../domain/benchmark.dart';

enum VaultTab { dashboard, scan, categories, settings }

class AppViewModel extends ChangeNotifier {
  AppViewModel([this.settings]) {
    final dark = settings?.darkMode;
    _themeMode = dark == null
        ? ThemeMode.system
        : dark
        ? ThemeMode.dark
        : ThemeMode.light;
    _benchmark = settings?.benchmark;
    if (settings == null) _settingsWarning = _unavailable;
  }

  final SettingsRepository? settings;
  static const _unavailable =
      'Settings storage unavailable. Changes cannot be restored after restart.';
  VaultTab _tab = VaultTab.dashboard;
  late ThemeMode _themeMode;
  PipelineBenchmark? _benchmark;
  Map<AiStage, int?>? _modelSizes;
  String? _settingsWarning;
  bool _disposed = false;

  VaultTab get tab => _tab;
  ThemeMode get themeMode => _themeMode;
  PipelineBenchmark? get benchmark => _benchmark;
  Map<AiStage, int?>? get modelSizes => _modelSizes;
  String? get settingsWarning => _settingsWarning;

  void selectTab(VaultTab value) {
    if (_tab == value) return;
    _tab = value;
    notifyListeners();
  }

  Future<void> setDarkMode(bool enabled) async {
    final mode = enabled ? ThemeMode.dark : ThemeMode.light;
    if (mode == _themeMode) return;
    _themeMode = mode;
    _settingsWarning = settings == null ? _unavailable : null;
    notifyListeners();
    try {
      await settings?.saveDarkMode(enabled);
    } catch (_) {
      _settingsWarning = 'Appearance could not be saved. Try again later.';
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> recordBenchmark(PipelineBenchmark value) async {
    _benchmark = value;
    _settingsWarning = settings == null ? _unavailable : null;
    if (!_disposed) notifyListeners();
    try {
      await settings?.saveBenchmark(value);
    } catch (_) {
      _settingsWarning = 'AI measurements could not be saved on this device.';
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> loadModelSizes() async {
    _modelSizes = await const BenchmarkService().modelAssetSizes();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
