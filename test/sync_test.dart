import 'dart:io';

import 'package:document_vault/data/database/app_database.dart';
import 'package:document_vault/data/repositories/category_repository.dart';
import 'package:document_vault/data/repositories/document_repository.dart';
import 'package:document_vault/data/sync/cloud_sync_store.dart';
import 'package:document_vault/data/sync/local_sync_store.dart';
import 'package:document_vault/data/sync/sync_engine.dart';
import 'package:document_vault/data/sync/sync_record.dart';
import 'package:document_vault/domain/models.dart';
import 'package:document_vault/presentation/viewmodels/sync_view_model.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

// Test-only server: identical per-record ordering and parent requirements.
class TestCloud implements CloudSyncStore {
  final records = <(SyncKind, String), SyncRecord>{};
  bool offline = false;
  bool failAfterWrite = false;
  Future<void> Function(SyncRecord)? beforePut;
  int reads = 0;

  @override
  Future<List<SyncRecord>> readAll() async {
    reads++;
    if (offline) throw StateError('Offline');
    return records.values.toList();
  }

  @override
  Future<void> putIfNewer(SyncRecord record) async {
    if (offline) throw StateError('Offline');
    await beforePut?.call(record);
    if (record.kind == SyncKind.document) {
      final parent = record.fields['category_id']! as String;
      if (!records.containsKey((SyncKind.category, parent))) {
        throw StateError('Server parent is missing.');
      }
    }
    final key = (record.kind, record.id);
    final old = records[key];
    if (old == null || record.compareTo(old) > 0) records[key] = record;
    if (failAfterWrite) offline = true;
  }
}

DocumentInput entry(
  String category, {
  String title = 'Paper',
  String path = '/local/page.img',
}) => (
  categoryId: category,
  title: title,
  extractedText: 'Neural networks',
  imageLocalPath: path,
  languageCode: 'en',
  inferenceTimeMs: 35,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Each simulated device uses its own independent in-memory executor.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase a, b;
  late CategoryRepository catsA, catsB;
  late DocumentRepository docsA, docsB;
  late LocalSyncStore storeA, storeB;
  late TestCloud cloud;
  late SyncEngine engineA, engineB;

  setUp(() {
    a = AppDatabase(NativeDatabase.memory());
    b = AppDatabase(NativeDatabase.memory());
    catsA = CategoryRepository(a);
    catsB = CategoryRepository(b);
    docsA = DocumentRepository(a);
    docsB = DocumentRepository(b);
    storeA = LocalSyncStore(a);
    storeB = LocalSyncStore(b);
    cloud = TestCloud();
    engineA = SyncEngine(storeA, cloud);
    engineB = SyncEngine(storeB, cloud);
  });

  tearDown(() async {
    await a.close();
    await b.close();
  });

  test(
    'Offline CRUD remains pending, reconnect uploads and another device pulls',
    () async {
      cloud.offline = true;
      final category = await catsA.create('Physics', '#123ABC');
      final id = await docsA.create(entry(category));
      await expectLater(engineA.synchronize(), throwsStateError);
      expect(await storeA.pendingCount(), 2);
      expect((await docsA.find(id))!.title, 'Paper');
      cloud.offline = false;
      expect(await engineA.synchronize(), 0);
      expect((await docsA.find(id))!.isSynced, isTrue);
      expect((await catsA.find(category))!.isSynced, isTrue);
      expect(cloud.records.length, 2);
      final remote = cloud.records[(SyncKind.document, id)]!;
      expect(remote.fields.containsKey('image_local_path'), isFalse);
      expect(remote.fields.containsKey('is_synced'), isFalse);
      expect(await engineB.synchronize(), 0);
      expect((await catsB.find(category))!.title, 'Physics');
      final imported = (await docsB.find(id))!;
      expect(imported.extractedText, 'Neural networks');
      expect(imported.inferenceTimeMs, 35);
      expect(imported.imageLocalPath, isEmpty);
      expect((await docsA.find(id))!.imageLocalPath, '/local/page.img');
    },
  );

  test('Remote edits propagate and local original images survive', () async {
    final category = await catsA.create('Physics', '#123ABC');
    final id = await docsA.create(entry(category));
    await engineA.synchronize();
    await engineB.synchronize();
    await docsB.update(
      id,
      entry(category, title: 'Edited elsewhere', path: ''),
    );
    await engineB.synchronize();
    await engineA.synchronize();
    final updated = (await docsA.find(id))!;
    expect(updated.title, 'Edited elsewhere');
    expect(updated.imageLocalPath, '/local/page.img');
    expect(updated.isSynced, isTrue);
    expect(await a.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
  });

  test(
    'Soft deletes propagate to all devices and cannot resurrect old versions',
    () async {
      final category = await catsA.create('Physics', '#123ABC');
      final id = await docsA.create(entry(category));
      await engineA.synchronize();
      await engineB.synchronize();
      await docsA.delete(id);
      await catsA.delete(category);
      await engineA.synchronize();
      await engineB.synchronize();
      expect(await docsB.list(), isEmpty);
      expect(await catsB.list(), isEmpty);
      expect(await storeB.pendingCount(), 0);
      expect(cloud.records[(SyncKind.document, id)]!.deleted, isTrue);
      expect(cloud.records[(SyncKind.category, category)]!.deleted, isTrue);
      expect(await a.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    },
  );

  test(
    'A newly created and deleted offline category keeps its parent tombstone',
    () async {
      final category = await catsA.create('Temporary', '#123ABC');
      final id = await docsA.create(entry(category));
      await docsA.delete(id);
      await catsA.delete(category);
      expect(await engineA.synchronize(), 0);
      expect(cloud.records[(SyncKind.category, category)]!.deleted, isTrue);
      expect(cloud.records[(SyncKind.document, id)]!.deleted, isTrue);
      expect(await engineB.synchronize(), 0);
      expect(await docsB.list(), isEmpty);
    },
  );

  test(
    'Edit during upload is never marked synced with an older version',
    () async {
      final category = await catsA.create('Physics', '#123ABC');
      final id = await docsA.create(entry(category));
      cloud.beforePut = (record) async {
        if (record.kind == SyncKind.document) {
          cloud.beforePut = null;
          await docsA.update(
            id,
            entry(category, title: 'Edited during upload'),
          );
        }
      };
      expect(await engineA.synchronize(), 1);
      final newest = (await docsA.find(id))!;
      expect(newest.title, 'Edited during upload');
      expect(newest.isSynced, isFalse);
      expect(await engineA.synchronize(), 0);
      expect(
        cloud.records[(SyncKind.document, id)]!.fields['title'],
        newest.title,
      );
    },
  );

  test(
    'A failed confirmation keeps changes pending and retry is idempotent',
    () async {
      final category = await catsA.create('Physics', '#123ABC');
      cloud.failAfterWrite = true;
      await expectLater(engineA.synchronize(), throwsStateError);
      expect((await catsA.find(category))!.isSynced, isFalse);
      cloud.failAfterWrite = false;
      cloud.offline = false;
      expect(await engineA.synchronize(), 0);
      expect(cloud.records.length, 1);
    },
  );

  test(
    'Concurrent category deletion never leaves an active document hidden',
    () async {
      final category = await catsA.create('Physics', '#123ABC');
      await engineA.synchronize();
      await engineB.synchronize();
      await catsA.delete(category);
      final id = await docsB.create(entry(category));
      await engineA.synchronize();
      await engineB.synchronize();
      expect((await catsB.find(category))!.isDeleted, isFalse);
      expect((await docsB.find(id))!.categoryId, category);
      await engineA.synchronize();
      expect(await catsA.find(category), isNotNull);
      expect(await docsA.find(id), isNotNull);
      expect(await b.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    },
  );

  test('Malformed or orphaned cloud data rolls back the merge', () async {
    final id = await catsA.create('Research', '#123ABC');
    final time = DateTime.now().microsecondsSinceEpoch;
    cloud.records[(SyncKind.document, 'orphan')] = SyncRecord(
      SyncKind.document,
      'orphan',
      {
        'title': 'Missing category',
        'category_id': 'missing',
        'extracted_text': '',
        'language_code': 'und',
        'inference_time_ms': 0,
        'created_at': time,
        'updated_at': time,
        'is_deleted': false,
      },
    );
    await expectLater(engineA.synchronize(), throwsFormatException);
    expect((await catsA.find(id))!.isSynced, isFalse);
    expect(await docsA.list(), isEmpty);
    expect(await a.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
  });

  test('Equal versions converge deterministically; deletion wins a tie', () {
    final one = SyncRecord(SyncKind.category, 'same', {
      'title': 'A',
      'color_hex': '#123ABC',
      'created_at': 1,
      'updated_at': 2,
      'is_deleted': false,
    });
    final two = SyncRecord(SyncKind.category, 'same', {
      ...one.fields,
      'title': 'B',
    });
    final tombstone = SyncRecord(SyncKind.category, 'same', {
      ...one.fields,
      'is_deleted': true,
    });
    expect(one.compareTo(two), -two.compareTo(one));
    expect(tombstone.compareTo(two), greaterThan(0));
  });

  test('Sync controller retries automatically on its periodic timer', () async {
    cloud.offline = true;
    await catsA.create('Physics', '#123ABC');
    final controller = SyncViewModel(
      engineA,
      pollInterval: const Duration(milliseconds: 800),
    );
    Future<void> waitFor(SyncStatus status) async {
      final end = DateTime.now().add(const Duration(seconds: 6));
      while (controller.status != status && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controller.status, status);
    }

    try {
      await waitFor(SyncStatus.retry);
      expect(controller.pendingCount, 1);
      cloud.offline = false;
      await waitFor(SyncStatus.upToDate);
      expect(controller.pendingCount, 0);
      expect(controller.lastSyncedAt, isNotNull);
    } finally {
      await controller.shutdown();
    }
  });

  test('Account databases are isolated and persist locally', () async {
    final folder = await Directory.systemTemp.createTemp('vault-scopes-');
    Future<void> checkAccount(String? uid, String title) async {
      final db = await AppDatabase.open(userId: uid, directory: folder);
      try {
        final cats = CategoryRepository(db);
        expect(
          await db.customSelect('SELECT * FROM categories').get(),
          isEmpty,
        );
        await cats.create(title, '#123ABC');
      } finally {
        await db.close();
      }
    }

    try {
      await checkAccount(null, 'Guest');
      await checkAccount('account-a', 'Private A');
      await checkAccount('account-b', 'Private B');
      for (final (uid, title) in [
        (null, 'Guest'),
        ('account-a', 'Private A'),
        ('account-b', 'Private B'),
      ]) {
        final db = await AppDatabase.open(userId: uid, directory: folder);
        try {
          final rows = await db
              .customSelect('SELECT title FROM categories')
              .get();
          expect(rows.single.read<String>('title'), title);
        } finally {
          await db.close();
        }
      }
    } finally {
      await folder.delete(recursive: true);
    }
  });
}
