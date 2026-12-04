import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';
import '../../../../core/services/linux_firestore_rest_client.dart';
import '../../../../core/utils/platform_runtime.dart';
import '../models/couple_activity_model.dart';

/// Repositório Firestore da Etapa 5: Atividades do Casal + Sugestões Favoritas.
/// Compatível com Firebase Spark (sem Firebase Storage e sem Cloud Functions).
class ActivitiesRepository {
  ActivitiesRepository({this.firestore});

  final FirebaseFirestore? firestore;

  FirebaseFirestore get _db => firestore ?? FirebaseFirestore.instance;

  Stream<List<CoupleActivityModel>> watchActivities({
    required String coupleId,
    required String currentUid,
  }) {
    if (isLinuxDesktopRuntime) {
      return LinuxFirestoreRestClient.instance
          .watchCollection('couples/$coupleId/couple_activities')
          .map((docs) {
        final list = docs
            .map((d) => CoupleActivityModel.fromFirestore('${d['id'] ?? ''}', d))
            .where((a) =>
                a.audit.visibility != VisibilityScope.privateScope ||
                a.audit.ownerUid == currentUid)
            .toList()
          ..sort((a, b) => b.audit.updatedAt.compareTo(a.audit.updatedAt));
        return list;
      });
    }
    final ref = _db
        .collection('couples')
        .doc(coupleId)
        .collection('couple_activities');

    final sharedStream =
        ref.where('visibility', isEqualTo: 'shared').snapshots();
    final privateStream = ref
        .where('visibility', isEqualTo: 'private')
        .where('ownerUid', isEqualTo: currentUid)
        .snapshots();

    return Stream<List<CoupleActivityModel>>.multi((controller) {
      List<CoupleActivityModel> latestShared = const [];
      List<CoupleActivityModel> latestPrivate = const [];

      void emit() {
        final byId = <String, CoupleActivityModel>{};
        for (final item in latestShared) {
          byId[item.id] = item;
        }
        for (final item in latestPrivate) {
          byId[item.id] = item;
        }
        final merged = byId.values.toList()
          ..sort((a, b) => b.audit.updatedAt.compareTo(a.audit.updatedAt));
        if (!controller.isClosed) controller.add(merged);
      }

      final sub1 = sharedStream.listen(
        (snap) {
          latestShared = snap.docs
              .map((d) => CoupleActivityModel.fromFirestore(d.id, d.data()))
              .toList(growable: false);
          emit();
        },
        onError: (Object e, StackTrace st) {
          if (!controller.isClosed) controller.addError(e, st);
        },
      );

      final sub2 = privateStream.listen(
        (snap) {
          latestPrivate = snap.docs
              .map((d) => CoupleActivityModel.fromFirestore(d.id, d.data()))
              .toList(growable: false);
          emit();
        },
        onError: (Object e, StackTrace st) {
          if (!controller.isClosed) controller.addError(e, st);
        },
      );

      controller.onCancel = () async {
        await sub1.cancel();
        await sub2.cancel();
      };
    });
  }

  Future<void> saveActivity({
    required String coupleId,
    required CoupleActivityModel activity,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.setDocument(
        'couples/$coupleId/couple_activities/${activity.id}',
        activity.toFirestoreMap(coupleId: coupleId),
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('couple_activities')
        .doc(activity.id)
        .set(
          activity.toFirestoreMap(coupleId: coupleId),
          SetOptions(merge: true),
        );
  }

  Future<void> deleteActivity({
    required String coupleId,
    required String activityId,
  }) async {
    if (isLinuxDesktopRuntime) {
      await LinuxFirestoreRestClient.instance.deleteDocument(
        'couples/$coupleId/couple_activities/$activityId',
      );
      return;
    }
    await _db
        .collection('couples')
        .doc(coupleId)
        .collection('couple_activities')
        .doc(activityId)
        .delete();
  }

  Stream<Set<String>> watchFavoriteSuggestionIds(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('preferences')
        .doc('favorite_suggestions')
        .snapshots()
        .map((doc) {
      final raw = doc.data()?['suggestionIds'];
      if (raw is List) {
        return raw.map((e) => e.toString()).toSet();
      }
      return <String>{};
    });
  }

  Future<void> saveFavoriteSuggestionIds({
    required String uid,
    required Set<String> suggestionIds,
  }) async {
    await _db
        .collection('users')
        .doc(uid)
        .collection('preferences')
        .doc('favorite_suggestions')
        .set(
      {
        'suggestionIds': suggestionIds.toList(growable: false),
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      },
      SetOptions(merge: false),
    );
  }
}
