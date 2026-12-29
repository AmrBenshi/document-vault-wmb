import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart' show MethodChannel;

class AppDatabase extends GeneratedDatabase {
  AppDatabase(super.executor);

  static Future<AppDatabase> open({
    String? userId,
    Directory? directory,
  }) async {
    if (userId != null && userId.trim().isEmpty) {
      throw ArgumentError('Invalid user ID.');
    }
    const storage = MethodChannel('document_vault/storage');
    final folder =
        directory ??
        Directory((await storage.invokeMethod<String>('databaseDirectory'))!);
    await folder.create(recursive: true);
    final scope = userId == null
        ? 'guest'
        : 'user_${base64Url.encode(utf8.encode(userId))}';
    final db = AppDatabase(
      NativeDatabase.createInBackground(File('${folder.path}/$scope.sqlite')),
    );
    try {
      await db.customSelect('SELECT 1').getSingle();
      return db;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];

  static const metadata = '''
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    is_synced INTEGER NOT NULL DEFAULT 0 CHECK(is_synced IN (0,1)),
    is_deleted INTEGER NOT NULL DEFAULT 0 CHECK(is_deleted IN (0,1))
  ''';

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement('''CREATE TABLE categories (
        category_id TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL CHECK(length(trim(title)) > 0),
        color_hex TEXT NOT NULL CHECK(length(color_hex)=7 AND substr(color_hex,1,1)='#' AND substr(color_hex,2) NOT GLOB '*[^0-9a-fA-F]*'),
        $metadata)''');
      await customStatement('''CREATE TABLE documents (
        doc_id TEXT PRIMARY KEY NOT NULL,
        category_id TEXT NOT NULL REFERENCES categories(category_id) ON DELETE RESTRICT,
        title TEXT NOT NULL CHECK(length(trim(title)) > 0),
        extracted_text TEXT NOT NULL,
        language_code TEXT NOT NULL,
        inference_time_ms INTEGER NOT NULL CHECK(inference_time_ms >= 0),
        image_local_path TEXT NOT NULL,
        $metadata)''');
      await customStatement(
        'CREATE INDEX documents_category ON documents(category_id,is_deleted)',
      );
      await customStatement(
        'CREATE INDEX documents_recent ON documents(is_deleted,created_at DESC)',
      );
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );

  // Subscribe before the first read so a concurrent write cannot be missed.
  Stream<T> observe<T>(String table, Future<T> Function() read) {
    return Stream<void>.multi((controller) {
      final subscription = tableUpdates(TableUpdateQuery.onTableName(table))
          .listen(
            (_) => controller.add(null),
            onError: controller.addError,
            onDone: controller.close,
          );
      controller.onCancel = subscription.cancel;
      controller.add(null);
    }).asyncMap((_) => read());
  }

  Future<void> write(String table, String sql, List<Object> values) async {
    await customStatement(sql, values);
    final count = await customSelect('SELECT changes() AS n').getSingle();
    if (count.read<int>('n') != 1) throw StateError('Record not found.');
    notifyUpdates({TableUpdate(table)});
  }
}
