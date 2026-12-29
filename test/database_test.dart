import 'dart:async';
import 'dart:io';

import 'package:document_vault/data/database/app_database.dart';
import 'package:document_vault/data/repositories/category_repository.dart';
import 'package:document_vault/data/repositories/document_repository.dart';
import 'package:document_vault/domain/models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

DocumentInput input(
  String category, {
  String title = 'Deep Learning',
  int latency = 12,
}) => (
  categoryId: category,
  title: title,
  extractedText: 'Vision 50% البحث',
  languageCode: 'en',
  inferenceTimeMs: latency,
  imageLocalPath: '/images/1.jpg',
);

void main() {
  group('SQLite', () {
    late AppDatabase db;
    late CategoryRepository categories;
    late DocumentRepository documents;
    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      categories = CategoryRepository(db);
      documents = DocumentRepository(db);
    });
    tearDown(() => db.close());

    test(
      'Live category and document CRUD, search and pending deletions',
      () async {
        final cats = StreamIterator(categories.watch());
        final docs = StreamIterator(documents.watch(search: 'vision'));
        try {
          await cats.moveNext();
          expect(cats.current, isEmpty);
          await docs.moveNext();
          expect(docs.current, isEmpty);
          final id = await categories.create('AI', '#123ABC');
          await cats.moveNext();
          expect(cats.current.single.id, id);
          await categories.update(id, 'Research', '#123456');
          await cats.moveNext();
          expect(cats.current.single.title, 'Research');
          final doc = await documents.create(input(id));
          await docs.moveNext();
          expect(docs.current.single.id, doc);
          expect((await documents.list(search: 'learning')).length, 1);
          expect((await documents.list(search: 'البحث')).length, 1);
          expect(await documents.list(search: '_'), isEmpty);
          expect(await documents.list(search: "' OR 1=1 --"), isEmpty);
          await db.customStatement('UPDATE documents SET is_synced=1');
          await documents.update(doc, input(id, title: 'Networks'));
          await docs.moveNext();
          expect(docs.current.single.title, 'Networks');
          expect((await documents.pending()).single.isSynced, isFalse);
          await expectLater(categories.delete(id), throwsStateError);
          await documents.delete(doc);
          await docs.moveNext();
          expect(docs.current, isEmpty);
          expect(await documents.find(doc), isNull);
          expect((await documents.pending()).single.isDeleted, isTrue);
          await categories.delete(id);
          await cats.moveNext();
          expect(cats.current, isEmpty);
          expect((await categories.pending()).single.isDeleted, isTrue);
          await expectLater(documents.create(input(id)), throwsStateError);
        } finally {
          await cats.cancel();
          await docs.cancel();
        }
      },
    );
    test('Constraints and foreign keys protect stored records', () async {
      final id = await categories.create('Books', '#123456');
      await expectLater(
        categories.create('Bad', 'orange'),
        throwsA(isA<SqliteException>()),
      );
      await expectLater(documents.create(input('missing')), throwsStateError);
      await expectLater(
        documents.create(input(id, latency: -1)),
        throwsA(isA<SqliteException>()),
      );
      final doc = await documents.create(input(id));
      await expectLater(
        db.customStatement('DELETE FROM categories'),
        throwsA(isA<SqliteException>()),
      );
      await expectLater(
        db.customStatement("UPDATE documents SET category_id='unknown'"),
        throwsA(isA<SqliteException>()),
      );
      expect((await documents.find(doc))!.categoryId, id);
    });
    test('Rollback and reassignment', () async {
      final a = await categories.create('A', '#112233');
      final b = await categories.create('B', '#223344');
      final doc = await documents.create(input(a));
      await expectLater(
        db.transaction(() async {
          await documents.delete(doc);
          throw StateError('Rollback');
        }),
        throwsStateError,
      );
      expect(await documents.find(doc), isNotNull);
      await documents.update(doc, input(b));
      await categories.delete(a);
      expect((await documents.find(doc))!.categoryId, b);
      expect(await categories.find(a), isNull);
    });
  });
  test('File survives restart and stays separate per account', () async {
    final dir = await Directory.systemTemp.createTemp('vault_test_');
    addTearDown(() => dir.delete(recursive: true));
    final first = await AppDatabase.open(directory: dir);
    final id = await CategoryRepository(first).create('AI', '#123ABC');
    final doc = await DocumentRepository(first).create(input(id));
    await first.close();
    final other = await AppDatabase.open(
      userId: 'test/account',
      directory: dir,
    );
    expect(await CategoryRepository(other).list(), isEmpty);
    await other.close();
    final reopened = await AppDatabase.open(directory: dir);
    try {
      expect(
        (await DocumentRepository(reopened).find(doc))!.imageLocalPath,
        '/images/1.jpg',
      );
      expect((await DocumentRepository(reopened).pending()).single.id, doc);
      expect(
        (await reopened.customSelect('PRAGMA integrity_check').getSingle())
            .data
            .values
            .single,
        'ok',
      );
      expect(
        await reopened.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );
    } finally {
      await reopened.close();
    }
  });
}
