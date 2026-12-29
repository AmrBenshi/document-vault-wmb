import 'package:document_vault/data/benchmark_service.dart';
import 'package:document_vault/data/database/app_database.dart';
import 'package:document_vault/data/scan_service.dart';
import 'package:document_vault/data/settings_repository.dart';
import 'package:document_vault/domain/benchmark.dart';
import 'package:document_vault/main.dart' show vaultApp;
import 'package:document_vault/presentation/viewmodels/app_view_model.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final sample = PipelineBenchmark(
  measuredAt: DateTime(2026, 12, 28, 12),
  ocr: const StageMeasurement(
    latencyMs: 120,
    beforePssKiB: 102400,
    activePssKiB: 112640,
  ),
  language: const StageMeasurement(
    latencyMs: 15,
    beforePssKiB: 112640,
    activePssKiB: 110592,
  ),
  classification: const StageMeasurement(latencyMs: 3),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Theme choice and last measurements survive a new ViewModel', () async {
    final store = await SettingsRepository.open();
    final initial = AppViewModel(store);
    expect(initial.themeMode, ThemeMode.system);
    await initial.setDarkMode(true);
    await initial.recordBenchmark(sample);
    initial.dispose();

    final restored = AppViewModel(await SettingsRepository.open());
    expect(restored.themeMode, ThemeMode.dark);
    expect(restored.benchmark!.totalMs, 138);
    expect(restored.benchmark!.ocr.deltaPssKiB, 10240);
    expect(restored.benchmark!.language.deltaPssKiB, -2048);
    expect(restored.benchmark!.classification.deltaPssKiB, isNull);
    await restored.setDarkMode(false);
    restored.dispose();
    final next = AppViewModel(await SettingsRepository.open());
    expect(next.themeMode, ThemeMode.light);
    next.dispose();
  });

  test('Malformed settings do not block startup', () async {
    SharedPreferences.setMockInitialValues({
      'vault.dark_mode': 'bad',
      'vault.latest_benchmark.v1': 'not json',
    });
    final store = await SettingsRepository.open();
    expect(store.darkMode, isNull);
    expect(store.benchmark, isNull);
  });

  test('Benchmark restores all stage metrics without document data', () {
    final restored = PipelineBenchmark.fromJson(sample.toJson());
    expect(restored.ocr.latencyMs, 120);
    expect(restored.language.deltaPssKiB, -2048);
    expect(restored.classification.activePssKiB, isNull);
    expect(restored.measuredAt, sample.measuredAt);
    expect(restored.toJson().keys, {
      'measuredAt',
      'ocr',
      'language',
      'classification',
    });
  });

  test('Native PSS is sampled before and while a stage is active', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var calls = 0;
    messenger.setMockMethodCallHandler(BenchmarkService.channel, (call) async {
      expect(call.method, 'processPssKiB');
      return calls++ == 0 ? 1000 : 1250;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(BenchmarkService.channel, null),
    );
    final result = await measureStage((sampleActive) async {
      await sampleActive();
      return 'done';
    });
    expect(result.value, 'done');
    expect(result.measurement.beforePssKiB, 1000);
    expect(result.measurement.activePssKiB, 1250);
    expect(result.measurement.deltaPssKiB, 250);
    expect(calls, 2);
  });

  test('Unavailable native measurements do not fail processing', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(BenchmarkService.channel, (call) async {
      throw PlatformException(code: 'unavailable');
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(BenchmarkService.channel, null),
    );
    final result = await measureStage((sampleActive) async {
      await sampleActive();
      return 42;
    });
    expect(result.value, 42);
    expect(result.measurement.deltaPssKiB, isNull);
  });

  testWidgets('Settings display real stored metrics and restore light/dark', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = await SettingsRepository.open();
    await store.saveBenchmark(sample);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      BenchmarkService.channel,
      (call) async => {'ocr': 1000000, 'language': 300000},
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(BenchmarkService.channel, null),
    );

    await tester.pumpWidget(
      vaultApp(AppDatabase(NativeDatabase.memory()), settings: store),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Last complete scan · 138 ms'), findsOneWidget);
    expect(find.text('120 ms'), findsOneWidget);
    expect(find.text('+10.00 MiB'), findsOneWidget);
    expect(find.text('-2.00 MiB'), findsOneWidget);
    expect(find.text('INT8'), findsOneWidget);
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(store.darkMode, isTrue);
    expect(
      Theme.of(tester.element(find.byType(Switch))).brightness,
      Brightness.dark,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      vaultApp(AppDatabase(NativeDatabase.memory()), settings: store),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Switch))).brightness,
      Brightness.dark,
    );
    expect(tester.takeException(), isNull);
  });
}
