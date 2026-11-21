import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// First-stage shared-shop sync. Existing business data stays in the local DB;
/// Firestore stores one versioned snapshot per shop.
class CloudSyncService {
  CloudSyncService._();
  static final CloudSyncService instance = CloudSyncService._();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _shops =>
      _firestore.collection('shops');

  Future<Map<String, dynamic>> ensureShopForOwner({
    required User user,
    required Map<String, dynamic> profile,
  }) async {
    final existingShopId = profile['shopId'] as String?;
    if (existingShopId != null && existingShopId.isNotEmpty) {
      return {'shopId': existingShopId, 'createdNow': false};
    }

    final role = profile['role'] as String?;
    if (role != 'Owner') {
      throw StateError(
        'Is account ke saath shop link nahi hai. Shop Owner se rabta karein.',
      );
    }

    final shopRef = _shops.doc();
    final userRef = _firestore.collection('users').doc(user.uid);
    final batch = _firestore.batch();
    batch.set(shopRef, {
      'name': (profile['name'] as String?)?.trim().isNotEmpty == true
          ? '${profile['name']} Shop'
          : 'DukaanDesk Shop',
      'ownerUid': user.uid,
      'createdAt': FieldValue.serverTimestamp(),
      'schemaVersion': 1,
    });
    batch.update(userRef, {
      'shopId': shopRef.id,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
    return {'shopId': shopRef.id, 'createdNow': true};
  }

  bool _hasBusinessData(Map<String, dynamic> data) {
    for (final key in [
      'products', 'parties', 'sales', 'journals', 'repairs', 'staff',
    ]) {
      final value = data[key];
      if (value is List && value.isNotEmpty) return true;
    }
    return false;
  }

  Future<String> syncInitialSnapshot({
    required String shopId,
    required String uid,
    required Map<String, dynamic> localData,
    required bool allowLegacyUpload,
    required Future<void> Function(Map<String, dynamic>) onCloudData,
  }) async {
    final ref = _shops.doc(shopId).collection('app_state').doc('current');
    final snapshot = await ref.get();

    final localShopId = localData['_shopId'] as String?;
    if (localShopId != null && localShopId != shopId && !snapshot.exists) {
      throw StateError('Is device ka local data doosri shop se linked hai. Purana data safe rakha gaya; is shop ko alag device/profile par sync karein.');
    }

    if (!snapshot.exists) {
      if (_hasBusinessData(localData) && allowLegacyUpload) {
        await uploadSnapshot(
          shopId: shopId, uid: uid, data: localData, expectedRevision: 0,
        );
        return 'PC data uploaded';
      }
      if (_hasBusinessData(localData)) {
        throw StateError('Local shop data mojood hai lekin cloud shop match confirm nahi. Data overwrite nahi kiya gaya.');
      }
      return 'Waiting for PC first sync';
    }

    final cloudData = snapshot.data()?['data'];
    if (cloudData is! Map) {
      throw StateError('Cloud data format invalid hai. Local data safe hai.');
    }
    final remote = Map<String, dynamic>.from(cloudData);

    // A blank cloud snapshot must never replace populated legacy PC data.
    if (!_hasBusinessData(remote) && _hasBusinessData(localData)) {
      if (allowLegacyUpload || localShopId == shopId) {
        await uploadSnapshot(
          shopId: shopId, uid: uid, data: localData,
          expectedRevision: (snapshot.data()?['revision'] as num?)?.toInt() ?? 0,
        );
        return 'PC data uploaded';
      }
      throw StateError('Cloud abhi empty hai aur local data bhi hai. Data overwrite nahi kiya; Owner se migration confirm karwayein.');
    }

    await onCloudData(remote);
    return 'Downloaded from cloud';
  }

  Future<int> currentRevision(String shopId) async {
    final doc = await _shops.doc(shopId).collection('app_state').doc('current').get();
    return (doc.data()?['revision'] as num?)?.toInt() ?? 0;
  }

  Future<int> uploadSnapshot({
    required String shopId,
    required String uid,
    required Map<String, dynamic> data,
    required int expectedRevision,
  }) async {
    final ref = _shops.doc(shopId).collection('app_state').doc('current');
    final taggedData = Map<String, dynamic>.from(data)..['_shopId'] = shopId;
    return _firestore.runTransaction<int>((transaction) async {
      final currentDoc = await transaction.get(ref);
      final currentRevision = currentDoc.exists
          ? (currentDoc.data()?['revision'] as num?)?.toInt() ?? 0
          : 0;
      if (currentRevision != expectedRevision) {
        throw StateError(
          'Cloud data kisi doosre device par change ho chuka hai. Is device ki local changes safe hain; sync conflict resolve karna hoga.',
        );
      }
      final nextRevision = currentRevision + 1;
      transaction.set(ref, {
        'data': taggedData,
        'revision': nextRevision,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': uid,
        'schemaVersion': 1,
      });
      return nextRevision;
    });
  }
}
