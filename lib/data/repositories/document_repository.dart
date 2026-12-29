import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models.dart';
import '../database/app_database.dart';

class DocumentRepository {
  DocumentRepository(this.db);
  final AppDatabase db;

  Document _map(QueryRow row) => (
    id: row.read<String>('doc_id'),
    categoryId: row.read<String>('category_id'),
    title: row.read<String>('title'),
    extractedText: row.read<String>('extracted_text'),
    languageCode: row.read<String>('language_code'),
    imageLocalPath: row.read<String>('image_local_path'),
    inferenceTimeMs: row.read<int>('inference_time_ms'),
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

  Future<Document?> find(String id) => db
      .customSelect(
        'SELECT * FROM documents WHERE doc_id=? AND is_deleted=0',
        variables: [Variable.withString(id)],
      )
      .map(_map)
      .getSingleOrNull();
  Future<List<Document>> pending() => db
      .customSelect(
        'SELECT * FROM documents WHERE is_synced=0 ORDER BY updated_at',
      )
      .map(_map)
      .get();

  Future<List<Document>> list({String search = ''}) {
    final term = search.trim();
    return db
        .customSelect(
          '''SELECT * FROM documents WHERE is_deleted=0
      AND (?='' OR instr(lower(title),lower(?))>0 OR instr(lower(extracted_text),lower(?))>0)
      ORDER BY created_at DESC,doc_id''',
          variables: List.generate(3, (_) => Variable.withString(term)),
        )
        .map(_map)
        .get();
  }

  Stream<List<Document>> watch({String search = ''}) =>
      db.observe('documents', () => list(search: search));

  Future<String> create(DocumentInput input) async {
    final id = const Uuid().v4();
    await _save(id, input, insert: true);
    return id;
  }

  Future<void> update(String id, DocumentInput input) =>
      _save(id, input, insert: false);

  Future<void> _save(String id, DocumentInput input, {required bool insert}) =>
      db.transaction(() async {
        final category = await db
            .customSelect(
              'SELECT 1 FROM categories WHERE category_id=? AND is_deleted=0',
              variables: [Variable.withString(input.categoryId)],
            )
            .getSingleOrNull();
        if (category == null) throw StateError('Choose an existing category.');
        final now = DateTime.now().microsecondsSinceEpoch;
        final fields = <Object>[
          input.categoryId,
          input.title.trim(),
          input.extractedText,
          input.languageCode,
          input.inferenceTimeMs,
          input.imageLocalPath,
          now,
        ];
        if (insert) {
          await db.write(
            'documents',
            '''INSERT INTO documents(category_id,title,extracted_text,language_code,inference_time_ms,image_local_path,updated_at,created_at,doc_id)
        VALUES(?,?,?,?,?,?,?,?,?)''',
            [...fields, now, id],
          );
        } else {
          await db.write(
            'documents',
            '''UPDATE documents SET category_id=?,title=?,extracted_text=?,language_code=?,inference_time_ms=?,image_local_path=?,updated_at=MAX(updated_at+1,?),is_synced=0
        WHERE doc_id=? AND is_deleted=0''',
            [...fields, id],
          );
        }
      });

  Future<void> delete(String id) => db.transaction(
    () => db.write(
      'documents',
      'UPDATE documents SET is_deleted=1,is_synced=0,updated_at=MAX(updated_at+1,?) WHERE doc_id=? AND is_deleted=0',
      [DateTime.now().microsecondsSinceEpoch, id],
    ),
  );
}
