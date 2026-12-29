import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'sync_record.dart';

abstract interface class CloudSyncStore {
  Future<List<SyncRecord>> readAll();
  Future<void> putIfNewer(SyncRecord record);
}

class FirestoreSyncStore implements CloudSyncStore {
  FirestoreSyncStore(this.firestore, this.auth, this.uid);
  final FirebaseFirestore firestore;
  final FirebaseAuth auth;
  final String uid;
  static const timeout = Duration(seconds: 15);

  void _verifyAccount() {
    if (auth.currentUser?.uid != uid) {
      throw StateError('The active account changed.');
    }
  }

  CollectionReference<Map<String, dynamic>> _collection(SyncKind kind) =>
      firestore.collection('users').doc(uid).collection(kind.collection);

  @override
  Future<List<SyncRecord>> readAll() async {
    final records = <SyncRecord>[];
    // Read documents first, then their parents (tombstones are never hard-deleted).
    for (final kind in [SyncKind.document, SyncKind.category]) {
      _verifyAccount();
      final snapshot = await _collection(kind)
          .get(const GetOptions(source: Source.server))
          .timeout(timeout);
      _verifyAccount();
      if (snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites) {
        throw StateError('Waiting for a confirmed server response.');
      }
      records.addAll(
        snapshot.docs.map((doc) => SyncRecord(kind, doc.id, doc.data())),
      );
    }
    return records;
  }

  @override
  Future<void> putIfNewer(SyncRecord record) async {
    _verifyAccount();
    final ref = _collection(record.kind).doc(record.id);
    await firestore
        .runTransaction<void>((transaction) async {
          _verifyAccount();
          final snapshot = await transaction.get(ref);
          if (snapshot.exists) {
            final current = SyncRecord(
              record.kind,
              record.id,
              snapshot.data()!,
            );
            if (record.compareTo(current) <= 0) return;
          }
          _verifyAccount();
          transaction.set(ref, record.fields);
        }, timeout: timeout)
        .timeout(timeout + const Duration(seconds: 2));
    _verifyAccount();
  }
}
