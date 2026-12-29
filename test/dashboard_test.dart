import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:document_vault/data/database/app_database.dart';
import 'package:document_vault/data/repositories/category_repository.dart';
import 'package:document_vault/data/repositories/document_repository.dart';
import 'package:document_vault/data/scan_service.dart';
import 'package:document_vault/domain/models.dart';
import 'package:document_vault/main.dart' show vaultApp;
import 'package:document_vault/presentation/viewmodels/vault_view_model.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

DocumentInput entry(
  String category, {
  required String title,
  String text = 'Research text',
  String path = '',
  int time = 0,
}) => (
  categoryId: category,
  title: title,
  extractedText: text,
  imageLocalPath: path,
  languageCode: path.isEmpty ? 'und' : 'en',
  inferenceTimeMs: time,
);

Future<void> waitFor(VaultViewModel model, bool Function() ready) async {
  if (ready()) return;
  final done = Completer<void>();
  void listener() {
    if (ready() && !done.isCompleted) done.complete();
  }

  model.addListener(listener);
  try {
    await done.future.timeout(const Duration(seconds: 5));
  } finally {
    model.removeListener(listener);
  }
}

const png =
    'iVBORw0KGgoAAAANSUhEUgAAAB4AAAAoCAIAAABmcd1FAAAAK0lEQVR4nO3MQQEAAAQEMPRveiWk4LUFWCepG3P0qtVqtVqtVqvVarX6sV5sFQMR+PHuGgAAAABJRU5ErkJggg==';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Dashboard uses active records and measures only scanned documents',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final categories = CategoryRepository(db);
      final docs = DocumentRepository(db);
      final a = await categories.create('Physics', '#123ABC');
      final b = await categories.create('Biology', '#123456');
      await docs.create(entry(a, title: 'Waves', path: '/a.img', time: 200));
      final zero = await docs.create(
        entry(a, title: 'Particles', path: '/b.img'),
      );
      await docs.create(entry(b, title: 'Manual notes'));
      final removed = await docs.create(
        entry(b, title: 'Old scan', path: '/c.img', time: 900),
      );
      await docs.delete(removed);
      final model = VaultViewModel(db);
      try {
        await waitFor(model, () => !model.loading);
        expect(model.statistics, (
          documentCount: 3,
          categoryCount: 2,
          scanCount: 2,
          averageInferenceMs: 100.0,
        ));
        model.setSearchQuery('waves');
        expect(model.visibleDocuments.single.title, 'Waves');
        expect(model.statistics.documentCount, 3);
        expect(model.documentsPerCategory, {a: 2, b: 1});
        await docs.delete(zero);
        await waitFor(model, () => model.statistics.documentCount == 2);
        expect(model.statistics.averageInferenceMs, 200.0);
        final wave = model.visibleDocuments.single;
        await docs.delete(wave.id);
        await waitFor(model, () => model.statistics.scanCount == 0);
        expect(model.statistics.averageInferenceMs, isNull);
        expect(model.visibleDocuments, isEmpty);
        expect(model.statistics.documentCount, 1);
      } finally {
        model.dispose();
        await db.close();
      }
    },
  );

  test(
    'Search is literal, case-insensitive, and refreshed by SQLite streams',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final category = await CategoryRepository(db)
          .create('Research', '#123ABC');
      final docs = DocumentRepository(db);
      final id = await docs.create(
        entry(category, title: 'Neural Networks', text: 'Résumé 50% البحث'),
      );
      final model = VaultViewModel(db);
      try {
        await waitFor(model, () => !model.loading);
        for (final term in ['  NEURAL ', 'RÉSUMÉ', '50%', 'البحث']) {
          model.setSearchQuery(term);
          expect(model.visibleDocuments.single.id, id);
        }
        for (final term in ['_', '%not present%', "' OR 1=1 --", 'biology']) {
          model.setSearchQuery(term);
          expect(model.visibleDocuments, isEmpty);
        }
        await docs.update(
          id,
          entry(category, title: 'Biology notes', text: 'Edited'),
        );
        await waitFor(model, () => model.visibleDocuments.isNotEmpty);
        expect(model.visibleDocuments.single.id, id);
        await docs.delete(id);
        await waitFor(model, () => model.documents!.isEmpty);
        expect(model.visibleDocuments, isEmpty);
        model.setSearchQuery('  ');
        expect(model.isSearching, isFalse);
      } finally {
        model.dispose();
        await db.close();
      }
    },
  );

  test(
    'Scan save copies original image and editing preserves AI metadata',
    () async {
      final root = await Directory.systemTemp.createTemp('phase5_scan_');
      final image = await File('${root.path}/capture.png')
          .writeAsBytes(base64Decode(png));
      const storage = MethodChannel('document_vault/storage');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(storage, (_) async => root.path);
      final db = AppDatabase(NativeDatabase.memory());
      final categories = CategoryRepository(db);
      final a = await categories.create('Physics', '#123ABC');
      final b = await categories.create('Mathematics', '#234567');
      final docs = DocumentRepository(db);
      final model = VaultViewModel(db);
      try {
        await waitFor(model, () => !model.loading);
        final scan = ScanResult(
          image.path,
          'Wave motion',
          'en',
          0.95,
          'Physics',
          70,
          20,
          10,
        );
        await model.saveDocument(null, 'Wave motion', scan.text, a, scan: scan);
        final saved = (await docs.list()).single;
        expect(saved.inferenceTimeMs, 100);
        expect(saved.languageCode, 'en');
        expect(saved.imageLocalPath, isNot(image.path));
        final persisted = File(saved.imageLocalPath);
        await image.delete();
        expect(await persisted.readAsBytes(), base64Decode(png));
        await db.customStatement('UPDATE documents SET is_synced=1');
        await model.saveDocument(saved, 'Corrected title', 'Corrected text', b);
        final edited = (await docs.find(saved.id))!;
        expect(edited.title, 'Corrected title');
        expect(edited.extractedText, 'Corrected text');
        expect(edited.categoryId, b);
        expect(edited.createdAt, saved.createdAt);
        expect(edited.imageLocalPath, saved.imageLocalPath);
        expect(edited.languageCode, 'en');
        expect(edited.inferenceTimeMs, 100);
        expect(edited.isSynced, isFalse);
      } finally {
        messenger.setMockMethodCallHandler(storage, null);
        model.dispose();
        await db.close();
        await root.delete(recursive: true);
      }
    },
  );

  testWidgets('Dashboard search, statistics, and original image viewer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase(NativeDatabase.memory());
    late String documentId;
    late String categoryB;
    late Directory directory;
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('phase5_ui_');
      final image = await File('${directory.path}/page.img')
          .writeAsBytes(base64Decode(png));
      final categories = CategoryRepository(db);
      final a = await categories.create('Physics', '#123ABC');
      categoryB = await categories.create('Mathematics', '#234567');
      final docs = DocumentRepository(db);
      documentId = await docs.create(
        entry(
          a,
          title: 'Waves',
          text: 'Particle oscillations',
          path: image.path,
          time: 120,
        ),
      );
      await docs.create(entry(categoryB, title: 'Manual notes'));
    });
    addTearDown(() => directory.delete(recursive: true));
    await tester.pumpWidget(vaultApp(db));
    await tester.pumpAndSettle();

    String metric(String name) =>
        tester.widget<Text>(find.byKey(ValueKey(name))).data!;
    expect(metric('total-documents'), '2');
    expect(metric('total-categories'), '2');
    expect(metric('average-latency'), '120.0 ms');
    final search = find.byKey(const ValueKey('document-search'));
    await tester.enterText(search, '  OSCILLATIONS ');
    await tester.pumpAndSettle();
    expect(find.text('Search results (1)'), findsOneWidget);
    expect(metric('total-documents'), '2');
    await tester.enterText(search, 'missing');
    await tester.pumpAndSettle();
    expect(find.text('No matching documents'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Recent documents'), findsOneWidget);
    await tester.enterText(search, 'waves');
    await tester.pumpAndSettle();
    // Hide the keyboard before scrolling to the matched row.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    Future<void> tapVisible(Finder finder) async {
      await tester.ensureVisible(finder.last);
      await tester.pumpAndSettle();
      await tester.tap(finder.last);
      await tester.pumpAndSettle();
    }

    await tapVisible(find.text('Waves'));
    expect(find.text('Original image'), findsOneWidget);
    expect(find.text('Detected language: en'), findsOneWidget);
    expect(find.text('AI processing time: 120 ms'), findsOneWidget);
    await tapVisible(find.text('View full image'));
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tapVisible(find.byTooltip('Close image'));
    await tester.enterText(find.byType(TextFormField).first, 'Wave mechanics');
    await tester.enterText(
      find.byType(TextFormField).last,
      'Updated extracted text',
    );
    final dropdown = find.byType(DropdownButtonFormField<String>);
    await tapVisible(dropdown);
    await tapVisible(find.text('Mathematics'));
    await tapVisible(find.text('Save document'));
    expect(find.text('No matching documents'), findsOneWidget);
    await tester.enterText(search, 'mechanics');
    await tester.pumpAndSettle();
    expect(find.text('Wave mechanics'), findsOneWidget);
    await tester.runAsync(() async {
      final result = (await DocumentRepository(db).find(documentId))!;
      expect(result.categoryId, categoryB);
      expect(result.extractedText, 'Updated extracted text');
      expect(result.inferenceTimeMs, 120);
      expect(await File(result.imageLocalPath).exists(), isTrue);
    });
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
