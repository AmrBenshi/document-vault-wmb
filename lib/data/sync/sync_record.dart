import 'dart:convert';

enum SyncKind {
  category('categories', 'category_id'),
  document('documents', 'doc_id');

  const SyncKind(this.collection, this.idColumn);
  final String collection, idColumn;
}

/// Shared cloud fields only. Local image paths and sync flags are never sent.
class SyncRecord implements Comparable<SyncRecord> {
  SyncRecord(this.kind, this.id, Map<String, Object?> data)
    : fields = Map.unmodifiable(_validate(kind, data)) {
    if (id.isEmpty || id.contains('/')) {
      throw const FormatException('Invalid record identifier.');
    }
  }

  final SyncKind kind;
  final String id;
  final Map<String, Object?> fields;
  int get updatedAt => fields['updated_at']! as int;
  bool get deleted => fields['is_deleted']! as bool;

  static Map<String, Object?> _validate(
    SyncKind kind,
    Map<String, Object?> data,
  ) {
    String string(String key, {bool requiredText = false}) {
      final value = data[key];
      if (value is! String || (requiredText && value.trim().isEmpty)) {
        throw FormatException('Invalid $key.');
      }
      return value;
    }

    int integer(String key) {
      final value = data[key];
      if (value is! int || value < 0) {
        throw FormatException('Invalid $key.');
      }
      return value;
    }

    final created = integer('created_at');
    final updated = integer('updated_at');
    final deleted = data['is_deleted'];
    if (deleted is! bool || updated < created) {
      throw const FormatException('Invalid record metadata.');
    }
    final result = <String, Object?>{
      'title': string('title', requiredText: true),
      'created_at': created,
      'updated_at': updated,
      'is_deleted': deleted,
    };
    switch (kind) {
      case SyncKind.category:
        final color = string('color_hex');
        if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)) {
          throw const FormatException('Invalid category color.');
        }
        result['color_hex'] = color;
      case SyncKind.document:
        result.addAll({
          'category_id': string('category_id', requiredText: true),
          'extracted_text': string('extracted_text'),
          'language_code': string('language_code'),
          'inference_time_ms': integer('inference_time_ms'),
        });
    }
    return result;
  }

  // Last write wins. Equal timestamps converge deterministically;
  // deletion wins a timestamp tie.
  @override
  int compareTo(SyncRecord other) {
    final byTime = updatedAt.compareTo(other.updatedAt);
    if (byTime != 0) return byTime;
    if (deleted != other.deleted) return deleted ? 1 : -1;
    return jsonEncode(fields).compareTo(jsonEncode(other.fields));
  }
}
