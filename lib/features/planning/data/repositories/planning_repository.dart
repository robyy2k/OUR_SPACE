import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';
import '../../../auth_and_profile/data/repositories/couple_auth_repository.dart';
import '../models/day_off_history_model.dart';
import '../models/encounter_evaluation_model.dart';
import '../models/planning_event_model.dart';
import '../models/planning_task_model.dart';
import '../models/trip_plan_model.dart';
import '../models/work_shift_model.dart';

/// Contrato do Repositório de Planejamento Completo do Casal (Etapa 4 + Correções e Folgas).
abstract class PlanningRepository {
  Stream<List<DetailedPlanningEventModel>> watchEvents({
    required String coupleId,
    required String viewerUid,
  });

  Stream<List<DetailedTaskModel>> watchTasks({
    required String coupleId,
    required String viewerUid,
  });

  Stream<List<SharedTaskListModel>> watchTaskLists({
    required String coupleId,
    required String viewerUid,
  });

  Stream<List<WorkShiftModel>> watchWorkShifts({
    required String coupleId,
    required String viewerUid,
  });

  Stream<List<DayOffChangeHistoryEntry>> watchDayOffHistory({
    required String coupleId,
    required String viewerUid,
  });

  Stream<List<EncounterEvaluationRequestModel>> watchEvaluationRequests({
    required String coupleId,
    required String viewerUid,
  });

  Stream<List<EncounterPartnerEvaluationModel>> watchEvaluationResponses({
    required String coupleId,
    required String viewerUid,
  });

  Stream<List<TripPlanModel>> watchTrips({
    required String coupleId,
    required String viewerUid,
  });

  Future<DetailedPlanningEventModel> createEvent({
    required DetailedPlanningEventModel event,
  });

  Future<void> updateEvent({
    required DetailedPlanningEventModel updatedEvent,
    required String actorUid,
    RecurringEditScope editScope = RecurringEditScope.entireSeries,
    String? occurrenceDateKey,
  });

  Future<void> deleteEvent({
    required DetailedPlanningEventModel event,
    required String actorUid,
    RecurringEditScope deleteScope = RecurringEditScope.entireSeries,
    String? occurrenceDateKey,
  });

  Future<DetailedTaskModel> createTask({
    required DetailedTaskModel task,
  });

  Future<DetailedTaskModel> updateTask({
    required DetailedTaskModel task,
  });

  Future<void> deleteTask({
    required String coupleId,
    required String taskId,
    required String actorUid,
    required String taskTitle,
    required VisibilityScope scope,
  });

  Future<SharedTaskListModel> upsertTaskList({
    required SharedTaskListModel taskList,
  });

  Future<void> deleteTaskList({
    required String coupleId,
    required String listId,
    required String actorUid,
  });

  Future<WorkShiftModel> upsertWorkShift({
    required WorkShiftModel shift,
  });

  Future<List<WorkShiftModel>> saveConfirmedOcrShifts({
    required List<WorkShiftModel> shifts,
    required String actorUid,
  });

  Future<List<WorkShiftModel>> saveDayOffCalendarBatch({
    required String coupleId,
    required String memberUid,
    required String memberName,
    required String actorUid,
    required String actorName,
    required String monthKey,
    required List<WorkShiftModel> shiftsToUpsert,
    required List<String> shiftIdsToDelete,
    required List<String> addedDateKeys,
    required List<String> removedDateKeys,
    required String sourceType,
    required String summary,
    VisibilityScope scope = VisibilityScope.shared,
    bool notifyPartner = true,
  });

  Future<void> deleteWorkShift({
    required String coupleId,
    required String shiftId,
    required String actorUid,
  });

  Future<void> ensureEvaluationRequest({
    required EncounterEvaluationRequestModel request,
    bool dispatchPushRequest = true,
  });

  Future<void> submitEncounterEvaluation({
    required EncounterEvaluationRequestModel request,
    required EncounterPartnerEvaluationModel response,
    required List<String> partnerUids,
  });

  Future<void> unlockOwnEvaluation({
    required EncounterPartnerEvaluationModel evaluation,
  });

  Future<void> repairEvaluationRequestState({
    required EncounterEvaluationRequestModel request,
    required List<String> confirmedSubmittedUids,
    required String actorUid,
  });

  Future<void> updateEvaluationReminderPreferences({
    required EncounterEvaluationRequestModel request,
    required String actorUid,
    required bool enabled,
    required int intervalHours,
    String? notifyPartnerMessage,
  });

  Future<TripPlanModel> upsertTripPlan({
    required TripPlanModel trip,
  });

  Future<void> deleteTripPlan({
    required String coupleId,
    required String tripId,
    required String actorUid,
  });
}

/// Implementação real no Cloud Firestore do Repositório de Planejamento (Etapa 4).
/// Preserva os 3 níveis de privacidade (`shared`, `individual_transparent`, `private`)
/// e registra auditoria na coleção `/activity_logs`.
class FirebasePlanningRepository implements PlanningRepository {
  FirebasePlanningRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  final Set<String> _knownEventDocIds = <String>{};

  CollectionReference<Map<String, dynamic>> _eventsCol(String coupleId) =>
      _firestore.collection('couples').doc(coupleId).collection('calendar_events');

  CollectionReference<Map<String, dynamic>> _tasksCol(String coupleId) =>
      _firestore.collection('couples').doc(coupleId).collection('tasks');

  CollectionReference<Map<String, dynamic>> get _logsCol =>
      _firestore.collection('activity_logs');

  Never _throwMappedFirestoreError(FirebaseException e, String operation) {
    switch (e.code) {
      case 'permission-denied':
        throw CoupleSpaceException(
          'Sem permissão para $operation neste espaço do casal. Verifique se você faz parte do casal e tem permissão sobre este item.',
          code: e.code,
        );
      case 'unavailable':
      case 'network-request-failed':
        throw CoupleSpaceException(
          'Sem conexão com a internet ao tentar $operation. Tente novamente quando estiver online.',
          code: e.code,
        );
      default:
        throw CoupleSpaceException(
          'Não foi possível $operation (${e.code}).',
          code: e.code,
        );
    }
  }

  /// Consulta segura dos IDs existentes em `calendar_events` sem nunca chamar
  /// `.doc(id).get()` em um documento possivelmente inexistente (o que geraria
  /// `permission-denied` em regras onde `canReadScopedDoc` acessa `resource.data`).
  Future<Set<String>> _collectKnownEventDocIds({
    required String coupleId,
    required String viewerUid,
  }) async {
    final col = _eventsCol(coupleId);
    final ids = <String>{..._knownEventDocIds};
    try {
      final publicSnap = await col
          .where(
            'visibility',
            whereIn: [
              VisibilityScope.shared.firestoreValue,
              VisibilityScope.individualTransparent.firestoreValue,
            ],
          )
          .get();
      for (final d in publicSnap.docs) {
        ids.add(d.id);
        _knownEventDocIds.add(d.id);
      }
      final privateSnap = await col
          .where(
            'visibility',
            isEqualTo: VisibilityScope.privateScope.firestoreValue,
          )
          .where('ownerUid', isEqualTo: viewerUid)
          .get();
      for (final d in privateSnap.docs) {
        ids.add(d.id);
        _knownEventDocIds.add(d.id);
      }
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'consultar os registros do planejamento');
    }
    return ids;
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
      _watchPrivacySafeCollection({
    required CollectionReference<Map<String, dynamic>> collection,
    required String viewerUid,
    bool trackEventDocIds = false,
  }) {
    final controller =
        StreamController<List<QueryDocumentSnapshot<Map<String, dynamic>>>>.broadcast();

    List<QueryDocumentSnapshot<Map<String, dynamic>>> publicDocs = const [];
    List<QueryDocumentSnapshot<Map<String, dynamic>>> privateDocs = const [];

    void emitMerged() {
      if (controller.isClosed) return;
      final byId = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
      for (final d in publicDocs) {
        byId[d.id] = d;
        if (trackEventDocIds) _knownEventDocIds.add(d.id);
      }
      for (final d in privateDocs) {
        byId[d.id] = d;
        if (trackEventDocIds) _knownEventDocIds.add(d.id);
      }
      controller.add(byId.values.toList());
    }

    final subPublic = collection
        .where(
          'visibility',
          whereIn: [
            VisibilityScope.shared.firestoreValue,
            VisibilityScope.individualTransparent.firestoreValue,
          ],
        )
        .snapshots()
        .listen(
      (snap) {
        publicDocs = snap.docs;
        emitMerged();
      },
      onError: (Object err) {
        if (!controller.isClosed) controller.addError(err);
      },
    );

    final subPrivate = collection
        .where(
          'visibility',
          isEqualTo: VisibilityScope.privateScope.firestoreValue,
        )
        .where('ownerUid', isEqualTo: viewerUid)
        .snapshots()
        .listen(
      (snap) {
        privateDocs = snap.docs;
        emitMerged();
      },
      onError: (Object err) {
        if (!controller.isClosed) controller.addError(err);
      },
    );

    controller.onCancel = () async {
      await subPublic.cancel();
      await subPrivate.cancel();
    };

    return controller.stream;
  }

  @override
  Stream<List<DetailedPlanningEventModel>> watchEvents({
    required String coupleId,
    required String viewerUid,
  }) {
    return _watchPrivacySafeCollection(
      collection: _eventsCol(coupleId),
      viewerUid: viewerUid,
      trackEventDocIds: true,
    ).map((docs) {
      final list = docs
          .where((d) => DetailedPlanningEventModel.isRegularEventDoc(d.id, d.data()))
          .map((d) => DetailedPlanningEventModel.fromFirestoreMap(
                d.data(),
                documentId: d.id,
              ))
          .toList()
        ..sort((a, b) => a.startDateTime.compareTo(b.startDateTime));
      return list;
    });
  }

  @override
  Stream<List<DetailedTaskModel>> watchTasks({
    required String coupleId,
    required String viewerUid,
  }) {
    final controller = StreamController<List<DetailedTaskModel>>.broadcast();
    List<QueryDocumentSnapshot<Map<String, dynamic>>> taskDocs = const [];
    Map<String, Map<String, dynamic>> metaByTaskId = const {};

    void emitMerged() {
      if (controller.isClosed) return;
      final list = taskDocs
          .map((d) => DetailedTaskModel.fromFirestoreMap(
                d.data(),
                documentId: d.id,
                metaEventDoc: metaByTaskId[d.id],
              ))
          .toList()
        ..sort((a, b) {
          if (a.isCompleted != b.isCompleted) {
            return a.isCompleted ? 1 : -1;
          }
          final aDue = a.dueDate ?? DateTime(2099);
          final bDue = b.dueDate ?? DateTime(2099);
          return aDue.compareTo(bDue);
        });
      controller.add(list);
    }

    final subTasks = _watchPrivacySafeCollection(
      collection: _tasksCol(coupleId),
      viewerUid: viewerUid,
    ).listen((docs) {
      taskDocs = docs;
      emitMerged();
    });

    final subMeta = _watchPrivacySafeCollection(
      collection: _eventsCol(coupleId),
      viewerUid: viewerUid,
    ).listen((docs) {
      final nextMap = <String, Map<String, dynamic>>{};
      for (final d in docs) {
        if (DetailedTaskModel.isTaskMetaDoc(d.id, d.data())) {
          final taskId = d.id.startsWith('tmeta_')
              ? d.id.substring('tmeta_'.length)
              : d.id;
          nextMap[taskId] = d.data();
        }
      }
      metaByTaskId = nextMap;
      emitMerged();
    });

    controller.onCancel = () async {
      await subTasks.cancel();
      await subMeta.cancel();
    };

    return controller.stream;
  }

  @override
  Stream<List<SharedTaskListModel>> watchTaskLists({
    required String coupleId,
    required String viewerUid,
  }) {
    return _watchPrivacySafeCollection(
      collection: _eventsCol(coupleId),
      viewerUid: viewerUid,
    ).map((docs) {
      final list = docs
          .where((d) => SharedTaskListModel.isTaskListDoc(d.id, d.data()))
          .map((d) => SharedTaskListModel.fromFirestoreMap(
                d.data(),
                documentId: d.id,
              ))
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      return list;
    });
  }

  @override
  Stream<List<WorkShiftModel>> watchWorkShifts({
    required String coupleId,
    required String viewerUid,
  }) {
    return _watchPrivacySafeCollection(
      collection: _eventsCol(coupleId),
      viewerUid: viewerUid,
      trackEventDocIds: true,
    ).map((docs) {
      final list = docs
          .where((d) => WorkShiftModel.isWorkShiftDoc(d.id, d.data()))
          .map((d) => WorkShiftModel.fromFirestoreMap(
                d.data(),
                documentId: d.id,
              ))
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      return list;
    });
  }

  @override
  Stream<List<DayOffChangeHistoryEntry>> watchDayOffHistory({
    required String coupleId,
    required String viewerUid,
  }) {
    return _watchPrivacySafeCollection(
      collection: _eventsCol(coupleId),
      viewerUid: viewerUid,
      trackEventDocIds: true,
    ).map((docs) {
      final list = docs
          .where((d) => DayOffChangeHistoryEntry.isHistoryDoc(d.id, d.data()))
          .map((d) => DayOffChangeHistoryEntry.fromFirestoreMap(
                d.data(),
                documentId: d.id,
              ))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  @override
  Stream<List<EncounterEvaluationRequestModel>> watchEvaluationRequests({
    required String coupleId,
    required String viewerUid,
  }) {
    return _watchPrivacySafeCollection(
      collection: _eventsCol(coupleId),
      viewerUid: viewerUid,
      trackEventDocIds: true,
    ).map((docs) {
      final list = docs
          .where(
            (d) =>
                EncounterEvaluationRequestModel.isEvalRequestDoc(d.id, d.data()),
          )
          .map((d) => EncounterEvaluationRequestModel.fromFirestoreMap(
                d.data(),
                documentId: d.id,
              ))
          .toList()
        ..sort((a, b) => b.eventEndAt.compareTo(a.eventEndAt));
      return list;
    });
  }

  @override
  Stream<List<EncounterPartnerEvaluationModel>> watchEvaluationResponses({
    required String coupleId,
    required String viewerUid,
  }) {
    return _watchPrivacySafeCollection(
      collection: _eventsCol(coupleId),
      viewerUid: viewerUid,
      trackEventDocIds: true,
    ).map((docs) {
      final list = docs
          .where(
            (d) => EncounterPartnerEvaluationModel.isEvalResponseDoc(
              d.id,
              d.data(),
            ),
          )
          .map((d) => EncounterPartnerEvaluationModel.fromFirestoreMap(
                d.data(),
                documentId: d.id,
              ))
          .toList()
        ..sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
      return list;
    });
  }

  @override
  Stream<List<TripPlanModel>> watchTrips({
    required String coupleId,
    required String viewerUid,
  }) {
    return _watchPrivacySafeCollection(
      collection: _eventsCol(coupleId),
      viewerUid: viewerUid,
    ).map((docs) {
      final list = docs
          .where((d) => TripPlanModel.isTripDoc(d.id, d.data()))
          .map((d) => TripPlanModel.fromFirestoreMap(
                d.data(),
                documentId: d.id,
              ))
          .toList()
        ..sort((a, b) => a.departureDate.compareTo(b.departureDate));
      return list;
    });
  }

  Future<void> _writeLog({
    required String coupleId,
    required String actorUid,
    required String actionTitle,
    required VisibilityScope scope,
  }) async {
    try {
      final logRef = _logsCol.doc();
      final nowTs = Timestamp.fromDate(DateTime.now());
      final safeTitle = actionTitle.length > 155
          ? actionTitle.substring(0, 155)
          : actionTitle;
      await logRef.set({
        'id': logRef.id,
        'coupleId': coupleId,
        'ownerUid': actorUid,
        'actionTitle': safeTitle,
        'moduleName': 'Planejamento',
        'visibility': scope.firestoreValue,
        'createdBy': actorUid,
        'createdAt': nowTs,
        'updatedBy': actorUid,
        'updatedAt': nowTs,
      });
    } catch (_) {}
  }

  @override
  Future<DetailedPlanningEventModel> createEvent({
    required DetailedPlanningEventModel event,
  }) async {
    final col = _eventsCol(event.coupleId);
    final docRef = event.id.isNotEmpty ? col.doc(event.id) : col.doc();
    final saved = event.copyWith(id: docRef.id);
    await docRef.set(saved.toFirestoreCreateMap());
    await _writeLog(
      coupleId: saved.coupleId,
      actorUid: saved.updatedByUid,
      actionTitle: 'Criou compromisso "${saved.title}" (${saved.category})',
      scope: saved.scope,
    );
    return saved;
  }

  @override
  Future<void> updateEvent({
    required DetailedPlanningEventModel updatedEvent,
    required String actorUid,
    RecurringEditScope editScope = RecurringEditScope.entireSeries,
    String? occurrenceDateKey,
  }) async {
    final col = _eventsCol(updatedEvent.coupleId);
    final masterId = updatedEvent.parentSeriesId ?? updatedEvent.id;

    if (editScope == RecurringEditScope.singleOccurrence &&
        updatedEvent.isRecurring &&
        occurrenceDateKey != null) {
      final masterSnap = await col.doc(masterId).get();
      if (masterSnap.exists && masterSnap.data() != null) {
        final masterEvent = DetailedPlanningEventModel.fromFirestoreMap(
          masterSnap.data()!,
          documentId: masterId,
        );
        final updatedExclusions = <String>{
          ...masterEvent.excludedDateKeys,
          occurrenceDateKey,
        }.toList();
        final masterUpdated = masterEvent.copyWith(
          excludedDateKeys: updatedExclusions,
          updatedAt: DateTime.now(),
          updatedByUid: actorUid,
        );
        await col.doc(masterId).update(masterUpdated.toFirestoreUpdateMap());
      }

      final singleRef = col.doc();
      final standalone = updatedEvent.copyWith(
        id: singleRef.id,
        ownerUid: actorUid,
        recurrence: EventRecurrenceType.none,
        excludedDateKeys: const [],
        parentSeriesId: masterId,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        updatedByUid: actorUid,
      );
      await singleRef.set(standalone.toFirestoreCreateMap());
      await _writeLog(
        coupleId: updatedEvent.coupleId,
        actorUid: actorUid,
        actionTitle:
            'Editou ocorrência ($occurrenceDateKey) de "${updatedEvent.title}"',
        scope: updatedEvent.scope,
      );
      return;
    }

    final toSave = updatedEvent.copyWith(
      id: masterId,
      updatedAt: DateTime.now(),
      updatedByUid: actorUid,
    );
    await col.doc(masterId).update(toSave.toFirestoreUpdateMap());
    await _writeLog(
      coupleId: toSave.coupleId,
      actorUid: actorUid,
      actionTitle: toSave.isCancelled
          ? 'Cancelou compromisso "${toSave.title}"'
          : 'Atualizou compromisso "${toSave.title}"',
      scope: toSave.scope,
    );
  }

  @override
  Future<void> deleteEvent({
    required DetailedPlanningEventModel event,
    required String actorUid,
    RecurringEditScope deleteScope = RecurringEditScope.entireSeries,
    String? occurrenceDateKey,
  }) async {
    final col = _eventsCol(event.coupleId);
    final masterId = event.parentSeriesId ?? event.id;

    if (deleteScope == RecurringEditScope.singleOccurrence &&
        event.isRecurring &&
        occurrenceDateKey != null) {
      final masterSnap = await col.doc(masterId).get();
      if (masterSnap.exists && masterSnap.data() != null) {
        final masterEvent = DetailedPlanningEventModel.fromFirestoreMap(
          masterSnap.data()!,
          documentId: masterId,
        );
        final updatedExclusions = <String>{
          ...masterEvent.excludedDateKeys,
          occurrenceDateKey,
        }.toList();
        final masterUpdated = masterEvent.copyWith(
          excludedDateKeys: updatedExclusions,
          updatedAt: DateTime.now(),
          updatedByUid: actorUid,
        );
        await col.doc(masterId).update(masterUpdated.toFirestoreUpdateMap());
        await _writeLog(
          coupleId: event.coupleId,
          actorUid: actorUid,
          actionTitle:
              'Removeu ocorrência ($occurrenceDateKey) de "${event.title}"',
          scope: event.scope,
        );
        return;
      }
    }

    await col.doc(masterId).delete();
    await _writeLog(
      coupleId: event.coupleId,
      actorUid: actorUid,
      actionTitle: 'Excluiu compromisso "${event.title}"',
      scope: event.scope,
    );
  }

  @override
  Future<DetailedTaskModel> createTask({
    required DetailedTaskModel task,
  }) async {
    final taskCol = _tasksCol(task.coupleId);
    final docRef = task.id.isNotEmpty ? taskCol.doc(task.id) : taskCol.doc();
    final saved = task.copyWith(id: docRef.id);
    final metaId = 'tmeta_${saved.id}';
    final metaRef = _eventsCol(saved.coupleId).doc(metaId);
    final nowTs = Timestamp.fromDate(saved.createdAt);

    final batch = _firestore.batch();
    batch.set(docRef, saved.toFirestoreTaskCreateMap());
    batch.set(metaRef, {
      'id': metaId,
      'coupleId': saved.coupleId,
      'ownerUid': saved.ownerUid,
      'title': saved.title.trim(),
      'notes': saved.encodeMetadataNotes(),
      'eventType': 'task_meta',
      'eventDate': nowTs,
      'visibility': saved.scope.firestoreValue,
      'createdBy': saved.ownerUid,
      'createdAt': nowTs,
      'updatedBy': saved.updatedByUid,
      'updatedAt': Timestamp.fromDate(saved.updatedAt),
    });
    await batch.commit();

    await _writeLog(
      coupleId: saved.coupleId,
      actorUid: saved.updatedByUid,
      actionTitle:
          'Criou tarefa "${saved.title}" para ${saved.assignedToName}',
      scope: saved.scope,
    );
    return saved;
  }

  @override
  Future<DetailedTaskModel> updateTask({
    required DetailedTaskModel task,
  }) async {
    final docRef = _tasksCol(task.coupleId).doc(task.id);
    final metaId = 'tmeta_${task.id}';
    final metaRef = _eventsCol(task.coupleId).doc(metaId);
    final updatedTs = Timestamp.fromDate(task.updatedAt);

    final batch = _firestore.batch();
    batch.update(docRef, task.toFirestoreTaskUpdateMap());
    batch.update(metaRef, {
      'title': task.title.trim(),
      'notes': task.encodeMetadataNotes(),
      'eventType': 'task_meta',
      'eventDate': updatedTs,
      'visibility': task.scope.firestoreValue,
      'updatedBy': task.updatedByUid,
      'updatedAt': updatedTs,
    });
    await batch.commit();

    await _writeLog(
      coupleId: task.coupleId,
      actorUid: task.updatedByUid,
      actionTitle: task.isCompleted
          ? 'Concluiu tarefa "${task.title}"'
          : 'Atualizou tarefa "${task.title}" (${task.status.label})',
      scope: task.scope,
    );
    return task;
  }

  @override
  Future<void> deleteTask({
    required String coupleId,
    required String taskId,
    required String actorUid,
    required String taskTitle,
    required VisibilityScope scope,
  }) async {
    final batch = _firestore.batch();
    batch.delete(_tasksCol(coupleId).doc(taskId));
    batch.delete(_eventsCol(coupleId).doc('tmeta_$taskId'));
    await batch.commit();
    await _writeLog(
      coupleId: coupleId,
      actorUid: actorUid,
      actionTitle: 'Excluiu tarefa "$taskTitle"',
      scope: scope,
    );
  }

  @override
  Future<SharedTaskListModel> upsertTaskList({
    required SharedTaskListModel taskList,
  }) async {
    try {
      final col = _eventsCol(taskList.coupleId);
      final docId = taskList.id.startsWith('tlist_')
          ? taskList.id
          : 'tlist_${DateTime.now().microsecondsSinceEpoch}';
      final saved = taskList.copyWith(id: docId);
      final existingIds = await _collectKnownEventDocIds(
        coupleId: saved.coupleId,
        viewerUid: saved.updatedByUid,
      );
      if (existingIds.contains(docId)) {
        await col.doc(docId).update(saved.toFirestoreUpdateMap());
      } else {
        await col.doc(docId).set(saved.toFirestoreCreateMap());
        _knownEventDocIds.add(docId);
      }
      await _writeLog(
        coupleId: saved.coupleId,
        actorUid: saved.updatedByUid,
        actionTitle: 'Salvou lista compartilhada "${saved.name}"',
        scope: saved.scope,
      );
      return saved;
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'salvar a lista compartilhada');
    }
  }

  @override
  Future<void> deleteTaskList({
    required String coupleId,
    required String listId,
    required String actorUid,
  }) async {
    try {
      await _eventsCol(coupleId).doc(listId).delete();
      _knownEventDocIds.remove(listId);
      await _writeLog(
        coupleId: coupleId,
        actorUid: actorUid,
        actionTitle: 'Removeu lista de tarefas',
        scope: VisibilityScope.shared,
      );
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'remover a lista de tarefas');
    }
  }

  @override
  Future<WorkShiftModel> upsertWorkShift({
    required WorkShiftModel shift,
  }) async {
    try {
      final col = _eventsCol(shift.coupleId);
      final docId = shift.id.startsWith('shift_')
          ? shift.id
          : 'shift_${shift.memberUid}_${shift.dateKey}';
      final saved = shift.copyWith(id: docId);
      final existingIds = await _collectKnownEventDocIds(
        coupleId: saved.coupleId,
        viewerUid: saved.updatedByUid,
      );
      if (existingIds.contains(docId)) {
        await col.doc(docId).update(saved.toFirestoreUpdateMap());
      } else {
        await col
            .doc(docId)
            .set(saved.toFirestoreCreateMap(creatorUid: saved.updatedByUid));
        _knownEventDocIds.add(docId);
      }
      await _writeLog(
        coupleId: saved.coupleId,
        actorUid: saved.updatedByUid,
        actionTitle:
            'Registrou escala (${saved.shiftType.label}) de ${saved.memberName} em ${saved.dateKey}',
        scope: saved.scope,
      );
      return saved;
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'salvar a escala/folga');
    }
  }

  @override
  Future<List<WorkShiftModel>> saveConfirmedOcrShifts({
    required List<WorkShiftModel> shifts,
    required String actorUid,
  }) async {
    if (shifts.isEmpty) return const [];
    try {
      final coupleId = shifts.first.coupleId;
      final col = _eventsCol(coupleId);
      final existingIds = await _collectKnownEventDocIds(
        coupleId: coupleId,
        viewerUid: actorUid,
      );
      final List<WorkShiftModel> savedList = [];

      for (int i = 0; i < shifts.length; i++) {
        final s = shifts[i];
        final docId = s.id.startsWith('shift_')
            ? s.id
            : 'shift_ocr_${s.memberUid}_${s.dateKey}_$i';
        final saved = s.copyWith(
          id: docId,
          sourceType: s.sourceType == 'ocr' ? 'ocr' : s.sourceType,
          updatedByUid: actorUid,
        );
        if (existingIds.contains(docId)) {
          await col.doc(docId).update(saved.toFirestoreUpdateMap());
        } else {
          await col
              .doc(docId)
              .set(saved.toFirestoreCreateMap(creatorUid: actorUid));
          _knownEventDocIds.add(docId);
        }
        savedList.add(saved);
      }

      await _writeLog(
        coupleId: coupleId,
        actorUid: actorUid,
        actionTitle:
            'Importou e confirmou ${savedList.length} dia(s) de escala/folga',
        scope: VisibilityScope.shared,
      );
      return savedList;
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'confirmar os registros importados');
    }
  }

  @override
  Future<List<WorkShiftModel>> saveDayOffCalendarBatch({
    required String coupleId,
    required String memberUid,
    required String memberName,
    required String actorUid,
    required String actorName,
    required String monthKey,
    required List<WorkShiftModel> shiftsToUpsert,
    required List<String> shiftIdsToDelete,
    required List<String> addedDateKeys,
    required List<String> removedDateKeys,
    required String sourceType,
    required String summary,
    VisibilityScope scope = VisibilityScope.shared,
    bool notifyPartner = true,
  }) async {
    try {
      final col = _eventsCol(coupleId);
      final existingIds = await _collectKnownEventDocIds(
        coupleId: coupleId,
        viewerUid: actorUid,
      );

      final batch = _firestore.batch();
      final List<WorkShiftModel> savedList = [];

      for (final s in shiftsToUpsert) {
        final docId = s.id.startsWith('shift_')
            ? s.id
            : 'shift_${s.memberUid}_${s.dateKey}';
        final saved = s.copyWith(id: docId, updatedByUid: actorUid);
        if (existingIds.contains(docId)) {
          batch.update(col.doc(docId), saved.toFirestoreUpdateMap());
        } else {
          batch.set(
            col.doc(docId),
            saved.toFirestoreCreateMap(creatorUid: actorUid),
          );
          _knownEventDocIds.add(docId);
        }
        savedList.add(saved);
      }

      for (final delId in shiftIdsToDelete) {
        if (existingIds.contains(delId)) {
          batch.delete(col.doc(delId));
          _knownEventDocIds.remove(delId);
        }
      }

      // Grava registro de histórico das alterações de folga
      final histId = 'dofh_${DateTime.now().microsecondsSinceEpoch}';
      final histEntry = DayOffChangeHistoryEntry(
        id: histId,
        coupleId: coupleId,
        memberUid: memberUid,
        memberName: memberName,
        actorUid: actorUid,
        actorName: actorName,
        monthKey: monthKey,
        addedDateKeys: addedDateKeys,
        removedDateKeys: removedDateKeys,
        sourceType: sourceType,
        summary: summary,
        createdAt: DateTime.now(),
        scope: scope,
      );
      batch.set(col.doc(histId), histEntry.toFirestoreCreateMap());
      _knownEventDocIds.add(histId);

      // Enfileira notificação push para o parceiro (via Cloud Function FCM) se compartilhado
      if (notifyPartner && scope != VisibilityScope.privateScope) {
        final notifId = 'notif_dayoff_${DateTime.now().microsecondsSinceEpoch}';
        final now = DateTime.now();
        final notifTitle = 'Folgas atualizadas • $memberName';
        final payload = jsonEncode({
          'kind': 'day_off_updated',
          'title': notifTitle,
          'body': summary,
          'refId': monthKey,
          'dispatched': false,
        });
        batch.set(col.doc(notifId), {
          'id': notifId,
          'coupleId': coupleId,
          'ownerUid': actorUid,
          'title': notifTitle.length > 118
              ? notifTitle.substring(0, 118)
              : notifTitle,
          'notes': '$summary\n||OSN5:$payload',
          'eventType': 'push_dispatch',
          'eventDate': Timestamp.fromDate(now),
          'visibility': VisibilityScope.shared.firestoreValue,
          'createdBy': actorUid,
          'createdAt': Timestamp.fromDate(now),
          'updatedBy': actorUid,
          'updatedAt': Timestamp.fromDate(now),
        });
        _knownEventDocIds.add(notifId);
      }

      await batch.commit();
      await _writeLog(
        coupleId: coupleId,
        actorUid: actorUid,
        actionTitle: summary,
        scope: scope,
      );
      return savedList;
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'salvar o calendário de folgas');
    }
  }

  @override
  Future<void> deleteWorkShift({
    required String coupleId,
    required String shiftId,
    required String actorUid,
  }) async {
    try {
      await _eventsCol(coupleId).doc(shiftId).delete();
      _knownEventDocIds.remove(shiftId);
      await _writeLog(
        coupleId: coupleId,
        actorUid: actorUid,
        actionTitle: 'Removeu registro de escala/folga',
        scope: VisibilityScope.shared,
      );
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'remover o registro de escala/folga');
    }
  }

  bool _isValidEvalUid(String uid) {
    final trimmed = uid.trim();
    return trimmed.isNotEmpty && !trimmed.startsWith('pending_');
  }

  @override
  Future<void> ensureEvaluationRequest({
    required EncounterEvaluationRequestModel request,
    bool dispatchPushRequest = true,
  }) async {
    try {
      final col = _eventsCol(request.coupleId);
      final reqRef = col.doc(request.id);
      final notifId = 'notif_evreq_${request.id}';
      final notifRef = col.doc(notifId);

      await _firestore.runTransaction((tx) async {
        final reqSnap = await tx.get(reqRef);
        final notifSnap = dispatchPushRequest ? await tx.get(notifRef) : null;
        if (reqSnap.exists) {
          return;
        }

        tx.set(reqRef, request.toFirestoreCreateMap());

        if (dispatchPushRequest && notifSnap != null && !notifSnap.exists) {
          final now = DateTime.now();
          final body =
              'O encontro "${request.eventTitle}" terminou! Responda "Como foi nosso encontro?".';
          final payload = jsonEncode({
            'kind': 'encounter_eval_request',
            'title': 'Como foi nosso encontro?',
            'body': body,
            'refId': request.id,
            'targetUids': request.participantUids,
            'dispatched': false,
          });
          tx.set(notifRef, {
            'id': notifId,
            'coupleId': request.coupleId,
            'ownerUid': request.updatedByUid,
            'title': 'Como foi nosso encontro?',
            'notes': '$body\n||OSN5:$payload',
            'eventType': 'push_dispatch',
            'eventDate': Timestamp.fromDate(now),
            'visibility': VisibilityScope.shared.firestoreValue,
            'createdBy': request.updatedByUid,
            'createdAt': Timestamp.fromDate(now),
            'updatedBy': request.updatedByUid,
            'updatedAt': Timestamp.fromDate(now),
          });
        }
      });

      _knownEventDocIds.add(request.id);
      if (dispatchPushRequest) {
        _knownEventDocIds.add(notifId);
      }
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'criar a solicitação de avaliação');
    }
  }

  @override
  Future<void> submitEncounterEvaluation({
    required EncounterEvaluationRequestModel request,
    required EncounterPartnerEvaluationModel response,
    required List<String> partnerUids,
  }) async {
    try {
      final col = _eventsCol(request.coupleId);
      final reqRef = col.doc(request.id);
      final respRef = col.doc(response.id);

      final bool bothSubmitted = await _firestore.runTransaction<bool>((tx) async {
        final reqSnap = await tx.get(reqRef);
        final respSnap = await tx.get(respRef);

        final serverReq = (reqSnap.exists && reqSnap.data() != null)
            ? EncounterEvaluationRequestModel.fromFirestoreMap(
                reqSnap.data()!,
                documentId: reqSnap.id,
              )
            : request;

        if (respSnap.exists) {
          final existingData = respSnap.data();
          final existingOwner =
              (existingData?['ownerUid'] as String?) ?? response.authorUid;
          if (existingOwner != response.authorUid) {
            throw const CoupleSpaceException(
              'Um integrante não pode alterar a avaliação do outro.',
              code: 'permission-denied',
            );
          }
          throw const CoupleSpaceException(
            'Você já enviou sua avaliação para este encontro.',
            code: 'already-exists',
          );
        }

        if (serverReq.hasSubmitted(response.authorUid)) {
          throw const CoupleSpaceException(
            'Você já enviou sua avaliação para este encontro.',
            code: 'already-exists',
          );
        }

        final now = DateTime.now();
        final mergedParticipants = <String>{
          ...serverReq.participantUids,
          ...request.participantUids,
          ...partnerUids,
          response.authorUid,
        }.where(_isValidEvalUid).toList();

        final updatedSubs = <String>{
          ...serverReq.normalizedSubmittedUids,
          ...request.normalizedSubmittedUids,
          response.authorUid,
        }.where(_isValidEvalUid).toList();

        final bool completedByBoth = updatedSubs.length >= 2;

        final savedResponse = response.copyWith(
          scope: completedByBoth
              ? VisibilityScope.individualTransparent
              : VisibilityScope.privateScope,
          updatedAt: now,
        );
        final updatedReq = serverReq.copyWith(
          participantUids: mergedParticipants,
          submittedUids: updatedSubs,
          updatedAt: now,
          updatedByUid: response.authorUid,
        );

        if (reqSnap.exists) {
          tx.update(reqRef, updatedReq.toFirestoreUpdateMap());
        } else {
          tx.set(reqRef, updatedReq.toFirestoreCreateMap());
        }
        tx.set(respRef, savedResponse.toFirestoreCreateMap());
        return completedByBoth;
      });

      _knownEventDocIds.add(request.id);
      _knownEventDocIds.add(response.id);

      // Dispara notificação para o parceiro somente após o commit da transação
      final otherUids =
          partnerUids.where((u) => _isValidEvalUid(u) && u != response.authorUid).toList();
      if (otherUids.isNotEmpty) {
        final notifId =
            'notif_evalsub_${DateTime.now().microsecondsSinceEpoch}';
        final now = DateTime.now();
        final notifTitle = bothSubmitted
            ? 'Avaliação do encontro completa!'
            : '${response.authorName} avaliou o encontro!';
        final notifBody = bothSubmitted
            ? 'Vocês dois responderam sobre "${request.eventTitle}". Confira a média e os destaques!'
            : 'Responda sua avaliação sobre "${request.eventTitle}" para liberar o resultado completo.';
        final payload = jsonEncode({
          'kind': bothSubmitted ? 'encounter_eval_unlocked' : 'partner_submitted_eval',
          'title': notifTitle,
          'body': notifBody,
          'refId': request.id,
          'targetUids': otherUids,
          'dispatched': false,
        });
        await col.doc(notifId).set({
          'id': notifId,
          'coupleId': request.coupleId,
          'ownerUid': response.authorUid,
          'title': notifTitle.length > 118
              ? notifTitle.substring(0, 118)
              : notifTitle,
          'notes': '$notifBody\n||OSN5:$payload',
          'eventType': 'push_dispatch',
          'eventDate': Timestamp.fromDate(now),
          'visibility': VisibilityScope.shared.firestoreValue,
          'createdBy': response.authorUid,
          'createdAt': Timestamp.fromDate(now),
          'updatedBy': response.authorUid,
          'updatedAt': Timestamp.fromDate(now),
        });
        _knownEventDocIds.add(notifId);
      }

      await _writeLog(
        coupleId: request.coupleId,
        actorUid: response.authorUid,
        actionTitle:
            '${response.authorName} enviou a avaliação do encontro "${request.eventTitle}"',
        scope: VisibilityScope.shared,
      );
    } on CoupleSpaceException {
      rethrow;
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'salvar sua avaliação do encontro');
    }
  }

  @override
  Future<void> unlockOwnEvaluation({
    required EncounterPartnerEvaluationModel evaluation,
  }) async {
    if (evaluation.scope != VisibilityScope.privateScope) return;
    try {
      final unlocked = evaluation.copyWith(
        scope: VisibilityScope.individualTransparent,
        updatedAt: DateTime.now(),
      );
      await _eventsCol(evaluation.coupleId)
          .doc(evaluation.id)
          .update(unlocked.toFirestoreUpdateMap());
    } on FirebaseException catch (_) {
      // Será retentado automaticamente na próxima sincronização ou via Cloud Function.
    }
  }

  @override
  Future<void> repairEvaluationRequestState({
    required EncounterEvaluationRequestModel request,
    required List<String> confirmedSubmittedUids,
    required String actorUid,
  }) async {
    final validConfirmed =
        confirmedSubmittedUids.where(_isValidEvalUid).toSet();
    if (validConfirmed.isEmpty) return;

    try {
      final reqRef = _eventsCol(request.coupleId).doc(request.id);
      await _firestore.runTransaction((tx) async {
        final reqSnap = await tx.get(reqRef);
        final serverReq = (reqSnap.exists && reqSnap.data() != null)
            ? EncounterEvaluationRequestModel.fromFirestoreMap(
                reqSnap.data()!,
                documentId: reqSnap.id,
              )
            : request;

        final existingSubs = serverReq.normalizedSubmittedUids.toSet();
        final existingParts =
            serverReq.participantUids.where(_isValidEvalUid).toSet();
        final desiredParts = <String>{
          ...existingParts,
          ...request.participantUids.where(_isValidEvalUid),
          ...validConfirmed,
        };
        final missingSubs = validConfirmed.difference(existingSubs);
        final missingParts = desiredParts.difference(existingParts);
        if (reqSnap.exists && missingSubs.isEmpty && missingParts.isEmpty) {
          return;
        }

        final repaired = serverReq.copyWith(
          participantUids: desiredParts.toList(),
          submittedUids: <String>{...existingSubs, ...validConfirmed}.toList(),
          updatedAt: DateTime.now(),
          updatedByUid: actorUid,
        );
        if (reqSnap.exists) {
          tx.update(reqRef, repaired.toFirestoreUpdateMap());
        } else {
          tx.set(reqRef, repaired.toFirestoreCreateMap());
        }
      });
      _knownEventDocIds.add(request.id);
    } on FirebaseException catch (_) {
      // Auto-reparo silencioso será retentado na próxima sincronização.
    }
  }

  @override
  Future<void> updateEvaluationReminderPreferences({
    required EncounterEvaluationRequestModel request,
    required String actorUid,
    required bool enabled,
    required int intervalHours,
    String? notifyPartnerMessage,
  }) async {
    try {
      final col = _eventsCol(request.coupleId);
      final reqRef = col.doc(request.id);

      final missingPartnerUids = await _firestore.runTransaction<List<String>>((
        tx,
      ) async {
        final reqSnap = await tx.get(reqRef);
        final serverReq = (reqSnap.exists && reqSnap.data() != null)
            ? EncounterEvaluationRequestModel.fromFirestoreMap(
                reqSnap.data()!,
                documentId: reqSnap.id,
              )
            : request;

        final validParticipants = <String>{
          ...serverReq.participantUids,
          ...request.participantUids,
        }.where(_isValidEvalUid).toList();
        final currentSubs = serverReq.normalizedSubmittedUids;
        final missing = validParticipants
            .where((u) => !currentSubs.contains(u))
            .toList();

        final remSet = <String>{...serverReq.reminderEnabledForUids};
        if (enabled && missing.isNotEmpty) {
          remSet.addAll(missing);
          remSet.add(actorUid);
        } else {
          remSet.remove(actorUid);
        }

        final updated = serverReq.copyWith(
          participantUids: validParticipants,
          reminderEnabledForUids: remSet.toList(),
          reminderIntervalHours: intervalHours,
          lastReminderSentAt:
              (notifyPartnerMessage != null && missing.isNotEmpty)
                  ? DateTime.now()
                  : serverReq.lastReminderSentAt,
          updatedAt: DateTime.now(),
          updatedByUid: actorUid,
        );

        if (reqSnap.exists) {
          tx.update(reqRef, updated.toFirestoreUpdateMap());
        } else {
          tx.set(reqRef, updated.toFirestoreCreateMap());
        }
        return missing;
      });

      _knownEventDocIds.add(request.id);

      if (notifyPartnerMessage != null &&
          notifyPartnerMessage.trim().isNotEmpty &&
          missingPartnerUids.isNotEmpty) {
        final notifId = 'notif_evrem_${DateTime.now().microsecondsSinceEpoch}';
        final now = DateTime.now();
        final payload = jsonEncode({
          'kind': 'encounter_eval_reminder',
          'title': 'Lembrete: Como foi nosso encontro?',
          'body': notifyPartnerMessage.trim(),
          'refId': request.id,
          'targetUids': missingPartnerUids,
          'dispatched': false,
        });
        await col.doc(notifId).set({
          'id': notifId,
          'coupleId': request.coupleId,
          'ownerUid': actorUid,
          'title': 'Lembrete: Como foi nosso encontro?',
          'notes': '${notifyPartnerMessage.trim()}\n||OSN5:$payload',
          'eventType': 'push_dispatch',
          'eventDate': Timestamp.fromDate(now),
          'visibility': VisibilityScope.shared.firestoreValue,
          'createdBy': actorUid,
          'createdAt': Timestamp.fromDate(now),
          'updatedBy': actorUid,
          'updatedAt': Timestamp.fromDate(now),
        });
        _knownEventDocIds.add(notifId);
      }
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'configurar lembrete de avaliação');
    }
  }

  @override
  Future<TripPlanModel> upsertTripPlan({
    required TripPlanModel trip,
  }) async {
    try {
      final col = _eventsCol(trip.coupleId);
      final docId = trip.id.startsWith('trip_')
          ? trip.id
          : 'trip_${DateTime.now().microsecondsSinceEpoch}';
      final saved = trip.copyWith(id: docId);
      final existingIds = await _collectKnownEventDocIds(
        coupleId: saved.coupleId,
        viewerUid: saved.updatedByUid,
      );
      if (existingIds.contains(docId)) {
        await col.doc(docId).update(saved.toFirestoreUpdateMap());
      } else {
        await col.doc(docId).set(saved.toFirestoreCreateMap());
        _knownEventDocIds.add(docId);
      }
      await _writeLog(
        coupleId: saved.coupleId,
        actorUid: saved.updatedByUid,
        actionTitle:
            'Planejou roteiro "${saved.name}" (${saved.destination})',
        scope: saved.scope,
      );
      return saved;
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'salvar o roteiro de viagem');
    }
  }

  @override
  Future<void> deleteTripPlan({
    required String coupleId,
    required String tripId,
    required String actorUid,
  }) async {
    try {
      await _eventsCol(coupleId).doc(tripId).delete();
      _knownEventDocIds.remove(tripId);
      await _writeLog(
        coupleId: coupleId,
        actorUid: actorUid,
        actionTitle: 'Excluiu planejamento de viagem/passeio',
        scope: VisibilityScope.shared,
      );
    } on FirebaseException catch (e) {
      _throwMappedFirestoreError(e, 'excluir o roteiro de viagem');
    }
  }
}

/// Implementação em memória para testes unitários/widgets rápidos e determinísticos.
class InMemoryPlanningRepository implements PlanningRepository {
  InMemoryPlanningRepository({this.autoUnlockPartnerResponses = true});

  final bool autoUnlockPartnerResponses;
  final List<DetailedPlanningEventModel> _events = [];
  final List<DetailedTaskModel> _tasks = [];
  final List<SharedTaskListModel> _taskLists = [];
  final List<WorkShiftModel> _shifts = [];
  final List<DayOffChangeHistoryEntry> _dayOffHistory = [];
  final List<EncounterEvaluationRequestModel> _evalRequests = [];
  final List<EncounterPartnerEvaluationModel> _evalResponses = [];
  final List<TripPlanModel> _trips = [];
  final List<Map<String, String>> dispatchedNotifications = [];

  final StreamController<void> _changeController =
      StreamController<void>.broadcast();

  void _notify() {
    if (!_changeController.isClosed) {
      _changeController.add(null);
    }
  }

  bool _canView(VisibilityScope scope, String ownerUid, String viewerUid) {
    return scope.canPartnerRead(isAuthor: ownerUid == viewerUid);
  }

  List<DetailedPlanningEventModel> visibleEventsSync(
    String coupleId,
    String viewerUid,
  ) {
    return _events
        .where((e) =>
            e.coupleId == coupleId &&
            _canView(e.scope, e.ownerUid, viewerUid))
        .toList()
      ..sort((a, b) => a.startDateTime.compareTo(b.startDateTime));
  }

  @override
  Stream<List<DetailedPlanningEventModel>> watchEvents({
    required String coupleId,
    required String viewerUid,
  }) async* {
    yield visibleEventsSync(coupleId, viewerUid);
    await for (final _ in _changeController.stream) {
      yield visibleEventsSync(coupleId, viewerUid);
    }
  }

  List<DetailedTaskModel> visibleTasksSync(String coupleId, String viewerUid) {
    return _tasks
        .where((t) =>
            t.coupleId == coupleId &&
            _canView(t.scope, t.ownerUid, viewerUid))
        .toList()
      ..sort((a, b) {
        if (a.isCompleted != b.isCompleted) {
          return a.isCompleted ? 1 : -1;
        }
        final aDue = a.dueDate ?? DateTime(2099);
        final bDue = b.dueDate ?? DateTime(2099);
        return aDue.compareTo(bDue);
      });
  }

  @override
  Stream<List<DetailedTaskModel>> watchTasks({
    required String coupleId,
    required String viewerUid,
  }) async* {
    yield visibleTasksSync(coupleId, viewerUid);
    await for (final _ in _changeController.stream) {
      yield visibleTasksSync(coupleId, viewerUid);
    }
  }

  List<SharedTaskListModel> visibleTaskListsSync(
    String coupleId,
    String viewerUid,
  ) {
    return _taskLists
        .where((l) =>
            l.coupleId == coupleId &&
            _canView(l.scope, l.ownerUid, viewerUid))
        .toList();
  }

  @override
  Stream<List<SharedTaskListModel>> watchTaskLists({
    required String coupleId,
    required String viewerUid,
  }) async* {
    yield visibleTaskListsSync(coupleId, viewerUid);
    await for (final _ in _changeController.stream) {
      yield visibleTaskListsSync(coupleId, viewerUid);
    }
  }

  List<WorkShiftModel> visibleShiftsSync(String coupleId, String viewerUid) {
    return _shifts
        .where((s) =>
            s.coupleId == coupleId &&
            _canView(s.scope, s.memberUid, viewerUid))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  @override
  Stream<List<WorkShiftModel>> watchWorkShifts({
    required String coupleId,
    required String viewerUid,
  }) async* {
    yield visibleShiftsSync(coupleId, viewerUid);
    await for (final _ in _changeController.stream) {
      yield visibleShiftsSync(coupleId, viewerUid);
    }
  }

  List<DayOffChangeHistoryEntry> visibleHistorySync(
    String coupleId,
    String viewerUid,
  ) {
    return _dayOffHistory
        .where((h) =>
            h.coupleId == coupleId &&
            _canView(h.scope, h.actorUid, viewerUid))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Stream<List<DayOffChangeHistoryEntry>> watchDayOffHistory({
    required String coupleId,
    required String viewerUid,
  }) async* {
    yield visibleHistorySync(coupleId, viewerUid);
    await for (final _ in _changeController.stream) {
      yield visibleHistorySync(coupleId, viewerUid);
    }
  }

  @override
  Stream<List<EncounterEvaluationRequestModel>> watchEvaluationRequests({
    required String coupleId,
    required String viewerUid,
  }) async* {
    yield _evalRequests.where((r) => r.coupleId == coupleId).toList()
      ..sort((a, b) => b.eventEndAt.compareTo(a.eventEndAt));
    await for (final _ in _changeController.stream) {
      yield _evalRequests.where((r) => r.coupleId == coupleId).toList()
        ..sort((a, b) => b.eventEndAt.compareTo(a.eventEndAt));
    }
  }

  List<EncounterPartnerEvaluationModel> visibleEvalResponsesSync(
    String coupleId,
    String viewerUid,
  ) {
    return _evalResponses
        .where((r) =>
            r.coupleId == coupleId &&
            _canView(r.scope, r.authorUid, viewerUid))
        .toList()
      ..sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
  }

  @override
  Stream<List<EncounterPartnerEvaluationModel>> watchEvaluationResponses({
    required String coupleId,
    required String viewerUid,
  }) async* {
    yield visibleEvalResponsesSync(coupleId, viewerUid);
    await for (final _ in _changeController.stream) {
      yield visibleEvalResponsesSync(coupleId, viewerUid);
    }
  }

  List<TripPlanModel> visibleTripsSync(String coupleId, String viewerUid) {
    return _trips
        .where((t) =>
            t.coupleId == coupleId &&
            _canView(t.scope, t.ownerUid, viewerUid))
        .toList()
      ..sort((a, b) => a.departureDate.compareTo(b.departureDate));
  }

  @override
  Stream<List<TripPlanModel>> watchTrips({
    required String coupleId,
    required String viewerUid,
  }) async* {
    yield visibleTripsSync(coupleId, viewerUid);
    await for (final _ in _changeController.stream) {
      yield visibleTripsSync(coupleId, viewerUid);
    }
  }

  @override
  Future<DetailedPlanningEventModel> createEvent({
    required DetailedPlanningEventModel event,
  }) async {
    final id = event.id.isNotEmpty
        ? event.id
        : 'ev_${DateTime.now().microsecondsSinceEpoch}_${_events.length}';
    final saved = event.copyWith(id: id);
    _events.removeWhere((e) => e.id == id);
    _events.add(saved);
    _notify();
    return saved;
  }

  @override
  Future<void> updateEvent({
    required DetailedPlanningEventModel updatedEvent,
    required String actorUid,
    RecurringEditScope editScope = RecurringEditScope.entireSeries,
    String? occurrenceDateKey,
  }) async {
    final masterId = updatedEvent.parentSeriesId ?? updatedEvent.id;
    final idx = _events.indexWhere((e) => e.id == masterId);

    if (editScope == RecurringEditScope.singleOccurrence &&
        updatedEvent.isRecurring &&
        occurrenceDateKey != null &&
        idx >= 0) {
      final master = _events[idx];
      final newExclusions = <String>{
        ...master.excludedDateKeys,
        occurrenceDateKey,
      }.toList();
      _events[idx] = master.copyWith(
        excludedDateKeys: newExclusions,
        updatedAt: DateTime.now(),
        updatedByUid: actorUid,
      );

      final singleId =
          'ev_single_${DateTime.now().microsecondsSinceEpoch}_${_events.length}';
      _events.add(
        updatedEvent.copyWith(
          id: singleId,
          recurrence: EventRecurrenceType.none,
          excludedDateKeys: const [],
          parentSeriesId: masterId,
          updatedAt: DateTime.now(),
          updatedByUid: actorUid,
        ),
      );
      _notify();
      return;
    }

    if (idx >= 0) {
      _events[idx] = updatedEvent.copyWith(
        id: masterId,
        updatedAt: DateTime.now(),
        updatedByUid: actorUid,
      );
      _notify();
    }
  }

  @override
  Future<void> deleteEvent({
    required DetailedPlanningEventModel event,
    required String actorUid,
    RecurringEditScope deleteScope = RecurringEditScope.entireSeries,
    String? occurrenceDateKey,
  }) async {
    final masterId = event.parentSeriesId ?? event.id;
    final idx = _events.indexWhere((e) => e.id == masterId);

    if (deleteScope == RecurringEditScope.singleOccurrence &&
        event.isRecurring &&
        occurrenceDateKey != null &&
        idx >= 0) {
      final master = _events[idx];
      final newExclusions = <String>{
        ...master.excludedDateKeys,
        occurrenceDateKey,
      }.toList();
      _events[idx] = master.copyWith(
        excludedDateKeys: newExclusions,
        updatedAt: DateTime.now(),
        updatedByUid: actorUid,
      );
      _notify();
      return;
    }

    _events.removeWhere((e) => e.id == masterId);
    _notify();
  }

  @override
  Future<DetailedTaskModel> createTask({
    required DetailedTaskModel task,
  }) async {
    final id = task.id.isNotEmpty
        ? task.id
        : 'task_${DateTime.now().microsecondsSinceEpoch}_${_tasks.length}';
    final saved = task.copyWith(id: id);
    _tasks.removeWhere((t) => t.id == id);
    _tasks.add(saved);
    _notify();
    return saved;
  }

  @override
  Future<DetailedTaskModel> updateTask({
    required DetailedTaskModel task,
  }) async {
    final idx = _tasks.indexWhere((t) => t.id == task.id);
    if (idx >= 0) {
      _tasks[idx] = task;
    } else {
      _tasks.add(task);
    }
    _notify();
    return task;
  }

  @override
  Future<void> deleteTask({
    required String coupleId,
    required String taskId,
    required String actorUid,
    required String taskTitle,
    required VisibilityScope scope,
  }) async {
    _tasks.removeWhere((t) => t.id == taskId);
    _notify();
  }

  @override
  Future<SharedTaskListModel> upsertTaskList({
    required SharedTaskListModel taskList,
  }) async {
    final id = taskList.id.startsWith('tlist_')
        ? taskList.id
        : 'tlist_${DateTime.now().microsecondsSinceEpoch}_${_taskLists.length}';
    final saved = taskList.copyWith(id: id);
    _taskLists.removeWhere((l) => l.id == id);
    _taskLists.add(saved);
    _notify();
    return saved;
  }

  @override
  Future<void> deleteTaskList({
    required String coupleId,
    required String listId,
    required String actorUid,
  }) async {
    _taskLists.removeWhere((l) => l.id == listId);
    _notify();
  }

  @override
  Future<WorkShiftModel> upsertWorkShift({
    required WorkShiftModel shift,
  }) async {
    final id = shift.id.startsWith('shift_')
        ? shift.id
        : 'shift_${shift.memberUid}_${shift.dateKey}_${_shifts.length}';
    final saved = shift.copyWith(id: id);
    _shifts.removeWhere(
      (s) =>
          s.id == id ||
          (s.memberUid == saved.memberUid && s.dateKey == saved.dateKey),
    );
    _shifts.add(saved);
    _notify();
    return saved;
  }

  @override
  Future<List<WorkShiftModel>> saveConfirmedOcrShifts({
    required List<WorkShiftModel> shifts,
    required String actorUid,
  }) async {
    final List<WorkShiftModel> result = [];
    for (int i = 0; i < shifts.length; i++) {
      final s = shifts[i];
      final id = s.id.startsWith('shift_')
          ? s.id
          : 'shift_ocr_${s.memberUid}_${s.dateKey}_$i';
      final saved = s.copyWith(
        id: id,
        sourceType: 'ocr',
        updatedByUid: actorUid,
      );
      _shifts.removeWhere(
        (existing) =>
            existing.id == id ||
            (existing.memberUid == saved.memberUid &&
                existing.dateKey == saved.dateKey),
      );
      _shifts.add(saved);
      result.add(saved);
    }
    _notify();
    return result;
  }

  @override
  Future<List<WorkShiftModel>> saveDayOffCalendarBatch({
    required String coupleId,
    required String memberUid,
    required String memberName,
    required String actorUid,
    required String actorName,
    required String monthKey,
    required List<WorkShiftModel> shiftsToUpsert,
    required List<String> shiftIdsToDelete,
    required List<String> addedDateKeys,
    required List<String> removedDateKeys,
    required String sourceType,
    required String summary,
    VisibilityScope scope = VisibilityScope.shared,
    bool notifyPartner = true,
  }) async {
    for (final delId in shiftIdsToDelete) {
      _shifts.removeWhere((s) => s.id == delId);
    }
    final List<WorkShiftModel> savedList = [];
    for (final s in shiftsToUpsert) {
      final docId = s.id.startsWith('shift_')
          ? s.id
          : 'shift_${s.memberUid}_${s.dateKey}';
      final saved = s.copyWith(id: docId, updatedByUid: actorUid);
      _shifts.removeWhere(
        (existing) =>
            existing.id == docId ||
            (existing.memberUid == saved.memberUid &&
                existing.dateKey == saved.dateKey),
      );
      _shifts.add(saved);
      savedList.add(saved);
    }
    _dayOffHistory.insert(
      0,
      DayOffChangeHistoryEntry(
        id: 'dofh_${DateTime.now().microsecondsSinceEpoch}_${_dayOffHistory.length}',
        coupleId: coupleId,
        memberUid: memberUid,
        memberName: memberName,
        actorUid: actorUid,
        actorName: actorName,
        monthKey: monthKey,
        addedDateKeys: addedDateKeys,
        removedDateKeys: removedDateKeys,
        sourceType: sourceType,
        summary: summary,
        createdAt: DateTime.now(),
        scope: scope,
      ),
    );
    if (notifyPartner && scope != VisibilityScope.privateScope) {
      dispatchedNotifications.add({
        'kind': 'day_off_updated',
        'title': 'Folgas atualizadas • $memberName',
        'body': summary,
      });
    }
    _notify();
    return savedList;
  }

  @override
  Future<void> deleteWorkShift({
    required String coupleId,
    required String shiftId,
    required String actorUid,
  }) async {
    _shifts.removeWhere((s) => s.id == shiftId);
    _notify();
  }

  bool _isValidEvalUid(String uid) {
    final trimmed = uid.trim();
    return trimmed.isNotEmpty && !trimmed.startsWith('pending_');
  }

  /// Permite que testes automatizados semeem estados legados/corrompidos
  /// para validar o auto-reparo e a preservação de respostas existentes.
  void seedEvaluationStateForTesting({
    EncounterEvaluationRequestModel? request,
    List<EncounterPartnerEvaluationModel> responses = const [],
  }) {
    if (request != null) {
      _evalRequests.removeWhere((r) => r.id == request.id);
      _evalRequests.add(request);
    }
    for (final r in responses) {
      _evalResponses.removeWhere((e) => e.id == r.id);
      _evalResponses.add(r);
    }
    _notify();
  }

  @override
  Future<void> ensureEvaluationRequest({
    required EncounterEvaluationRequestModel request,
    bool dispatchPushRequest = true,
  }) async {
    final exists = _evalRequests.any((r) => r.id == request.id);
    if (exists) return;
    _evalRequests.add(request);
    if (dispatchPushRequest) {
      dispatchedNotifications.add({
        'kind': 'encounter_eval_request',
        'title': 'Como foi nosso encontro?',
        'body': request.eventTitle,
      });
    }
    _notify();
  }

  @override
  Future<void> submitEncounterEvaluation({
    required EncounterEvaluationRequestModel request,
    required EncounterPartnerEvaluationModel response,
    required List<String> partnerUids,
  }) async {
    final existingIdx = _evalResponses.indexWhere(
      (r) =>
          r.id == response.id ||
          (r.encounterKey == response.encounterKey &&
              r.authorUid == response.authorUid),
    );
    if (existingIdx >= 0 &&
        _evalResponses[existingIdx].authorUid != response.authorUid) {
      throw const CoupleSpaceException(
        'Um integrante não pode alterar a avaliação do outro.',
        code: 'permission-denied',
      );
    }

    final reqIdx = _evalRequests.indexWhere((r) => r.id == request.id);
    final baseReq = reqIdx >= 0 ? _evalRequests[reqIdx] : request;
    if (existingIdx >= 0 || baseReq.hasSubmitted(response.authorUid)) {
      throw const CoupleSpaceException(
        'Você já enviou sua avaliação para este encontro.',
        code: 'already-exists',
      );
    }

    final parts = <String>{
      ...baseReq.participantUids,
      ...request.participantUids,
      ...partnerUids,
      response.authorUid,
    }.where(_isValidEvalUid).toList();
    final subs = <String>{
      ...baseReq.normalizedSubmittedUids,
      ...request.normalizedSubmittedUids,
      response.authorUid,
    }.where(_isValidEvalUid).toList();
    final bothSubmitted = subs.length >= 2;

    final updatedReq = baseReq.copyWith(
      participantUids: parts,
      submittedUids: subs,
      updatedAt: DateTime.now(),
      updatedByUid: response.authorUid,
    );
    if (reqIdx >= 0) {
      _evalRequests[reqIdx] = updatedReq;
    } else {
      _evalRequests.add(updatedReq);
    }

    final savedResp = response.copyWith(
      scope: bothSubmitted
          ? VisibilityScope.individualTransparent
          : VisibilityScope.privateScope,
      updatedAt: DateTime.now(),
    );
    _evalResponses.add(savedResp);

    // Quando autoUnlockPartnerResponses está ativo (modo demo ou Cloud Function),
    // destranca automaticamente também a resposta anterior em memória.
    if (bothSubmitted && autoUnlockPartnerResponses) {
      for (int i = 0; i < _evalResponses.length; i++) {
        if (_evalResponses[i].encounterKey == response.encounterKey) {
          _evalResponses[i] = _evalResponses[i].copyWith(
            scope: VisibilityScope.individualTransparent,
          );
        }
      }
    }

    dispatchedNotifications.add({
      'kind': bothSubmitted ? 'encounter_eval_unlocked' : 'partner_submitted_eval',
      'title': bothSubmitted
          ? 'Avaliação do encontro completa!'
          : '${response.authorName} avaliou o encontro!',
      'body': request.eventTitle,
    });
    _notify();
  }

  @override
  Future<void> unlockOwnEvaluation({
    required EncounterPartnerEvaluationModel evaluation,
  }) async {
    final idx = _evalResponses.indexWhere((r) => r.id == evaluation.id);
    if (idx >= 0) {
      if (_evalResponses[idx].scope == VisibilityScope.individualTransparent) {
        return;
      }
      _evalResponses[idx] = _evalResponses[idx].copyWith(
        scope: VisibilityScope.individualTransparent,
        updatedAt: DateTime.now(),
      );
      _notify();
    }
  }

  @override
  Future<void> repairEvaluationRequestState({
    required EncounterEvaluationRequestModel request,
    required List<String> confirmedSubmittedUids,
    required String actorUid,
  }) async {
    final validConfirmed =
        confirmedSubmittedUids.where(_isValidEvalUid).toSet();
    if (validConfirmed.isEmpty) return;

    final reqIdx = _evalRequests.indexWhere((r) => r.id == request.id);
    final baseReq = reqIdx >= 0 ? _evalRequests[reqIdx] : request;
    final existingSubs = baseReq.normalizedSubmittedUids.toSet();
    final existingParts =
        baseReq.participantUids.where(_isValidEvalUid).toSet();
    final desiredParts = <String>{
      ...existingParts,
      ...request.participantUids.where(_isValidEvalUid),
      ...validConfirmed,
    };

    if (reqIdx >= 0 &&
        validConfirmed.difference(existingSubs).isEmpty &&
        desiredParts.difference(existingParts).isEmpty) {
      return;
    }

    final mergedSubs = <String>{...existingSubs, ...validConfirmed}.toList();
    final repaired = baseReq.copyWith(
      participantUids: desiredParts.toList(),
      submittedUids: mergedSubs,
      updatedAt: DateTime.now(),
      updatedByUid: actorUid,
    );
    if (reqIdx >= 0) {
      _evalRequests[reqIdx] = repaired;
    } else {
      _evalRequests.add(repaired);
    }
    if (mergedSubs.length >= 2 && autoUnlockPartnerResponses) {
      for (int i = 0; i < _evalResponses.length; i++) {
        if (_evalResponses[i].encounterKey == repaired.encounterKey) {
          _evalResponses[i] = _evalResponses[i].copyWith(
            scope: VisibilityScope.individualTransparent,
          );
        }
      }
    }
    _notify();
  }

  @override
  Future<void> updateEvaluationReminderPreferences({
    required EncounterEvaluationRequestModel request,
    required String actorUid,
    required bool enabled,
    required int intervalHours,
    String? notifyPartnerMessage,
  }) async {
    final idx = _evalRequests.indexWhere((r) => r.id == request.id);
    final baseReq = idx >= 0 ? _evalRequests[idx] : request;
    final remSet = <String>{...baseReq.reminderEnabledForUids};
    final validParts = <String>{
      ...baseReq.participantUids,
      ...request.participantUids,
    }.where(_isValidEvalUid).toList();
    final subs = baseReq.normalizedSubmittedUids;
    final missingUids = validParts.where((u) => !subs.contains(u)).toList();
    if (enabled && missingUids.isNotEmpty) {
      remSet.addAll(missingUids);
      remSet.add(actorUid);
    } else {
      remSet.remove(actorUid);
    }
    final updated = baseReq.copyWith(
      participantUids: validParts,
      reminderEnabledForUids: remSet.toList(),
      reminderIntervalHours: intervalHours,
      lastReminderSentAt:
          (notifyPartnerMessage != null && missingUids.isNotEmpty)
              ? DateTime.now()
              : baseReq.lastReminderSentAt,
      updatedAt: DateTime.now(),
      updatedByUid: actorUid,
    );
    if (idx >= 0) {
      _evalRequests[idx] = updated;
    } else {
      _evalRequests.add(updated);
    }
    if (notifyPartnerMessage != null && missingUids.isNotEmpty) {
      dispatchedNotifications.add({
        'kind': 'encounter_eval_reminder',
        'title': 'Lembrete: Como foi nosso encontro?',
        'body': notifyPartnerMessage,
      });
    }
    _notify();
  }

  @override
  Future<TripPlanModel> upsertTripPlan({
    required TripPlanModel trip,
  }) async {
    final id = trip.id.startsWith('trip_')
        ? trip.id
        : 'trip_${DateTime.now().microsecondsSinceEpoch}_${_trips.length}';
    final saved = trip.copyWith(id: id);
    _trips.removeWhere((t) => t.id == id);
    _trips.add(saved);
    _notify();
    return saved;
  }

  @override
  Future<void> deleteTripPlan({
    required String coupleId,
    required String tripId,
    required String actorUid,
  }) async {
    _trips.removeWhere((t) => t.id == tripId);
    _notify();
  }
}
