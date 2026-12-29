import 'cloud_sync_store.dart';
import 'local_sync_store.dart';
import 'sync_record.dart';

/// Pull, reconcile, push, then confirm each synced version from the server.
class SyncEngine {
  SyncEngine(this.local, this.cloud);
  final LocalSyncStore local;
  final CloudSyncStore cloud;

  Future<int> synchronize({bool Function()? stillActive}) async {
    void check() {
      if (stillActive != null && !stillActive()) {
        throw StateError('Synchronization stopped.');
      }
    }

    check();
    final remote = await cloud.readAll();
    check();
    await local.mergeRemote(remote);
    final pending = await local.pending();
    final serverCategories = {
      for (final record in remote)
        if (record.kind == SyncKind.category) record.id,
    };
    // If a whole category was created and deleted offline, its tombstone
    // still has to exist on the server before any child tombstones.
    final ordered = [
      ...pending.where(
        (r) =>
            r.kind == SyncKind.category &&
            (!r.deleted || !serverCategories.contains(r.id)),
      ),
      ...pending.where((r) => r.kind == SyncKind.document),
      ...pending.where(
        (r) =>
            r.kind == SyncKind.category &&
            r.deleted &&
            serverCategories.contains(r.id),
      ),
    ];
    for (final record in ordered) {
      check();
      await cloud.putIfNewer(record);
    }
    if (pending.isNotEmpty) {
      check();
      final confirmed = await cloud.readAll();
      check();
      await local.mergeRemote(confirmed);
    }
    return local.pendingCount();
  }
}
