import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;

import '../../data/sync/sync_engine.dart';

enum SyncStatus { waiting, syncing, upToDate, pending, retry }

class SyncViewModel extends ChangeNotifier with WidgetsBindingObserver {
  SyncViewModel(
    this.engine, {
    Duration pollInterval = const Duration(seconds: 30),
  }) {
    WidgetsBinding.instance.addObserver(this);
    _changes = engine.local.db.tableUpdates().listen((_) {
      if (!_closed && _running == null) _schedule();
    });
    _poll = Timer.periodic(pollInterval, (_) => requestSync());
    _schedule();
  }

  final SyncEngine engine;
  SyncStatus status = SyncStatus.waiting;
  int? pendingCount;
  DateTime? lastSyncedAt;
  String? errorMessage;
  StreamSubscription<Set<TableUpdate>>? _changes;
  Timer? _poll, _debounce;
  Future<void>? _running;
  bool _closed = false;

  void _schedule() {
    if (_closed || _running != null) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), requestSync);
  }

  void requestSync() {
    if (_closed || _running != null) return;
    _debounce?.cancel();
    _running = _run().whenComplete(() {
      _running = null;
      // A user may edit a row while an older version is being uploaded.
      if (!_closed && status == SyncStatus.pending) _schedule();
    });
  }

  Future<void> _run() async {
    status = SyncStatus.syncing;
    errorMessage = null;
    notifyListeners();
    try {
      pendingCount = await engine.local.pendingCount();
      if (_closed) return;
      notifyListeners();
      pendingCount = await engine.synchronize(stillActive: () => !_closed);
      if (_closed) return;
      lastSyncedAt = DateTime.now();
      status = pendingCount == 0 ? SyncStatus.upToDate : SyncStatus.pending;
    } catch (error) {
      if (_closed) return;
      errorMessage =
          error is FirebaseException && error.code == 'permission-denied'
          ? 'Cloud access denied. Check the Firestore rules. Local changes are safe.'
          : 'Your changes are saved locally. Retrying automatically.';
      try {
        pendingCount = await engine.local.pendingCount();
      } catch (_) {
        pendingCount = null;
      }
      status = SyncStatus.retry;
    }
    if (!_closed) notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) requestSync();
  }

  /// Cancel all triggers and let an in-flight SQLite/network operation finish.
  Future<void> shutdown() async {
    if (_closed) return;
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _debounce?.cancel();
    await _changes?.cancel();
    await _running;
    super.dispose();
  }
}
