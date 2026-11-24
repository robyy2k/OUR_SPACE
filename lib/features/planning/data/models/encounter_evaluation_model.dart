import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/visibility_scope.dart';

/// Solicitação de avaliação pós-encontro ("Como foi nosso encontro?").
/// Armazena apenas metadados compartilhados e UIDs que já responderam —
/// NUNCA armazena as notas ou respostas individuais privadas antes de ambos responderem.
class EncounterEvaluationRequestModel {
  const EncounterEvaluationRequestModel({
    required this.id,
    required this.coupleId,
    required this.eventId,
    required this.occurrenceDateKey,
    required this.eventTitle,
    this.eventLocation = '',
    required this.eventStartAt,
    required this.eventEndAt,
    required this.participantUids,
    this.submittedUids = const [],
    this.reminderEnabledForUids = const [],
    this.reminderIntervalHours = 6,
    this.lastReminderSentAt,
    this.notificationSentAt,
    required this.ownerUid,
    required this.createdAt,
    required this.updatedAt,
    required this.updatedByUid,
  });

  final String id;
  final String coupleId;
  final String eventId;
  final String occurrenceDateKey;
  final String eventTitle;
  final String eventLocation;
  final DateTime eventStartAt;
  final DateTime eventEndAt;
  final List<String> participantUids;
  final List<String> submittedUids;
  final List<String> reminderEnabledForUids;
  final int reminderIntervalHours;
  final DateTime? lastReminderSentAt;
  final DateTime? notificationSentAt;
  final String ownerUid;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String updatedByUid;

  static const String metaMarker = '||OSEQ5:';

  String get encounterKey => '${eventId}_$occurrenceDateKey';

  List<String> get normalizedSubmittedUids => submittedUids
      .where((u) => u.trim().isNotEmpty && !u.startsWith('pending_'))
      .toSet()
      .toList();

  bool hasSubmitted(String uid) =>
      uid.trim().isNotEmpty &&
      !uid.startsWith('pending_') &&
      submittedUids.contains(uid);

  bool get isCompletedByBoth => normalizedSubmittedUids.length >= 2;
  bool isReminderEnabledFor(String uid) => reminderEnabledForUids.contains(uid);

  EncounterEvaluationRequestModel copyWith({
    String? id,
    String? coupleId,
    String? eventId,
    String? occurrenceDateKey,
    String? eventTitle,
    String? eventLocation,
    DateTime? eventStartAt,
    DateTime? eventEndAt,
    List<String>? participantUids,
    List<String>? submittedUids,
    List<String>? reminderEnabledForUids,
    int? reminderIntervalHours,
    DateTime? lastReminderSentAt,
    DateTime? notificationSentAt,
    String? ownerUid,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? updatedByUid,
  }) {
    return EncounterEvaluationRequestModel(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      eventId: eventId ?? this.eventId,
      occurrenceDateKey: occurrenceDateKey ?? this.occurrenceDateKey,
      eventTitle: eventTitle ?? this.eventTitle,
      eventLocation: eventLocation ?? this.eventLocation,
      eventStartAt: eventStartAt ?? this.eventStartAt,
      eventEndAt: eventEndAt ?? this.eventEndAt,
      participantUids: participantUids ?? this.participantUids,
      submittedUids: submittedUids ?? this.submittedUids,
      reminderEnabledForUids:
          reminderEnabledForUids ?? this.reminderEnabledForUids,
      reminderIntervalHours:
          reminderIntervalHours ?? this.reminderIntervalHours,
      lastReminderSentAt: lastReminderSentAt ?? this.lastReminderSentAt,
      notificationSentAt: notificationSentAt ?? this.notificationSentAt,
      ownerUid: ownerUid ?? this.ownerUid,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedByUid: updatedByUid ?? this.updatedByUid,
    );
  }

  static bool isEvalRequestDoc(String docId, Map<String, dynamic> map) {
    final notes = (map['notes'] as String?) ?? '';
    return docId.startsWith('evalreq_') || notes.contains(metaMarker);
  }

  String _encodeNotes() {
    final payload = jsonEncode({
      'eventId': eventId,
      'occKey': occurrenceDateKey,
      'title': eventTitle,
      'loc': eventLocation,
      'startIso': eventStartAt.toIso8601String(),
      'endIso': eventEndAt.toIso8601String(),
      'parts': participantUids,
      'subs': submittedUids,
      'remUids': reminderEnabledForUids,
      'remHours': reminderIntervalHours,
      'lastRemIso': lastReminderSentAt?.toIso8601String(),
      'notifIso': notificationSentAt?.toIso8601String(),
    });
    return '$eventTitle\n$metaMarker$payload';
  }

  Map<String, dynamic> toFirestoreCreateMap() {
    final rawTitle = 'Avaliar: $eventTitle'.trim();
    final safeTitle =
        rawTitle.length > 118 ? rawTitle.substring(0, 118) : rawTitle;
    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': ownerUid,
      'title': safeTitle,
      'notes': _encodeNotes(),
      'eventType': 'encounter_eval_req',
      'eventDate': Timestamp.fromDate(eventEndAt),
      'visibility': VisibilityScope.shared.firestoreValue,
      'createdBy': ownerUid,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedBy': updatedByUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toFirestoreUpdateMap() {
    final rawTitle = 'Avaliar: $eventTitle'.trim();
    final safeTitle =
        rawTitle.length > 118 ? rawTitle.substring(0, 118) : rawTitle;
    return {
      'title': safeTitle,
      'notes': _encodeNotes(),
      'eventType': 'encounter_eval_req',
      'eventDate': Timestamp.fromDate(eventEndAt),
      'visibility': VisibilityScope.shared.firestoreValue,
      'updatedBy': updatedByUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory EncounterEvaluationRequestModel.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    final rawNotes = (map['notes'] as String?) ?? '';
    Map<String, dynamic> meta = {};
    if (rawNotes.contains(metaMarker)) {
      final idx = rawNotes.indexOf(metaMarker);
      final rawJson = rawNotes.substring(idx + metaMarker.length).trim();
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map<String, dynamic>) meta = decoded;
      } catch (_) {}
    }

    DateTime parseTs(dynamic raw, DateTime fallback) {
      if (raw is Timestamp) return raw.toDate();
      if (raw is DateTime) return raw;
      if (raw is String) return DateTime.tryParse(raw) ?? fallback;
      return fallback;
    }

    List<String> parseList(dynamic raw) {
      if (raw is List) return raw.map((e) => e.toString()).toList();
      return const [];
    }

    final now = DateTime.now();
    return EncounterEvaluationRequestModel(
      id: documentId ?? (map['id'] as String?) ?? '',
      coupleId: (map['coupleId'] as String?) ?? '',
      eventId: (meta['eventId'] as String?) ?? '',
      occurrenceDateKey: (meta['occKey'] as String?) ?? '',
      eventTitle: (meta['title'] as String?) ??
          (map['title'] as String?) ??
          'Encontro',
      eventLocation: (meta['loc'] as String?) ?? '',
      eventStartAt: parseTs(meta['startIso'], now),
      eventEndAt: parseTs(meta['endIso'] ?? map['eventDate'], now),
      participantUids: parseList(meta['parts']),
      submittedUids: parseList(meta['subs']),
      reminderEnabledForUids: parseList(meta['remUids']),
      reminderIntervalHours: (meta['remHours'] as num?)?.toInt() ?? 6,
      lastReminderSentAt: meta['lastRemIso'] != null
          ? DateTime.tryParse(meta['lastRemIso'] as String)
          : null,
      notificationSentAt: meta['notifIso'] != null
          ? DateTime.tryParse(meta['notifIso'] as String)
          : null,
      ownerUid: (map['ownerUid'] as String?) ?? '',
      createdAt: parseTs(map['createdAt'], now),
      updatedAt: parseTs(map['updatedAt'], now),
      updatedByUid: (map['updatedBy'] as String?) ?? '',
    );
  }
}

/// Resposta individual de um integrante na avaliação pós-encontro (Seção 5).
/// Permanece com `visibility: private` enquanto apenas um integrante respondeu,
/// sendo desbloqueada para `individual_transparent` somente quando ambos responderem.
/// Apenas o próprio `authorUid` (`ownerUid`) pode criar ou editar sua avaliação.
class EncounterPartnerEvaluationModel {
  const EncounterPartnerEvaluationModel({
    required this.id,
    required this.coupleId,
    required this.encounterKey,
    required this.eventId,
    required this.occurrenceDateKey,
    required this.eventTitle,
    required this.authorUid,
    required this.authorName,
    required this.rating,
    required this.whatLikedMost,
    this.likedTags = const [],
    required this.howFelt,
    this.feelingTags = const [],
    required this.whatCouldBeBetter,
    this.improvementTags = const [],
    this.messageToPartner = '',
    required this.submittedAt,
    required this.updatedAt,
    this.scope = VisibilityScope.privateScope,
  });

  final String id;
  final String coupleId;
  final String encounterKey;
  final String eventId;
  final String occurrenceDateKey;
  final String eventTitle;
  final String authorUid;
  final String authorName;
  final int rating; // 1..5
  final String whatLikedMost;
  final List<String> likedTags;
  final String howFelt;
  final List<String> feelingTags;
  final String whatCouldBeBetter;
  final List<String> improvementTags;
  final String messageToPartner;
  final DateTime submittedAt;
  final DateTime updatedAt;
  final VisibilityScope scope;

  static const String metaMarker = '||OSER5:';

  static const List<String> defaultLikedTags = [
    'Conversa leve',
    'Comida / Lugar',
    'Clima romântico',
    'Muitas risadas',
    'Passeio juntos',
    'Atenção e carinho',
    'Surpresa especial',
  ];

  static const List<String> defaultFeelingTags = [
    'Apaixonado(a)',
    'Acolhido(a)',
    'Feliz e leve',
    'Conectado(a)',
    'Grato(a)',
    'Relaxado(a)',
    'Cansado(a), mas feliz',
  ];

  static const List<String> defaultImprovementTags = [
    'Tudo ótimo!',
    'Mais tempo juntos',
    'Menos celular',
    'Local mais calmo',
    'Horário melhor',
    'Planejar antes',
  ];

  static bool isEvalResponseDoc(String docId, Map<String, dynamic> map) {
    final notes = (map['notes'] as String?) ?? '';
    return docId.startsWith('evalresp_') || notes.contains(metaMarker);
  }

  EncounterPartnerEvaluationModel copyWith({
    String? id,
    String? coupleId,
    String? encounterKey,
    String? eventId,
    String? occurrenceDateKey,
    String? eventTitle,
    String? authorUid,
    String? authorName,
    int? rating,
    String? whatLikedMost,
    List<String>? likedTags,
    String? howFelt,
    List<String>? feelingTags,
    String? whatCouldBeBetter,
    List<String>? improvementTags,
    String? messageToPartner,
    DateTime? submittedAt,
    DateTime? updatedAt,
    VisibilityScope? scope,
  }) {
    return EncounterPartnerEvaluationModel(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      encounterKey: encounterKey ?? this.encounterKey,
      eventId: eventId ?? this.eventId,
      occurrenceDateKey: occurrenceDateKey ?? this.occurrenceDateKey,
      eventTitle: eventTitle ?? this.eventTitle,
      authorUid: authorUid ?? this.authorUid,
      authorName: authorName ?? this.authorName,
      rating: rating ?? this.rating,
      whatLikedMost: whatLikedMost ?? this.whatLikedMost,
      likedTags: likedTags ?? this.likedTags,
      howFelt: howFelt ?? this.howFelt,
      feelingTags: feelingTags ?? this.feelingTags,
      whatCouldBeBetter: whatCouldBeBetter ?? this.whatCouldBeBetter,
      improvementTags: improvementTags ?? this.improvementTags,
      messageToPartner: messageToPartner ?? this.messageToPartner,
      submittedAt: submittedAt ?? this.submittedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      scope: scope ?? this.scope,
    );
  }

  String _encodeNotes() {
    final payload = jsonEncode({
      'encounterKey': encounterKey,
      'eventId': eventId,
      'occKey': occurrenceDateKey,
      'eventTitle': eventTitle,
      'authorUid': authorUid,
      'authorName': authorName,
      'rating': rating,
      'liked': whatLikedMost,
      'likedTags': likedTags,
      'felt': howFelt,
      'feelingTags': feelingTags,
      'better': whatCouldBeBetter,
      'improvementTags': improvementTags,
      'msg': messageToPartner,
      'subIso': submittedAt.toIso8601String(),
    });
    return 'Nota $rating/5\n$metaMarker$payload';
  }

  Map<String, dynamic> toFirestoreCreateMap() {
    final rawTitle = 'Avaliação ($rating★) • $authorName'.trim();
    final safeTitle =
        rawTitle.length > 118 ? rawTitle.substring(0, 118) : rawTitle;
    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': authorUid,
      'title': safeTitle,
      'notes': _encodeNotes(),
      'eventType': 'encounter_eval_resp',
      'eventDate': Timestamp.fromDate(submittedAt),
      'visibility': scope.firestoreValue,
      'createdBy': authorUid,
      'createdAt': Timestamp.fromDate(submittedAt),
      'updatedBy': authorUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toFirestoreUpdateMap() {
    final rawTitle = 'Avaliação ($rating★) • $authorName'.trim();
    final safeTitle =
        rawTitle.length > 118 ? rawTitle.substring(0, 118) : rawTitle;
    return {
      'title': safeTitle,
      'notes': _encodeNotes(),
      'eventType': 'encounter_eval_resp',
      'eventDate': Timestamp.fromDate(submittedAt),
      'visibility': scope.firestoreValue,
      'updatedBy': authorUid,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory EncounterPartnerEvaluationModel.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    final rawNotes = (map['notes'] as String?) ?? '';
    Map<String, dynamic> meta = {};
    if (rawNotes.contains(metaMarker)) {
      final idx = rawNotes.indexOf(metaMarker);
      final rawJson = rawNotes.substring(idx + metaMarker.length).trim();
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map<String, dynamic>) meta = decoded;
      } catch (_) {}
    }

    DateTime parseTs(dynamic raw, DateTime fallback) {
      if (raw is Timestamp) return raw.toDate();
      if (raw is DateTime) return raw;
      if (raw is String) return DateTime.tryParse(raw) ?? fallback;
      return fallback;
    }

    List<String> parseList(dynamic raw) {
      if (raw is List) return raw.map((e) => e.toString()).toList();
      return const [];
    }

    final now = DateTime.now();
    final authorUid =
        (meta['authorUid'] as String?) ?? (map['ownerUid'] as String?) ?? '';
    return EncounterPartnerEvaluationModel(
      id: documentId ?? (map['id'] as String?) ?? '',
      coupleId: (map['coupleId'] as String?) ?? '',
      encounterKey: (meta['encounterKey'] as String?) ?? '',
      eventId: (meta['eventId'] as String?) ?? '',
      occurrenceDateKey: (meta['occKey'] as String?) ?? '',
      eventTitle: (meta['eventTitle'] as String?) ?? 'Encontro',
      authorUid: authorUid,
      authorName: (meta['authorName'] as String?) ?? 'Integrante',
      rating: ((meta['rating'] as num?)?.toInt() ?? 5).clamp(1, 5),
      whatLikedMost: (meta['liked'] as String?) ?? '',
      likedTags: parseList(meta['likedTags']),
      howFelt: (meta['felt'] as String?) ?? '',
      feelingTags: parseList(meta['feelingTags']),
      whatCouldBeBetter: (meta['better'] as String?) ?? '',
      improvementTags: parseList(meta['improvementTags']),
      messageToPartner: (meta['msg'] as String?) ?? '',
      submittedAt: parseTs(meta['subIso'] ?? map['createdAt'], now),
      updatedAt: parseTs(map['updatedAt'], now),
      scope: VisibilityScope.fromFirestore(map['visibility'] as String?),
    );
  }
}

/// Consolidação segura da avaliação de um encontro para a UI.
/// Garante que [partnerEvaluation] permaneça estritamente nulo enquanto ambos
/// os integrantes não tiverem enviado suas respectivas avaliações.
class EncounterEvaluationSummary {
  const EncounterEvaluationSummary({
    required this.request,
    required this.myEvaluation,
    required this.partnerEvaluation,
  });

  final EncounterEvaluationRequestModel request;
  final EncounterPartnerEvaluationModel? myEvaluation;
  final EncounterPartnerEvaluationModel? partnerEvaluation;

  bool get isWaitingMyResponse => myEvaluation == null;

  bool get isWaitingPartner =>
      myEvaluation != null && !request.isCompletedByBoth;

  /// Verdadeiro assim que ambos os integrantes enviaram suas avaliações
  /// (mesmo enquanto os detalhes do parceiro aguardam sincronização/desbloqueio).
  bool get isCompletedByBoth =>
      request.isCompletedByBoth && myEvaluation != null;

  /// Verdadeiro quando ambos enviaram E as duas respostas já estão visíveis.
  bool get hasUnlockedPartnerDetails =>
      isCompletedByBoth && partnerEvaluation != null;

  /// Verdadeiro quando ambos já responderam, mas a resposta selada do parceiro
  /// ainda aguarda o aparelho dele abrir para trocar a visibilidade.
  bool get isAwaitingPartnerUnlock =>
      isCompletedByBoth && partnerEvaluation == null;

  double? get averageRating {
    if (!hasUnlockedPartnerDetails) return null;
    return (myEvaluation!.rating + partnerEvaluation!.rating) / 2.0;
  }

  /// Destaques que AMBOS os integrantes escolheram ou mencionaram positivamente.
  List<String> get sharedHighlights {
    if (!hasUnlockedPartnerDetails) return const [];
    final myTags = myEvaluation!.likedTags.toSet();
    final partnerTags = partnerEvaluation!.likedTags.toSet();
    final commonTags = myTags.intersection(partnerTags).toList();

    if (commonTags.isNotEmpty) return commonTags;

    // Fallback: compara sentimentos positivos idênticos se não houver tag em comum
    final commonFeelings = myEvaluation!.feelingTags
        .toSet()
        .intersection(partnerEvaluation!.feelingTags.toSet())
        .toList();
    return commonFeelings;
  }
}
