import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint;

import '../../data/database/app_database.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/document_repository.dart';
import '../../data/scan_service.dart';
import '../../domain/models.dart';

class VaultViewModel extends ChangeNotifier {
  VaultViewModel(AppDatabase database)
    : _categories = CategoryRepository(database),
      _documents = DocumentRepository(database) {
    load();
  }
  final CategoryRepository _categories;
  final DocumentRepository _documents;
  StreamSubscription<List<Category>>? _categorySubscription;
  StreamSubscription<List<Document>>? _documentSubscription;
  List<Category>? categories;
  List<Document>? documents;
  bool failed = false;
  bool get loading => categories == null || documents == null;
  Category? category(String id) =>
      categories?.where((c) => c.id == id).firstOrNull;

  String _searchQuery = '';
  String get searchQuery => _searchQuery;
  bool get isSearching => _searchQuery.trim().isNotEmpty;

  void setSearchQuery(String value) {
    if (_searchQuery == value) return;
    _searchQuery = value;
    notifyListeners();
  }

  List<Document> get _allDocuments => documents ?? const <Document>[];

  List<Document> get visibleDocuments {
    final entries = _allDocuments;
    final term = _searchQuery.trim().toLowerCase();
    if (term.isEmpty) return entries;
    return entries
        .where(
          (document) =>
              document.title.toLowerCase().contains(term) ||
              document.extractedText.toLowerCase().contains(term),
        )
        .toList();
  }

  DashboardStatistics get statistics {
    final entries = _allDocuments;
    var scanCount = 0;
    var totalMs = 0;
    for (final document in entries) {
      if (hasInferenceMeasurement(document)) {
        scanCount++;
        totalMs += document.inferenceTimeMs;
      }
    }
    return (
      documentCount: entries.length,
      categoryCount: categories?.length ?? 0,
      scanCount: scanCount,
      averageInferenceMs: scanCount == 0 ? null : totalMs / scanCount,
    );
  }

  Map<String, int> get documentsPerCategory {
    final counts = <String, int>{};
    for (final document in _allDocuments) {
      counts.update(
        document.categoryId,
        (value) => value + 1,
        ifAbsent: () => 1,
      );
    }
    return counts;
  }

  void load() {
    _categorySubscription?.cancel();
    _documentSubscription?.cancel();
    failed = false;
    categories = null;
    documents = null;
    notifyListeners();
    _categorySubscription = _categories.watch().listen((items) {
      categories = items;
      notifyListeners();
    }, onError: _fail);
    _documentSubscription = _documents.watch().listen((items) {
      documents = items;
      notifyListeners();
    }, onError: _fail);
  }

  void _fail(Object error) {
    debugPrint('Vault read failed: $error');
    failed = true;
    notifyListeners();
  }

  String? validateName(String? value, Category? original) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Enter a category name.';
    final available = categories;
    if (available == null || failed) {
      return 'Categories are unavailable. Try again.';
    }
    final normalizedName = name.toLowerCase();
    if (available.any(
      (c) => c.id != original?.id && c.title.toLowerCase() == normalizedName,
    )) {
      return 'This category already exists.';
    }
    return null;
  }

  Future<String> saveCategory(
    Category? original,
    String title,
    String color,
  ) async {
    final problem = validateName(title, original);
    if (problem != null) throw StateError(problem);
    if (original == null) return _categories.create(title, color);
    await _categories.update(original.id, title, color);
    return original.id;
  }

  Future<void> saveDocument(
    Document? original,
    String title,
    String body,
    String categoryId, {
    ScanResult? scan,
  }) async {
    if (title.trim().isEmpty) throw StateError('Enter a title.');
    if (body.trim().isEmpty) throw StateError('Enter document text.');
    if (category(categoryId) == null) {
      throw StateError('Choose an existing category.');
    }
    final image = await scan?.persist();
    final DocumentInput input = (
      categoryId: categoryId,
      title: title.trim(),
      extractedText: body,
      languageCode: original?.languageCode ?? scan?.language ?? 'und',
      inferenceTimeMs: original?.inferenceTimeMs ?? scan?.total ?? 0,
      imageLocalPath: original?.imageLocalPath ?? image?.path ?? '',
    );
    if (original == null) {
      try {
        await _documents.create(input);
      } catch (_) {
        await image?.delete();
        rethrow;
      }
    } else {
      await _documents.update(original.id, input);
    }
  }

  Future<void> deleteCategory(String id) => _categories.delete(id);
  Future<void> deleteDocument(String id) => _documents.delete(id);

  @override
  void dispose() {
    _categorySubscription?.cancel();
    _documentSubscription?.cancel();
    super.dispose();
  }
}
