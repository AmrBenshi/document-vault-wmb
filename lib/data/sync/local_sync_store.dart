import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import 'sync_record.dart';

class LocalSyncStore {
  LocalSyncStore(this.db);
  final AppDatabase db;

  SyncRecord _record(SyncKind kind, QueryRow row) {
    final data = row.data;
    return SyncRecord(kind, row.read<String>(kind.idColumn), {
      ...data,
      'is_deleted': row.read<int>('is_deleted') == 1,
    });
  }

  Future<List<SyncRecord>> pending() async {
    final records = <SyncRecord>[];
    for (final kind in SyncKind.values) {
      final rows = await db
          .customSelect(
            'SELECT * FROM ${kind.collection} WHERE is_synced=0 ORDER BY updated_at',
          )
          .get();
      records.addAll(rows.map((row) => _record(kind, row)));
    }
    // Send parents before children; send category tombstones last.
    return [
      ...records.where((r) => r.kind == SyncKind.category && !r.deleted),
      ...records.where((r) => r.kind == SyncKind.document),
      ...records.where((r) => r.kind == SyncKind.category && r.deleted),
    ];
  }

  Future<int> pendingCount() async {
    final row = await db.customSelect('''
      SELECT (SELECT count(*) FROM categories WHERE is_synced=0) +
             (SELECT count(*) FROM documents WHERE is_synced=0) AS n
    ''').getSingle();
    return row.read<int>('n');
  }

  Future<void> mergeRemote(List<SyncRecord> remote) => db.transaction(() async {
    for (final kind in SyncKind.values) {
      final localRows = await db
          .customSelect('SELECT * FROM ${kind.collection}')
          .get();
      final rows = {
        for (final row in localRows) row.read<String>(kind.idColumn): row,
      };
      final incoming = remote.where((r) => r.kind == kind);
      final incomingIds = <String>{};
      for (final record in incoming) {
        if (!incomingIds.add(record.id)) {
          throw const FormatException('Duplicate cloud record.');
        }
        final row = rows[record.id];
        if (row == null) {
          await _upsert(record);
          continue;
        }
        final comparison = record.compareTo(_record(kind, row));
        if (comparison > 0) {
          await _upsert(record);
        } else {
          await _setSynced(kind, row, comparison == 0);
        }
      }
      // A server reset must not silently remove local documents.
      for (final entry in rows.entries) {
        if (!incomingIds.contains(entry.key)) {
          await _setSynced(kind, entry.value, false);
        }
      }
    }
    await _repairCategoryConflicts();
  });

  Future<void> _setSynced(SyncKind kind, QueryRow row, bool value) async {
    if ((row.read<int>('is_synced') == 1) == value) return;
    await db.write(
      kind.collection,
      'UPDATE ${kind.collection} SET is_synced=? WHERE ${kind.idColumn}=?',
      [value ? 1 : 0, row.read<String>(kind.idColumn)],
    );
  }

  Future<void> _upsert(SyncRecord record) async {
    final f = record.fields;
    final deleted = record.deleted ? 1 : 0;
    if (record.kind == SyncKind.category) {
      await db.write(
        'categories',
        '''
        INSERT INTO categories(category_id,title,color_hex,created_at,updated_at,is_deleted,is_synced)
        VALUES(?,?,?,?,?,?,1)
        ON CONFLICT(category_id) DO UPDATE SET title=excluded.title,
          color_hex=excluded.color_hex,created_at=excluded.created_at,
          updated_at=excluded.updated_at,is_deleted=excluded.is_deleted,is_synced=1
      ''',
        [
          record.id,
          f['title']!,
          f['color_hex']!,
          f['created_at']!,
          f['updated_at']!,
          deleted,
        ],
      );
    } else {
      final parent = await db
          .customSelect(
            'SELECT 1 FROM categories WHERE category_id=?',
            variables: [Variable.withString(f['category_id']! as String)],
          )
          .getSingleOrNull();
      if (parent == null) {
        throw const FormatException('Cloud document category is missing.');
      }
      // Only new downloads have an empty path; existing device images stay intact.
      await db.write(
        'documents',
        '''
        INSERT INTO documents(doc_id,category_id,title,extracted_text,language_code,
          inference_time_ms,image_local_path,created_at,updated_at,is_deleted,is_synced)
        VALUES(?,?,?,?,?,?,'',?,?,?,1)
        ON CONFLICT(doc_id) DO UPDATE SET category_id=excluded.category_id,
          title=excluded.title,extracted_text=excluded.extracted_text,
          language_code=excluded.language_code,inference_time_ms=excluded.inference_time_ms,
          created_at=excluded.created_at,updated_at=excluded.updated_at,
          is_deleted=excluded.is_deleted,is_synced=1
      ''',
        [
          record.id,
          f['category_id']!,
          f['title']!,
          f['extracted_text']!,
          f['language_code']!,
          f['inference_time_ms']!,
          f['created_at']!,
          f['updated_at']!,
          deleted,
        ],
      );
    }
  }

  // A concurrent category deletion cannot hide a still-active document.
  // Revive the parent and push the repair on the next sync pass.
  Future<void> _repairCategoryConflicts() async {
    final conflicts = await db.customSelect('''
      SELECT c.category_id,c.updated_at,MAX(d.updated_at) AS doc_updated_at
      FROM categories c JOIN documents d ON d.category_id=c.category_id
      WHERE c.is_deleted=1 AND d.is_deleted=0 GROUP BY c.category_id
    ''').get();
    for (final row in conflicts) {
      final next = math.max(
        DateTime.now().microsecondsSinceEpoch,
        math.max(row.read<int>('updated_at'), row.read<int>('doc_updated_at')) +
            1,
      );
      await db.write(
        'categories',
        '''
        UPDATE categories SET is_deleted=0,is_synced=0,updated_at=?
        WHERE category_id=?
      ''',
        [next, row.read<String>('category_id')],
      );
    }
  }
}
