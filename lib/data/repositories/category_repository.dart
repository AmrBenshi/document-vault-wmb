import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models.dart';
import '../database/app_database.dart';

class CategoryRepository {
  CategoryRepository(this.db);
  final AppDatabase db;

  Category _map(QueryRow row) => (
    id: row.read<String>('category_id'),
    title: row.read<String>('title'),
    colorHex: row.read<String>('color_hex'),
    createdAt: DateTime.fromMicrosecondsSinceEpoch(
      row.read<int>('created_at'),
      isUtc: true,
    ),
    updatedAt: DateTime.fromMicrosecondsSinceEpoch(
      row.read<int>('updated_at'),
      isUtc: true,
    ),
    isSynced: row.read<int>('is_synced') == 1,
    isDeleted: row.read<int>('is_deleted') == 1,
  );

  Future<List<Category>> list() => db
      .customSelect(
        'SELECT * FROM categories WHERE is_deleted=0 ORDER BY title COLLATE NOCASE,category_id',
      )
      .map(_map)
      .get();
  Stream<List<Category>> watch() => db.observe('categories', list);
  Future<List<Category>> pending() => db
      .customSelect(
        'SELECT * FROM categories WHERE is_synced=0 ORDER BY updated_at',
      )
      .map(_map)
      .get();
  Future<Category?> find(String id) => db
      .customSelect(
        'SELECT * FROM categories WHERE category_id=? AND is_deleted=0',
        variables: [Variable.withString(id)],
      )
      .map(_map)
      .getSingleOrNull();

  Future<String> create(String title, String colorHex) async {
    final id = const Uuid().v4();
    final now = DateTime.now().microsecondsSinceEpoch;
    await db.transaction(
      () => db.write(
        'categories',
        'INSERT INTO categories(category_id,title,color_hex,created_at,updated_at) VALUES(?,?,?,?,?)',
        [id, title.trim(), colorHex, now, now],
      ),
    );
    return id;
  }

  Future<void> update(String id, String title, String colorHex) =>
      db.transaction(
        () => db.write(
          'categories',
          'UPDATE categories SET title=?,color_hex=?,updated_at=MAX(updated_at+1,?),is_synced=0 WHERE category_id=? AND is_deleted=0',
          [title.trim(), colorHex, DateTime.now().microsecondsSinceEpoch, id],
        ),
      );

  Future<void> delete(String id) => db.transaction(() async {
    final linked = await db
        .customSelect(
          'SELECT 1 FROM documents WHERE category_id=? AND is_deleted=0 LIMIT 1',
          variables: [Variable.withString(id)],
        )
        .getSingleOrNull();
    if (linked != null) {
      throw StateError('Move or delete the linked documents first.');
    }
    await db.write(
      'categories',
      'UPDATE categories SET is_deleted=1,is_synced=0,updated_at=MAX(updated_at+1,?) WHERE category_id=? AND is_deleted=0',
      [DateTime.now().microsecondsSinceEpoch, id],
    );
  });
}
