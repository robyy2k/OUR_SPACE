import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';

/// Categorias oficiais de Marcos e Datas Especiais do casal.
enum SpecialDateCategory {
  relationshipStart('relationship_start', 'Início do namoro'),
  birthday('birthday', 'Aniversário'),
  anniversary('anniversary', 'Data comemorativa'),
  firstDate('first_date', 'Primeiro encontro'),
  custom('custom', 'Personalizada');

  const SpecialDateCategory(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;

  static SpecialDateCategory fromString(String? raw) {
    return SpecialDateCategory.values.firstWhere(
      (c) => c.firestoreValue == raw,
      orElse: () => SpecialDateCategory.custom,
    );
  }
}

/// Utilitários de data civil (YYYY-MM-DD) imunes a diferenças de fuso horário e horário de verão.
abstract final class CivilDateUtils {
  static final RegExp _isoPattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// Formata uma data local como `YYYY-MM-DD`.
  static String formatIso(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Faz parse seguro de `YYYY-MM-DD` em data civil local (meia-noite local).
  static DateTime? parseIso(String? iso) {
    if (iso == null) return null;
    final match = _isoPattern.firstMatch(iso.trim());
    if (match == null) return null;
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final candidate = DateTime(year, month, day);
    if (candidate.year != year ||
        candidate.month != month ||
        candidate.day != day) {
      return null;
    }
    return candidate;
  }

  /// Formata em padrão brasileiro `dd/MM/yyyy`.
  static String formatBr(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final y = date.year.toString().padLeft(4, '0');
    return '$d/$m/$y';
  }

  /// Diferença exata em dias civis entre [from] e [to] usando UTC-midday-free
  /// (ignora horas e mudanças de horário de verão).
  static int daysBetween(DateTime from, DateTime to) {
    final utcFrom = DateTime.utc(from.year, from.month, from.day);
    final utcTo = DateTime.utc(to.year, to.month, to.day);
    return utcTo.difference(utcFrom).inDays;
  }

  /// Constrói a data civil para um ano alvo ajustando 29/02 em anos não bissextos para 28/02.
  static DateTime safeDateForYear(int year, int month, int day) {
    final maxDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > maxDay ? maxDay : day);
  }
}

/// Resumo calculado de tempo juntos e próximo marco automático.
class RelationshipMilestoneSummary {
  const RelationshipMilestoneSummary({
    required this.startDate,
    required this.daysTogether,
    required this.nextMilestoneLabel,
    required this.daysUntilNextMilestone,
    required this.nextMilestoneDate,
  });

  final DateTime startDate;
  final int daysTogether;
  final String nextMilestoneLabel;
  final int daysUntilNextMilestone;
  final DateTime nextMilestoneDate;

  static RelationshipMilestoneSummary? compute(
    String? startDateIso, {
    DateTime? now,
  }) {
    final start = CivilDateUtils.parseIso(startDateIso);
    if (start == null) return null;
    final today = now ?? DateTime.now();
    final todayCivil = DateTime(today.year, today.month, today.day);
    final elapsed = CivilDateUtils.daysBetween(start, todayCivil);
    final daysTogether = elapsed < 0 ? 0 : elapsed;

      // Próximo marco redondo em dias: todo múltiplo de 100 dias (100, 200, 300, 400, 500, 600...)
      // além dos marcos iniciais de 30 e 50 dias.
      int nextRoundDays;
      if (daysTogether < 30) {
        nextRoundDays = 30;
      } else if (daysTogether < 50) {
        nextRoundDays = 50;
      } else {
        nextRoundDays = ((daysTogether ~/ 100) + 1) * 100;
      }
    final roundDate = DateTime.utc(start.year, start.month, start.day)
        .add(Duration(days: nextRoundDays));
    final roundCivil = DateTime(roundDate.year, roundDate.month, roundDate.day);
    final daysToRound = CivilDateUtils.daysBetween(todayCivil, roundCivil);

    // Próximo aniversário anual do início do relacionamento
    var nextAnnivYear = todayCivil.year;
    var nextAnniv =
        CivilDateUtils.safeDateForYear(nextAnnivYear, start.month, start.day);
    if (CivilDateUtils.daysBetween(todayCivil, nextAnniv) < 0) {
      nextAnnivYear += 1;
      nextAnniv =
          CivilDateUtils.safeDateForYear(nextAnnivYear, start.month, start.day);
    }
    final annivYears = nextAnnivYear - start.year;
    final daysToAnniv = CivilDateUtils.daysBetween(todayCivil, nextAnniv);

    if (annivYears > 0 && daysToAnniv <= daysToRound) {
      final label = annivYears == 1
          ? '1 ano juntos'
          : '$annivYears anos juntos';
      return RelationshipMilestoneSummary(
        startDate: start,
        daysTogether: daysTogether,
        nextMilestoneLabel: label,
        daysUntilNextMilestone: daysToAnniv,
        nextMilestoneDate: nextAnniv,
      );
    }

    return RelationshipMilestoneSummary(
      startDate: start,
      daysTogether: daysTogether,
      nextMilestoneLabel: '$nextRoundDays dias juntos',
      daysUntilNextMilestone: daysToRound,
      nextMilestoneDate: roundCivil,
    );
  }
}

/// Tipo de marco automático futuro do casal (múltiplo de 100 dias, aniversário anual ou aniversário individual).
enum UpcomingCoupleMilestoneKind {
  roundDays('Marco de dias juntos'),
  relationshipAnniversary('Aniversário de namoro'),
  partnerBirthday('Aniversário'),
  specialDate('Data comemorativa');

  const UpcomingCoupleMilestoneKind(this.defaultCategoryLabel);

  final String defaultCategoryLabel;
}

/// Item de contagem regressiva automática para marcos do casal e aniversários.
class UpcomingCoupleMilestone {
  const UpcomingCoupleMilestone({
    required this.kind,
    required this.title,
    required this.targetDate,
    required this.daysUntil,
  });

  final UpcomingCoupleMilestoneKind kind;
  final String title;
  final DateTime targetDate;
  final int daysUntil;

  String get countdownLabel {
    if (daysUntil <= 0) return 'Hoje: $title!';
    if (daysUntil == 1) return 'Amanhã: $title';
    return 'Em $daysUntil dias: $title';
  }
}

/// Modelo de Marco / Data Especial do casal (`/couples/{coupleId}/special_dates/{id}`).
class SpecialDateModel {
  const SpecialDateModel({
    required this.id,
    required this.title,
    required this.dateIso,
    required this.category,
    this.description = '',
    this.isRecurringYearly = true,
    required this.audit,
  });

  final String id;
  final String title;
  final String dateIso; // YYYY-MM-DD
  final SpecialDateCategory category;
  final String description;
  final bool isRecurringYearly;
  final AuditMetadata audit;

  DateTime? get civilDate => CivilDateUtils.parseIso(dateIso);

  /// Retorna a próxima data civil de ocorrência (ou a própria data se não for recorrente).
  DateTime? nextOccurrence({DateTime? now}) {
    final base = civilDate;
    if (base == null) return null;
    if (!isRecurringYearly) return base;
    final today = now ?? DateTime.now();
    final todayCivil = DateTime(today.year, today.month, today.day);
    var candidate =
        CivilDateUtils.safeDateForYear(todayCivil.year, base.month, base.day);
    if (CivilDateUtils.daysBetween(todayCivil, candidate) < 0) {
      candidate = CivilDateUtils.safeDateForYear(
          todayCivil.year + 1, base.month, base.day);
    }
    return candidate;
  }

  /// Dias restantes até a próxima ocorrência (negativo se não-recorrente e já passou).
  int daysUntilNext({DateTime? now}) {
    final target = nextOccurrence(now: now);
    if (target == null) return 99999;
    final today = now ?? DateTime.now();
    final todayCivil = DateTime(today.year, today.month, today.day);
    return CivilDateUtils.daysBetween(todayCivil, target);
  }

  String countdownLabel({DateTime? now}) {
    final days = daysUntilNext(now: now);
    if (days == 0) return 'É hoje!';
    if (days == 1) return 'Amanhã';
    if (days > 1) return 'Em $days dias';
    final past = days.abs();
    return past == 1 ? 'Há 1 dia' : 'Há $past dias';
  }

  SpecialDateModel copyWith({
    String? id,
    String? title,
    String? dateIso,
    SpecialDateCategory? category,
    String? description,
    bool? isRecurringYearly,
    AuditMetadata? audit,
  }) {
    return SpecialDateModel(
      id: id ?? this.id,
      title: title ?? this.title,
      dateIso: dateIso ?? this.dateIso,
      category: category ?? this.category,
      description: description ?? this.description,
      isRecurringYearly: isRecurringYearly ?? this.isRecurringYearly,
      audit: audit ?? this.audit,
    );
  }

  Map<String, dynamic> toFirestoreMap({String? coupleId}) {
    return {
      'id': id,
      if (coupleId != null && coupleId.trim().isNotEmpty)
        'coupleId': coupleId.trim(),
      'title': title,
      'dateIso': dateIso,
      'category': category.firestoreValue,
      'description': description,
      'isRecurringYearly': isRecurringYearly,
      'visibility': audit.visibility.firestoreValue,
      'ownerUid': audit.ownerUid,
      'createdBy': audit.createdBy,
      'createdAt': Timestamp.fromDate(audit.createdAt),
      'updatedBy': audit.updatedBy,
      'updatedAt': Timestamp.fromDate(audit.updatedAt),
    };
  }

  factory SpecialDateModel.fromFirestore(
      String docId, Map<String, dynamic> data) {
    final createdAt = _parseTimestamp(data['createdAt']);
    final updatedAt = _parseTimestamp(data['updatedAt']);
    final ownerUid = data['ownerUid'] as String? ??
        data['createdBy'] as String? ??
        '';
    final createdBy = data['createdBy'] as String? ?? ownerUid;
    final updatedBy = data['updatedBy'] as String? ?? createdBy;

    return SpecialDateModel(
      id: data['id'] as String? ?? docId,
      title: data['title'] as String? ?? 'Data especial',
      dateIso: data['dateIso'] as String? ?? CivilDateUtils.formatIso(createdAt),
      category: SpecialDateCategory.fromString(data['category'] as String?),
      description: data['description'] as String? ?? '',
      isRecurringYearly: data['isRecurringYearly'] as bool? ?? true,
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

  static DateTime _parseTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }
}
