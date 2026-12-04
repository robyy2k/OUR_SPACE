import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/services/linux_firestore_rest_client.dart';
import '../../../../core/utils/platform_runtime.dart';
import '../models/couple_task_model.dart';
import '../models/shared_list_model.dart';
import '../models/wishlist_model.dart';

/// Repositório Firestore da Etapa 3: Listas Compartilhadas + Wishlist com Reserva Secreta.
///
/// SEGURANÇA E CONCORRÊNCIA:
/// - Reservas e cancelamentos usam `runTransaction` atômica para impedir condições de corrida
///   e reservas duplicadas.
/// - O documento público `/wishlist_items/{wishId}` NUNCA recebe `reservedByUid` nem altera `updatedBy`.
/// - O documento privado `/wishlist_reservations/{wishId}` só é consultado com filtro
///   `.where('reservedByUid', isEqualTo: currentUid)` (regras bloqueiam leitura pelo dono do desejo).
class ListsAndWishlistRepository {
  ListsAndWishlistRepository({this.firestore});

  final FirebaseFirestore? firestore;

  FirebaseFirestore get _db => firestore ?? FirebaseFirestore.instance;

  // =========================================================================
  // LISTAS COMPARTILHADAS
  // =========================================================================

  Stream<List<SharedListModel>> watchSharedLists(String coupleId) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/shared_lists')
          .asyncMap((docs) async {
        final rest = LinuxFirestoreRestClient.instance;
        final result = <SharedListModel>[];
        for (final d in docs) {
          final listId = '${d['id'] ?? ''}';
          final list = SharedListModel.fromFirestore(listId, d);
          final itemDocs = await rest.listCollection(
            'couples/$coupleId/shared_lists/$listId/items',
          );
          final items = itemDocs
              .map((it) => SharedListItemModel.fromFirestore('${it['id'] ?? ''}', it))
              .toList()
            ..sort((a, b) {
              if (a.isCompleted != b.isCompleted) {
                return a.isCompleted ? 1 : -1;
              }
              return a.createdAt.compareTo(b.createdAt);
            });
          result.add(list.copyWith(items: items));
        }
        return result;
      });
    }
    final listsRef = _db
        .collection('couples')
        .doc(coupleId)
        .collection('shared_lists');

    return Stream<List<SharedListModel>>.multi((controller) {
      Map<String, SharedListModel> listsById = {};
      final Map<String, List<SharedListItemModel>> itemsByListId = {};
      final Map<String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
          itemSubs = {};

      void emit() {
        final merged = listsById.values.map((list) {
          final items = List<SharedListItemModel>.from(
            itemsByListId[list.id] ?? const [],
          )..sort((a, b) {
              if (a.isCompleted != b.isCompleted) {
                return a.isCompleted ? 1 : -1;
              }
              return a.createdAt.compareTo(b.createdAt);
            });
          return list.copyWith(items: items);
        }).toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

        if (!controller.isClosed) controller.add(merged);
      }

      final mainSub = listsRef.snapshots().listen(
        (snap) {
          final nextIds = <String>{};
          final nextMap = <String, SharedListModel>{};
          for (final doc in snap.docs) {
            nextIds.add(doc.id);
            nextMap[doc.id] = SharedListModel.fromFirestore(doc.id, doc.data());
            if (!itemSubs.containsKey(doc.id)) {
              itemSubs[doc.id] =
                  listsRef.doc(doc.id).collection('items').snapshots().listen(
                (itemSnap) {
                  itemsByListId[doc.id] = itemSnap.docs
                      .map((d) => SharedListItemModel.fromFirestore(d.id, d.data()))
                      .toList(growable: false);
                  emit();
                },
                onError: (_) {},
              );
            }
          }

          // Cancela listeners de listas removidas
          final removed = itemSubs.keys.where((id) => !nextIds.contains(id)).toList();
          for (final id in removed) {
            itemSubs.remove(id)?.cancel();
            itemsByListId.remove(id);
          }

          listsById = nextMap;
          emit();
        },
        onError: (Object e, StackTrace st) {
          if (!controller.isClosed) controller.addError(e, st);
        },
      );

      controller.onCancel = () async {
        await mainSub.cancel();
        for (final sub in itemSubs.values) {
          await sub.cancel();
        }
        itemSubs.clear();
      };
    });
  }

  Future<void> saveSharedList({
    required String coupleId,
    required SharedListModel list,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/shared_lists/${list.id}',
        list.toFirestoreMap(),
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('shared_lists')
        .doc(list.id)
        .set(list.toFirestoreMap(coupleId: coupleId), SetOptions(merge: true));
  }

  Future<void> deleteSharedList({
    required String coupleId,
    required String listId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/shared_lists/$listId',
      );
      return;
    }
    final listRef = _db
        .collection('couples')
        .doc(coupleId)
        .collection('shared_lists')
        .doc(listId);
    final itemsSnap = await listRef.collection('items').get();
    final batch = _db.batch();
    for (final doc in itemsSnap.docs) {
      batch.delete(doc.reference);
    }
    batch.delete(listRef);
    await batch.commit();
  }

  Future<void> saveSharedListItem({
    required String coupleId,
    required SharedListItemModel item,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/shared_lists/${item.listId}/items/${item.id}',
        item.toFirestoreMap(),
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('shared_lists')
        .doc(item.listId)
        .collection('items')
        .doc(item.id)
        .set(item.toFirestoreMap(), SetOptions(merge: false));
  }

  Future<void> deleteSharedListItem({
    required String coupleId,
    required String listId,
    required String itemId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/shared_lists/$listId/items/$itemId',
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('shared_lists')
        .doc(listId)
        .collection('items')
        .doc(itemId)
        .delete();
  }

  // =========================================================================
  // WISHLIST & RESERVA SECRETA (TRANSAÇÃO ATÔMICA)
  // =========================================================================

  Stream<List<WishlistItemModel>> watchWishlistItems(String coupleId) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/wishlist_items')
          .map((docs) {
        final items = docs
            .map((d) => WishlistItemModel.fromFirestore('${d['id'] ?? ''}', d))
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        return items;
      });
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('wishlist_items')
        .snapshots()
        .map((snap) {
      final items = snap.docs
          .map((d) => WishlistItemModel.fromFirestore(d.id, d.data()))
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return items;
    });
  }

  /// Observa SOMENTE as reservas feitas pelo próprio usuário `currentUid`.
  /// Nunca consulta nem retorna reservas feitas por terceiros.
  Stream<Set<String>> watchMyReservedWishIds({
    required String coupleId,
    required String currentUid,
  }) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/wishlist_reservations')
          .map(
            (docs) => docs
                .where((d) => d['reservedByUid'] == currentUid)
                .map((d) => '${d['id'] ?? ''}')
                .where((id) => id.isNotEmpty)
                .toSet(),
          );
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('wishlist_reservations')
        .where('reservedByUid', isEqualTo: currentUid)
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.id).toSet());
  }

  Future<void> saveWishlistItem({
    required String coupleId,
    required WishlistItemModel item,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/wishlist_items/${item.id}',
        item.toFirestoreMap(),
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('wishlist_items')
        .doc(item.id)
        .set(item.toFirestoreMap(), SetOptions(merge: false));
  }

  Future<void> deleteWishlistItem({
    required String coupleId,
    required String wishId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/wishlist_items/$wishId',
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('wishlist_items')
        .doc(wishId)
        .delete();
  }

  /// Reserva atomicamente um desejo do parceiro sem expor a identidade do reservante
  /// no documento público `/wishlist_items/{wishId}`.
  Future<void> reserveWishSecretly({
    required String coupleId,
    required String wishId,
    required String reserverUid,
  }) async {
    final wishRef = _db
        .collection('couples')
        .doc(coupleId)
        .collection('wishlist_items')
        .doc(wishId);
    final resRef = _db
        .collection('couples')
        .doc(coupleId)
        .collection('wishlist_reservations')
        .doc(wishId);

    await _db.runTransaction<void>((tx) async {
      final wishSnap = await tx.get(wishRef);
      if (!wishSnap.exists || wishSnap.data() == null) {
        throw StateError('Desejo não encontrado.');
      }
      final wishData = wishSnap.data()!;
      final wishOwnerUid = wishData['ownerUid'] as String? ?? '';
      final isAlreadyReserved = wishData['isReserved'] as bool? ?? false;

      if (wishOwnerUid == reserverUid) {
        throw StateError('Você não pode reservar o seu próprio desejo.');
      }
      if (isAlreadyReserved) {
        throw StateError('Este desejo já foi reservado.');
      }

      final reservation = WishlistSecretReservationModel(
        wishId: wishId,
        wishOwnerUid: wishOwnerUid,
        reservedByUid: reserverUid,
        createdAt: DateTime.now(),
      );

      // Atualiza APENAS `isReserved` (sem gravar UID nem alterar `updatedBy`!)
      tx.set(resRef, reservation.toFirestoreMap());
      tx.update(wishRef, {'isReserved': true});
    });
  }

  /// Cancela atomicamente a própria reserva secreta.
  Future<void> cancelSecretReservation({
    required String coupleId,
    required String wishId,
    required String actorUid,
  }) async {
    final wishRef = _db
        .collection('couples')
        .doc(coupleId)
        .collection('wishlist_items')
        .doc(wishId);
    final resRef = _db
        .collection('couples')
        .doc(coupleId)
        .collection('wishlist_reservations')
        .doc(wishId);

    await _db.runTransaction<void>((tx) async {
      final resSnap = await tx.get(resRef);
      if (!resSnap.exists || resSnap.data() == null) {
        throw StateError('Reserva não encontrada.');
      }
      final reservedByUid = resSnap.data()!['reservedByUid'] as String? ?? '';
      if (reservedByUid != actorUid) {
        throw StateError('Apenas quem reservou pode cancelar esta reserva.');
      }

      tx.delete(resRef);
      tx.update(wishRef, {'isReserved': false});
    });
  }

  // =========================================================================
  // TAREFAS DO CASAL (`/couples/{coupleId}/couple_tasks/{taskId}`)
  // =========================================================================

  Stream<List<CoupleTaskModel>> watchCoupleTasks(String coupleId) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/couple_tasks')
          .map((docs) {
        final tasks = docs
            .map((d) => CoupleTaskModel.fromFirestore('${d['id'] ?? ''}', d))
            .toList()
          ..sort((a, b) {
            if (a.isCompleted != b.isCompleted) {
              return a.isCompleted ? 1 : -1;
            }
            final aDue = a.dueDateIso ?? '9999-99-99';
            final bDue = b.dueDateIso ?? '9999-99-99';
            final cmp = aDue.compareTo(bDue);
            if (cmp != 0) return cmp;
            return b.updatedAt.compareTo(a.updatedAt);
          });
        return tasks;
      });
    }
    return _db
        .collection('couples')
        .doc(coupleId)
        .collection('couple_tasks')
        .snapshots()
        .map((snap) {
      final tasks = snap.docs
          .map((d) => CoupleTaskModel.fromFirestore(d.id, d.data()))
          .toList()
        ..sort((a, b) {
          if (a.isCompleted != b.isCompleted) {
            return a.isCompleted ? 1 : -1;
          }
          final aDue = a.dueDateIso ?? '9999-99-99';
          final bDue = b.dueDateIso ?? '9999-99-99';
          final cmp = aDue.compareTo(bDue);
          if (cmp != 0) return cmp;
          return b.updatedAt.compareTo(a.updatedAt);
        });
      return tasks;
    });
  }

  Future<void> saveCoupleTask({
    required String coupleId,
    required CoupleTaskModel task,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/couple_tasks/${task.id}',
        task.toFirestoreMap(coupleIdOverride: coupleId),
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('couple_tasks')
        .doc(task.id)
        .set(
          task.toFirestoreMap(coupleIdOverride: coupleId),
          SetOptions(merge: false),
        );
  }

  Future<void> deleteCoupleTask({
    required String coupleId,
    required String taskId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/couple_tasks/$taskId',
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('couple_tasks')
        .doc(taskId)
        .delete();
  }
}
