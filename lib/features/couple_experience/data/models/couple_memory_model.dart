import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';
import 'special_date_model.dart';

/// Categorias oficiais de Memórias do Casal (Etapa 4).
enum CoupleMemoryCategory {
  firstDate('primeiro_encontro', 'Primeiro encontro'),
  trips('viagens', 'Viagens'),
  outings('passeios', 'Passeios'),
  achievements('conquistas', 'Conquistas'),
  specialDates('datas_especiais', 'Datas especiais'),
  gifts('presentes', 'Presentes'),
  funnyMoments('momentos_engracados', 'Momentos engraçados'),
  dailyLife('dia_a_dia', 'Dia a dia'),
  others('outros', 'Outros');

  const CoupleMemoryCategory(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;

  static CoupleMemoryCategory fromString(String? raw) {
    return CoupleMemoryCategory.values.firstWhere(
      (c) => c.firestoreValue == raw,
      orElse: () => CoupleMemoryCategory.others,
    );
  }
}

/// Metadados de fotografia armazenada LOCALMENTE no dispositivo de quem adicionou.
///
/// IMPORTANTE (Compatibilidade Firebase Spark — sem Firebase Storage):
/// - O arquivo original permanece exclusivamente no dispositivo local de [ownerUid].
/// - Nenhuma imagem grande ou blob binário é gravado no Firestore.
/// - No Firestore gravam-se apenas metadados leves (`hasLocalPhoto`, `localPhotoFileName`,
///   `localPhotoOwnerUid`, `localPhotoSha256`) para honestidade visual no outro dispositivo.
class MemoryLocalPhotoInfo {
  const MemoryLocalPhotoInfo({
    required this.fileName,
    required this.ownerUid,
    this.sha256 = '',
    this.localFilePath,
    this.photoBase64,
  });

  final String fileName;
  final String ownerUid;
  final String sha256;

  /// Foto comprimida (JPEG/PNG <= 220 KB) em Base64, sincronizada via Firestore.
  final String? photoBase64;

  /// Caminho local mantido apenas na memória/dispositivo de origem (nunca sincronizado na nuvem).
  final String? localFilePath;
}

/// Modelo de Memória do Casal (`/couples/{coupleId}/couple_memories/{id}`).
class CoupleMemoryModel {
  const CoupleMemoryModel({
    required this.id,
    required this.title,
    this.description = '',
    required this.eventDateIso,
    this.category = CoupleMemoryCategory.others,
    this.location = '',
    this.reactions = const <String, String>{},
    this.isFavorite = false,
    this.linkedSpecialDateId,
    this.hasLocalPhoto = false,
    this.localPhotoFileName = '',
    this.localPhotoOwnerUid = '',
    this.localPhotoSha256 = '',
    this.photoBase64,
    this.stampId,
    required this.createdByName,
    required this.audit,
  });

  final String id;
  final String title;
  final String description;
  final String eventDateIso; // YYYY-MM-DD (data civil)
  final CoupleMemoryCategory category;
  final String location;
  final Map<String, String> reactions; // uid -> emoji
  final bool isFavorite;
  final String? linkedSpecialDateId;

  // Metadados leves de foto local (nunca bytes de imagem)
  final bool hasLocalPhoto;
  final String localPhotoFileName;
  final String localPhotoOwnerUid;
  final String localPhotoSha256;

  /// Foto comprimida (<= 220 KB, maior lado <= 900px) codificada em Base64.
  /// Sincronizada entre os dois aparelhos pelo próprio Firestore (plano Spark),
  /// sem Firebase Storage. Nulo em memórias antigas ou sem foto.
  final String? photoBase64;
  final String? stampId;

  bool get hasSyncedPhoto => photoBase64 != null && photoBase64!.isNotEmpty;

  final String createdByName;
  final AuditMetadata audit;

  DateTime? get eventCivilDate => CivilDateUtils.parseIso(eventDateIso);

  String get yearMonthKey =>
      eventDateIso.length >= 7 ? eventDateIso.substring(0, 7) : '';

  CoupleMemoryModel copyWith({
    String? title,
    String? description,
    String? eventDateIso,
    CoupleMemoryCategory? category,
    String? location,
    Map<String, String>? reactions,
    bool? isFavorite,
    String? linkedSpecialDateId,
    bool clearLinkedSpecialDate = false,
    bool? hasLocalPhoto,
    String? localPhotoFileName,
    String? localPhotoOwnerUid,
    String? localPhotoSha256,
    String? photoBase64,
    bool clearPhotoBase64 = false,
    String? stampId,
    bool clearStamp = false,
    AuditMetadata? audit,
  }) {
    return CoupleMemoryModel(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      eventDateIso: eventDateIso ?? this.eventDateIso,
      category: category ?? this.category,
      location: location ?? this.location,
      reactions: reactions ?? this.reactions,
      isFavorite: isFavorite ?? this.isFavorite,
      linkedSpecialDateId: clearLinkedSpecialDate
          ? null
          : (linkedSpecialDateId ?? this.linkedSpecialDateId),
      hasLocalPhoto: hasLocalPhoto ?? this.hasLocalPhoto,
      localPhotoFileName: localPhotoFileName ?? this.localPhotoFileName,
      localPhotoOwnerUid: localPhotoOwnerUid ?? this.localPhotoOwnerUid,
      localPhotoSha256: localPhotoSha256 ?? this.localPhotoSha256,
      photoBase64:
          clearPhotoBase64 ? null : (photoBase64 ?? this.photoBase64),
      stampId: clearStamp ? null : (stampId ?? this.stampId),
      createdByName: createdByName,
      audit: audit ?? this.audit,
    );
  }

  static String? _parsePhotoBase64(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String _clampLen(String value, int maxLen) {
    final trimmed = value.trim();
    if (trimmed.length <= maxLen) return trimmed;
    return trimmed.substring(0, maxLen);
  }

  Map<String, dynamic> toFirestoreMap({String? coupleId}) {
    // Metadados leves + foto comprimida opcional (<= 220 KB em Base64).
    // NUNCA grava caminhos locais do SO.
    final safeAuthor = _clampLen(createdByName, 80);
    return {
      'id': id,
      if (coupleId != null && coupleId.trim().isNotEmpty)
        'coupleId': coupleId.trim(),
      'title': _clampLen(title, 120),
      'description': _clampLen(description, 1500),
      'eventDateIso': eventDateIso,
      'category': category.firestoreValue,
      'location': _clampLen(location, 120),
      'reactions': reactions,
      'isFavorite': isFavorite,
      'linkedSpecialDateId': linkedSpecialDateId,
      'hasLocalPhoto': hasLocalPhoto,
      'localPhotoFileName': _clampLen(localPhotoFileName, 160),
      'localPhotoOwnerUid': _clampLen(localPhotoOwnerUid, 128),
      'localPhotoSha256': _clampLen(localPhotoSha256, 64),
      'photoBase64': hasSyncedPhoto ? photoBase64 : null,
      if (stampId != null && stampId!.trim().isNotEmpty)
        'stampId': _clampLen(stampId!, 40),
      'createdByName': safeAuthor.isEmpty ? 'Integrante' : safeAuthor,
      'visibility': audit.visibility.firestoreValue,
      'ownerUid': audit.ownerUid,
      'createdBy': audit.createdBy,
      'updatedBy': audit.updatedBy,
      'createdAt': Timestamp.fromDate(audit.createdAt),
      'updatedAt': Timestamp.fromDate(audit.updatedAt),
    };
  }

  factory CoupleMemoryModel.fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    final createdAt = _parseTs(data['createdAt']);
    final updatedAt = _parseTs(data['updatedAt']);
    final ownerUid = data['ownerUid'] as String? ?? '';
    final createdBy = data['createdBy'] as String? ?? ownerUid;
    final updatedBy = data['updatedBy'] as String? ?? createdBy;
    final rawReactions = data['reactions'];
    final parsedReactions = <String, String>{};
    if (rawReactions is Map) {
      rawReactions.forEach((k, v) {
        if (k is String && v is String && v.trim().isNotEmpty) {
          parsedReactions[k] = v.trim();
        }
      });
    }

    return CoupleMemoryModel(
      id: data['id'] as String? ?? docId,
      title: data['title'] as String? ?? 'Memória',
      description: data['description'] as String? ?? '',
      eventDateIso:
          data['eventDateIso'] as String? ?? CivilDateUtils.formatIso(createdAt),
      category: CoupleMemoryCategory.fromString(data['category'] as String?),
      location: data['location'] as String? ?? '',
      reactions: parsedReactions,
      isFavorite: data['isFavorite'] as bool? ?? false,
      linkedSpecialDateId: data['linkedSpecialDateId'] as String?,
      hasLocalPhoto: data['hasLocalPhoto'] as bool? ?? false,
      localPhotoFileName: data['localPhotoFileName'] as String? ?? '',
      localPhotoOwnerUid: data['localPhotoOwnerUid'] as String? ?? '',
      localPhotoSha256: data['localPhotoSha256'] as String? ?? '',
      photoBase64: _parsePhotoBase64(data['photoBase64']),
      stampId: _parsePhotoBase64(data['stampId']),
      createdByName: data['createdByName'] as String? ?? 'Integrante',
      audit: AuditMetadata(
        ownerUid: ownerUid,
        createdBy: createdBy,
        updatedBy: updatedBy,
        createdAt: createdAt,
        updatedAt: updatedAt,
        visibility: VisibilityScope.fromFirestoreValue(
          data['visibility'] as String?,
        ),
      ),
    );
  }

  static DateTime _parseTs(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }
}

/// Tipos visuais de acontecimentos na Linha do Tempo do Relacionamento.
enum TimelineEntryKind {
  relationshipStart('Início do relacionamento'),
  specialDatePast('Data especial realizada'),
  specialDateUpcoming('Data especial futura'),
  achievement('Conquista do casal'),
  memory('Memória do casal');

  const TimelineEntryKind(this.label);

  final String label;
}

/// Item unificado da Linha do Tempo (sem duplicar dados da Etapa 2).
class RelationshipTimelineEntry {
  const RelationshipTimelineEntry({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.dateIso,
    required this.isFuture,
    this.memory,
    this.specialDate,
    this.linkedMemoriesCount = 0,
  });

  final String id;
  final TimelineEntryKind kind;
  final String title;
  final String subtitle;
  final String dateIso; // YYYY-MM-DD
  final bool isFuture;
  final CoupleMemoryModel? memory;
  final SpecialDateModel? specialDate;
  final int linkedMemoriesCount;

  DateTime get sortDate =>
      CivilDateUtils.parseIso(dateIso) ?? DateTime(1970, 1, 1);

  String get yearMonthKey =>
      dateIso.length >= 7 ? dateIso.substring(0, 7) : '0000-00';

  String get monthGroupLabel {
    final dt = CivilDateUtils.parseIso(dateIso);
    if (dt == null) return dateIso;
    const months = [
      'Janeiro',
      'Fevereiro',
      'Março',
      'Abril',
      'Maio',
      'Junho',
      'Julho',
      'Agosto',
      'Setembro',
      'Outubro',
      'Novembro',
      'Dezembro',
    ];
    return '${months[(dt.month - 1).clamp(0, 11)]} de ${dt.year}';
  }
}

/// Construtor da Linha do Tempo unificada (Etapa 2 + Etapa 4, sem duplicações).
abstract final class RelationshipTimelineBuilder {
  static List<RelationshipTimelineEntry> build({
    required String? relationshipStartDateIso,
    required List<SpecialDateModel> specialDates,
    required List<CoupleMemoryModel> memories,
    bool newestFirst = true,
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final todayCivil = DateTime(today.year, today.month, today.day);
    final entries = <RelationshipTimelineEntry>[];

    // Conta memórias vinculadas a cada data especial
    final linkedCountByDateId = <String, int>{};
    for (final m in memories) {
      final linkedId = m.linkedSpecialDateId;
      if (linkedId != null && linkedId.isNotEmpty) {
        linkedCountByDateId[linkedId] =
            (linkedCountByDateId[linkedId] ?? 0) + 1;
      }
    }

    // 1. Início do relacionamento (Etapa 2)
    final startDate = CivilDateUtils.parseIso(relationshipStartDateIso);
    if (startDate != null && relationshipStartDateIso != null) {
      final elapsed = CivilDateUtils.daysBetween(startDate, todayCivil);
      entries.add(
        RelationshipTimelineEntry(
          id: 'tl_start_$relationshipStartDateIso',
          kind: TimelineEntryKind.relationshipStart,
          title: 'Início do nosso relacionamento',
          subtitle: elapsed >= 0
              ? 'Há $elapsed ${elapsed == 1 ? 'dia' : 'dias'} • ${CivilDateUtils.formatBr(startDate)}'
              : CivilDateUtils.formatBr(startDate),
          dateIso: relationshipStartDateIso,
          isFuture: elapsed < 0,
        ),
      );
    }

    // 2. Datas especiais da Etapa 2 (sem duplicar início se tiver mesma data + categoria)
    for (final sd in specialDates) {
      final sdDate = sd.civilDate;
      if (sdDate == null) continue;
      if (sd.category == SpecialDateCategory.relationshipStart &&
          sd.dateIso == relationshipStartDateIso) {
        continue;
      }
      final diffFromOriginal = CivilDateUtils.daysBetween(todayCivil, sdDate);
      final isOriginalFuture = diffFromOriginal > 0;
      entries.add(
        RelationshipTimelineEntry(
          id: 'tl_sd_${sd.id}',
          kind: isOriginalFuture
              ? TimelineEntryKind.specialDateUpcoming
              : TimelineEntryKind.specialDatePast,
          title: sd.title,
          subtitle: sd.description.isNotEmpty
              ? sd.description
              : '${sd.category.label} • ${sd.countdownLabel(now: today)}',
          dateIso: sd.dateIso,
          isFuture: isOriginalFuture,
          specialDate: sd,
          linkedMemoriesCount: linkedCountByDateId[sd.id] ?? 0,
        ),
      );
    }

    // 3. Memórias e Conquistas da Etapa 4
    for (final mem in memories) {
      final memDate = mem.eventCivilDate;
      final isFuture = memDate != null &&
          CivilDateUtils.daysBetween(todayCivil, memDate) > 0;
      final kind = mem.category == CoupleMemoryCategory.achievements
          ? TimelineEntryKind.achievement
          : TimelineEntryKind.memory;
      entries.add(
        RelationshipTimelineEntry(
          id: 'tl_mem_${mem.id}',
          kind: kind,
          title: mem.title,
          subtitle: mem.description.isNotEmpty
              ? mem.description
              : (mem.location.isNotEmpty
                  ? '${mem.category.label} • ${mem.location}'
                  : mem.category.label),
          dateIso: mem.eventDateIso,
          isFuture: isFuture,
          memory: mem,
        ),
      );
    }

    entries.sort((a, b) {
      final cmp = a.sortDate.compareTo(b.sortDate);
      return newestFirst ? -cmp : cmp;
    });

    return List.unmodifiable(entries);
  }
}
