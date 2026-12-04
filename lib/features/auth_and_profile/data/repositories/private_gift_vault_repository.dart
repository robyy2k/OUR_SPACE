import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/services/firebase_bootstrap_service.dart';
import '../../../../core/services/linux_firestore_rest_client.dart';
import '../../../../core/utils/platform_runtime.dart';
import '../models/private_gift_vault_model.dart';

/// Repositório do Cofre Privado de Dicas de Presente (`/users/{uid}/private_gift_vault`).
class PrivateGiftVaultRepository {
  PrivateGiftVaultRepository({this.firestore});

  final FirebaseFirestore? firestore;

  static final Map<String, List<PrivateGiftVaultItem>> _inMemoryByUid = {};

  Stream<List<PrivateGiftVaultItem>> watchItems(String uid) {
    if (uid.isEmpty) return Stream.value(const []);
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('users/$uid/private_gift_vault')
          .map((docs) {
        final list = docs
            .map((d) => PrivateGiftVaultItem.fromFirestore('${d['id'] ?? ''}', d))
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        return list;
      });
    }
    if (!FirebaseBootstrapService.isInitialized && firestore == null) {
      return Stream.value(List<PrivateGiftVaultItem>.from(_inMemoryByUid[uid] ?? const []));
    }
    final db = firestore ?? FirebaseFirestore.instance;
    return db
        .collection('users')
        .doc(uid)
        .collection('private_gift_vault')
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => PrivateGiftVaultItem.fromFirestore(d.id, d.data()))
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    });
  }

  Future<void> saveItem({
    required String uid,
    required PrivateGiftVaultItem item,
  }) async {
    if (uid.isEmpty) return;
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'users/$uid/private_gift_vault/${item.id}',
        item.toFirestoreMap(),
      );
      return;
    }
    if (!FirebaseBootstrapService.isInitialized && firestore == null) {
      final current = List<PrivateGiftVaultItem>.from(_inMemoryByUid[uid] ?? const []);
      current.removeWhere((e) => e.id == item.id);
      current.insert(0, item);
      _inMemoryByUid[uid] = current;
      return;
    }
    final db = firestore ?? FirebaseFirestore.instance;
    final map = item.toFirestoreMap();
    map['updatedAt'] = Timestamp.fromDate(item.updatedAt);
    await db
        .collection('users')
        .doc(uid)
        .collection('private_gift_vault')
        .doc(item.id)
        .set(map, SetOptions(merge: false));
  }

  Future<void> deleteItem({
    required String uid,
    required String itemId,
  }) async {
    if (uid.isEmpty) return;
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'users/$uid/private_gift_vault/$itemId',
      );
      return;
    }
    if (!FirebaseBootstrapService.isInitialized && firestore == null) {
      final current = List<PrivateGiftVaultItem>.from(_inMemoryByUid[uid] ?? const []);
      current.removeWhere((e) => e.id == itemId);
      _inMemoryByUid[uid] = current;
      return;
    }
    final db = firestore ?? FirebaseFirestore.instance;
    await db
        .collection('users')
        .doc(uid)
        .collection('private_gift_vault')
        .doc(itemId)
        .delete();
  }
}
