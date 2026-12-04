import 'package:cloud_firestore/cloud_firestore.dart';

import 'special_date_model.dart';

/// Categorias oficiais da Pergunta Diária do Casal (Daily Question).
enum DailyQuestionCategory {
  leve('leve', 'Leves e divertidas'),
  romantica('romantica', 'Românticas'),
  profunda('profunda', 'Profundas e futuro'),
  intima('intima', 'Íntimas');

  const DailyQuestionCategory(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;

  bool get isIntimate => this == DailyQuestionCategory.intima;

  static DailyQuestionCategory fromString(String? raw) {
    return DailyQuestionCategory.values.firstWhere(
      (c) => c.firestoreValue == raw,
      orElse: () => DailyQuestionCategory.leve,
    );
  }
}

/// Pergunta curada do banco local do OUR SPACE (100% compatível com Firebase Spark).
class DailyQuestionPrompt {
  const DailyQuestionPrompt({
    required this.id,
    required this.category,
    required this.questionText,
  });

  final String id;
  final DailyQuestionCategory category;
  final String questionText;
}

/// Banco local curado de perguntas diárias para o casal (zero custo externo).
abstract final class DailyQuestionCatalog {
  static const int maxSkipsPerDay = 2;

  static const List<DailyQuestionPrompt> all = [
    // 1. LEVES E DIVERTIDAS (leve)
    DailyQuestionPrompt(
      id: 'dq_leve_01',
      category: DailyQuestionCategory.leve,
      questionText:
          'Se pudéssemos teletransportar agora para jantar em qualquer lugar do mundo, qual você escolheria?',
    ),
    DailyQuestionPrompt(
      id: 'dq_leve_02',
      category: DailyQuestionCategory.leve,
      questionText:
          'Qual hábito engraçado ou mania minha você acha mais fofo no dia a dia?',
    ),
    DailyQuestionPrompt(
      id: 'dq_leve_03',
      category: DailyQuestionCategory.leve,
      questionText:
          'Se a nossa história virasse um filme ou série, qual seria o gênero e a música tema?',
    ),
    DailyQuestionPrompt(
      id: 'dq_leve_04',
      category: DailyQuestionCategory.leve,
      questionText:
          'Qual seria o nosso programa perfeito para um domingo chuvoso sem nenhum compromisso?',
    ),
    DailyQuestionPrompt(
      id: 'dq_leve_05',
      category: DailyQuestionCategory.leve,
      questionText:
          'Qual comida ou sobremesa sempre melhora o seu humor instantaneamente?',
    ),
    DailyQuestionPrompt(
      id: 'dq_leve_06',
      category: DailyQuestionCategory.leve,
      questionText:
          'Se ganhássemos uma folga surpresa amanhã, o que você gostaria de fazer juntos?',
    ),

    // 2. ROMÂNTICAS (romantica)
    DailyQuestionPrompt(
      id: 'dq_rom_01',
      category: DailyQuestionCategory.romantica,
      questionText:
          'Qual foi o momento exato em que você percebeu que estava apaixonado(a) por mim?',
    ),
    DailyQuestionPrompt(
      id: 'dq_rom_02',
      category: DailyQuestionCategory.romantica,
      questionText:
          'Qual memória nossa faz você sorrir toda vez que lembra?',
    ),
    DailyQuestionPrompt(
      id: 'dq_rom_03',
      category: DailyQuestionCategory.romantica,
      questionText:
          'De qual pequeno gesto de carinho meu você mais gosta na nossa rotina?',
    ),
    DailyQuestionPrompt(
      id: 'dq_rom_04',
      category: DailyQuestionCategory.romantica,
      questionText:
          'O que você mais admira no jeito como cuidamos um do outro?',
    ),
    DailyQuestionPrompt(
      id: 'dq_rom_05',
      category: DailyQuestionCategory.romantica,
      questionText:
          'Se pudesse reviver um encontro nosso do início ao fim, qual escolheria?',
    ),
    DailyQuestionPrompt(
      id: 'dq_rom_06',
      category: DailyQuestionCategory.romantica,
      questionText:
          'Qual elogio meu mais marcou você até hoje?',
    ),

    // 3. PROFUNDAS E FUTURO (profunda)
    DailyQuestionPrompt(
      id: 'dq_prof_01',
      category: DailyQuestionCategory.profunda,
      questionText:
          'Qual sonho ou conquista você mais deseja que realizemos juntos nos próximos dois anos?',
    ),
    DailyQuestionPrompt(
      id: 'dq_prof_02',
      category: DailyQuestionCategory.profunda,
      questionText:
          'Como posso apoiar você melhor quando você estiver tendo uma semana cansativa?',
    ),
    DailyQuestionPrompt(
      id: 'dq_prof_03',
      category: DailyQuestionCategory.profunda,
      questionText:
          'Que tradição nossa você gostaria de criar e manter por muitos anos?',
    ),
    DailyQuestionPrompt(
      id: 'dq_prof_04',
      category: DailyQuestionCategory.profunda,
      questionText:
          'Qual aprendizado nosso como casal deixou nosso relacionamento mais forte?',
    ),
    DailyQuestionPrompt(
      id: 'dq_prof_05',
      category: DailyQuestionCategory.profunda,
      questionText:
          'Como você imagina um dia comum da nossa vida daqui a cinco anos?',
    ),
    DailyQuestionPrompt(
      id: 'dq_prof_06',
      category: DailyQuestionCategory.profunda,
      questionText:
          'O que traz mais sensação de paz e segurança para você dentro do nosso relacionamento?',
    ),

    // 4. ÍNTIMAS (intima — somente elegíveis mediante consentimento mútuo dos dois parceiros)
    DailyQuestionPrompt(
      id: 'dq_int_01',
      category: DailyQuestionCategory.intima,
      questionText:
          'O que mais desperta sua química e conexão física comigo quando estamos a sós?',
    ),
    DailyQuestionPrompt(
      id: 'dq_int_02',
      category: DailyQuestionCategory.intima,
      questionText:
          'Qual clima, música ou preparação deixa uma noite a dois inesquecível para você?',
    ),
    DailyQuestionPrompt(
      id: 'dq_int_03',
      category: DailyQuestionCategory.intima,
      questionText:
          'Existe algo novo que você gostaria de experimentar juntos em um momento íntimo?',
    ),
    DailyQuestionPrompt(
      id: 'dq_int_04',
      category: DailyQuestionCategory.intima,
      questionText:
          'Qual toque ou carinho meu mais faz você perder a noção do tempo?',
    ),
    DailyQuestionPrompt(
      id: 'dq_int_05',
      category: DailyQuestionCategory.intima,
      questionText:
          'Qual foi um momento a sós nosso que ficou marcado na sua memória?',
    ),
    DailyQuestionPrompt(
      id: 'dq_int_06',
      category: DailyQuestionCategory.intima,
      questionText:
          'Como você gosta que eu demonstre desejo e atenção por você após um dia corrido?',
    ),
  ];

  /// Filtra as perguntas elegíveis: a categoria `intima` NUNCA entra se
  /// `allowIntimate == false` (exige consentimento mútuo dos dois integrantes).
  static List<DailyQuestionPrompt> eligiblePrompts({
    required bool allowIntimate,
    Set<String> excludedIds = const <String>{},
  }) {
    final base = all
        .where((q) => allowIntimate || !q.category.isIntimate)
        .toList(growable: false);
    final filtered = base
        .where((q) => !excludedIds.contains(q.id))
        .toList(growable: false);
    return filtered.isNotEmpty ? filtered : base;
  }

  /// Seleciona deterministicamente a pergunta para `(coupleId, dateKey, skipCount)`.
  static DailyQuestionPrompt selectForDay({
    required String coupleId,
    required String dateKey,
    required bool allowIntimate,
    int skipCount = 0,
    Set<String> excludedIds = const <String>{},
    DailyQuestionCategory? preferredCategory,
  }) {
    var pool = eligiblePrompts(
      allowIntimate: allowIntimate,
      excludedIds: excludedIds,
    );
    if (preferredCategory != null &&
        (allowIntimate || !preferredCategory.isIntimate)) {
      final byCat = pool
          .where((q) => q.category == preferredCategory)
          .toList(growable: false);
      if (byCat.isNotEmpty) {
        pool = byCat;
      }
    }

    final seedStr = '$coupleId|$dateKey|$skipCount';
    var hash = 2166136261;
    for (var i = 0; i < seedStr.length; i++) {
      hash ^= seedStr.codeUnitAt(i);
      hash = (hash * 16777619) & 0x7FFFFFFF;
    }
    return pool[hash % pool.length];
  }
}

/// Resposta individual de um integrante à Pergunta Diária.
class DailyQuestionAnswer {
  const DailyQuestionAnswer({
    required this.uid,
    required this.authorName,
    required this.answerText,
    required this.answeredAt,
  });

  final String uid;
  final String authorName;
  final String answerText;
  final DateTime answeredAt;

  Map<String, dynamic> toFirestoreMap() {
    return {
      'uid': uid,
      'authorName': authorName.trim(),
      'answerText': answerText.trim(),
      'answeredAt': Timestamp.fromDate(answeredAt),
    };
  }

  factory DailyQuestionAnswer.fromFirestore(
    String uidKey,
    Map<String, dynamic> map,
  ) {
    final rawTs = map['answeredAt'];
    final answeredAt = rawTs is Timestamp
        ? rawTs.toDate()
        : (rawTs is String ? DateTime.tryParse(rawTs) : null) ?? DateTime.now();
    return DailyQuestionAnswer(
      uid: (map['uid'] as String?) ?? uidKey,
      authorName: (map['authorName'] as String?) ?? 'Integrante',
      answerText: (map['answerText'] as String?) ?? '',
      answeredAt: answeredAt,
    );
  }
}

/// Projeção segura com garantia de sigilo mútuo para a UI e para a OUR AI.
///
/// NUNCA contém o texto da resposta do parceiro (`partnerAnswerText == null`)
/// enquanto `isRevealed == false` (ou seja, antes de ambos responderem).
class DailyQuestionViewSnapshot {
  const DailyQuestionViewSnapshot({
    required this.dateKey,
    required this.questionId,
    required this.category,
    required this.questionText,
    required this.viewerHasAnswered,
    required this.partnerHasAnswered,
    required this.isRevealed,
    required this.viewerAnswerText,
    required this.partnerAnswerText,
    required this.viewerName,
    required this.partnerName,
    required this.skipCount,
    required this.remainingSkips,
    required this.viewerConsentedIntimate,
    required this.partnerConsentedIntimate,
    required this.isIntimateUnlockedForCouple,
  });

  final String dateKey;
  final String questionId;
  final DailyQuestionCategory category;
  final String questionText;
  final bool viewerHasAnswered;
  final bool partnerHasAnswered;
  final bool isRevealed;

  /// Resposta do próprio usuário logado (visível para ele mesmo).
  final String? viewerAnswerText;

  /// Resposta do parceiro: SEMPRE `null` enquanto `isRevealed == false`!
  final String? partnerAnswerText;

  final String viewerName;
  final String partnerName;
  final int skipCount;
  final int remainingSkips;
  final bool viewerConsentedIntimate;
  final bool partnerConsentedIntimate;
  final bool isIntimateUnlockedForCouple;
}

/// Documento de sessão diária da Pergunta do Casal (`/couples/{coupleId}/daily_questions/{dateKey}`).
class DailyQuestionSessionModel {
  const DailyQuestionSessionModel({
    required this.dateKey,
    required this.coupleId,
    required this.questionId,
    required this.category,
    required this.questionText,
    this.skipCount = 0,
    this.skippedQuestionIds = const <String>[],
    this.answers = const <String, DailyQuestionAnswer>{},
    this.intimateConsentByUid = const <String, bool>{},
    this.pointsAwarded = false,
    required this.updatedBy,
    required this.updatedAt,
  });

  final String dateKey; // YYYY-MM-DD (data civil local)
  final String coupleId;
  final String questionId;
  final DailyQuestionCategory category;
  final String questionText;
  final int skipCount;
  final List<String> skippedQuestionIds;
  final Map<String, DailyQuestionAnswer> answers;
  final Map<String, bool> intimateConsentByUid;
  final bool pointsAwarded;
  final String updatedBy;
  final DateTime updatedAt;

  DateTime? get civilDate => CivilDateUtils.parseIso(dateKey);

  int get remainingSkips =>
      (DailyQuestionCatalog.maxSkipsPerDay - skipCount).clamp(
        0,
        DailyQuestionCatalog.maxSkipsPerDay,
      );

  bool get canSkip => remainingSkips > 0 && answers.length < 2;

  bool hasAnswered(String uid) {
    final ans = answers[uid];
    return ans != null && ans.answerText.trim().isNotEmpty;
  }

  static bool isValidPartnerUid(String? candidate, String viewerUid) {
    if (candidate == null) return false;
    final trimmed = candidate.trim();
    if (trimmed.isEmpty || trimmed == viewerUid) return false;
    if (trimmed.startsWith('pending_')) return false;
    return true;
  }

  String _resolveEffectivePartnerUid({
    required String viewerUid,
    String? partnerUid,
    Map<String, bool>? effectiveConsents,
  }) {
    if (isValidPartnerUid(partnerUid, viewerUid)) {
      final candidate = partnerUid!.trim();
      // Se já houver resposta de outro integrante real na sessão e o candidate não tiver respondido,
      // prioriza o UID real presente nas respostas (evita divergência antes do carregamento de membros).
      if (answers.containsKey(candidate)) return candidate;
      final fromAnswers = answers.keys
          .where((k) => isValidPartnerUid(k, viewerUid))
          .firstOrNull;
      if (fromAnswers != null) return fromAnswers;
      return candidate;
    }
    final fromAnswers = answers.keys
        .where((k) => isValidPartnerUid(k, viewerUid))
        .firstOrNull;
    if (fromAnswers != null) return fromAnswers;
    if (effectiveConsents != null) {
      final fromConsents = effectiveConsents.keys
          .where((k) => isValidPartnerUid(k, viewerUid))
          .firstOrNull;
      if (fromConsents != null) return fromConsents;
    }
    return '';
  }

  /// Verifica se ambos os parceiros já responderam, liberando a revelação simultânea.
  bool isRevealedForCouple({
    required String viewerUid,
    String? partnerUid,
  }) {
    if (!hasAnswered(viewerUid)) return false;
    final resolvedPartnerUid = _resolveEffectivePartnerUid(
      viewerUid: viewerUid,
      partnerUid: partnerUid,
    );
    if (resolvedPartnerUid.isNotEmpty) {
      return hasAnswered(resolvedPartnerUid);
    }
    return answers.keys
        .where((k) => isValidPartnerUid(k, viewerUid) && hasAnswered(k))
        .isNotEmpty;
  }

  /// Constrói a projeção segura respeitando rigorosamente o sigilo antes da revelação.
  DailyQuestionViewSnapshot buildSafeViewFor({
    required String viewerUid,
    String? partnerUid,
    String viewerName = 'Você',
    String partnerName = 'Seu par',
    Map<String, bool>? globalConsentOverride,
  }) {
    final effectiveConsents = globalConsentOverride ?? intimateConsentByUid;
    final resolvedPartnerUid = _resolveEffectivePartnerUid(
      viewerUid: viewerUid,
      partnerUid: partnerUid,
      effectiveConsents: effectiveConsents,
    );

    final viewerAns = answers[viewerUid];
    final partnerAns =
        resolvedPartnerUid.isNotEmpty ? answers[resolvedPartnerUid] : null;

    final viewerAnswered =
        viewerAns != null && viewerAns.answerText.trim().isNotEmpty;
    final partnerAnswered =
        partnerAns != null && partnerAns.answerText.trim().isNotEmpty;
    final revealed = viewerAnswered && partnerAnswered;

    final viewerConsent = effectiveConsents[viewerUid] == true;
    final partnerConsent = resolvedPartnerUid.isNotEmpty
        ? (effectiveConsents[resolvedPartnerUid] == true)
        : (effectiveConsents.entries
                .where(
                  (e) =>
                      isValidPartnerUid(e.key, viewerUid) && e.value == true,
                )
                .isNotEmpty);

    return DailyQuestionViewSnapshot(
      dateKey: dateKey,
      questionId: questionId,
      category: category,
      questionText: questionText,
      viewerHasAnswered: viewerAnswered,
      partnerHasAnswered: partnerAnswered,
      isRevealed: revealed,
      viewerAnswerText: viewerAnswered ? viewerAns.answerText : null,
      // SIGILO ABSOLUTO: resposta do parceiro é estritamente nula até ambos responderem!
      partnerAnswerText: revealed ? partnerAns.answerText : null,
      viewerName: viewerAns?.authorName ?? viewerName,
      partnerName: partnerAns?.authorName ?? partnerName,
      skipCount: skipCount,
      remainingSkips: remainingSkips,
      viewerConsentedIntimate: viewerConsent,
      partnerConsentedIntimate: partnerConsent,
      isIntimateUnlockedForCouple: viewerConsent && partnerConsent,
    );
  }

  DailyQuestionSessionModel copyWith({
    String? questionId,
    DailyQuestionCategory? category,
    String? questionText,
    int? skipCount,
    List<String>? skippedQuestionIds,
    Map<String, DailyQuestionAnswer>? answers,
    Map<String, bool>? intimateConsentByUid,
    bool? pointsAwarded,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return DailyQuestionSessionModel(
      dateKey: dateKey,
      coupleId: coupleId,
      questionId: questionId ?? this.questionId,
      category: category ?? this.category,
      questionText: questionText ?? this.questionText,
      skipCount: skipCount ?? this.skipCount,
      skippedQuestionIds: skippedQuestionIds ?? this.skippedQuestionIds,
      answers: answers ?? this.answers,
      intimateConsentByUid: intimateConsentByUid ?? this.intimateConsentByUid,
      pointsAwarded: pointsAwarded ?? this.pointsAwarded,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'dateKey': dateKey,
      'coupleId': coupleId,
      'questionId': questionId,
      'category': category.firestoreValue,
      'questionText': questionText.trim(),
      'skipCount': skipCount,
      'skippedQuestionIds': skippedQuestionIds,
      'answers': {
        for (final entry in answers.entries)
          entry.key: entry.value.toFirestoreMap(),
      },
      'intimateConsentByUid': {
        for (final entry in intimateConsentByUid.entries)
          entry.key: entry.value,
      },
      'pointsAwarded': pointsAwarded,
      'updatedBy': updatedBy,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory DailyQuestionSessionModel.fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    final rawAnswers = data['answers'];
    final parsedAnswers = <String, DailyQuestionAnswer>{};
    if (rawAnswers is Map) {
      rawAnswers.forEach((k, v) {
        if (k is String && v is Map) {
          parsedAnswers[k] = DailyQuestionAnswer.fromFirestore(
            k,
            Map<String, dynamic>.from(v),
          );
        }
      });
    }

    final rawConsents = data['intimateConsentByUid'];
    final parsedConsents = <String, bool>{};
    if (rawConsents is Map) {
      rawConsents.forEach((k, v) {
        if (k is String && v is bool) {
          parsedConsents[k] = v;
        }
      });
    }

    final rawUpdated = data['updatedAt'];
    final updatedAt = rawUpdated is Timestamp
        ? rawUpdated.toDate()
        : (rawUpdated is String ? DateTime.tryParse(rawUpdated) : null) ??
            DateTime.now();

    return DailyQuestionSessionModel(
      dateKey: (data['dateKey'] as String?) ?? docId,
      coupleId: (data['coupleId'] as String?) ?? '',
      questionId: (data['questionId'] as String?) ?? 'dq_leve_01',
      category: DailyQuestionCategory.fromString(data['category'] as String?),
      questionText: (data['questionText'] as String?) ?? '',
      skipCount: (data['skipCount'] as num?)?.toInt() ?? 0,
      skippedQuestionIds: List<String>.from(
        data['skippedQuestionIds'] as List? ?? const <String>[],
      ),
      answers: parsedAnswers,
      intimateConsentByUid: parsedConsents,
      pointsAwarded: data['pointsAwarded'] as bool? ?? false,
      updatedBy: (data['updatedBy'] as String?) ?? '',
      updatedAt: updatedAt,
    );
  }
}
