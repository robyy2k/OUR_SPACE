import 'package:cloud_firestore/cloud_firestore.dart';

/// Opções oficiais de Humor / "Vibe" do Dia do parceiro.
enum DailyMoodOption {
  excited('animado', '🤩', 'Animado'),
  tiredFromWork('cansado_trabalho', '😮‍💨', 'Cansado do trabalho'),
  missingPartner('com_saudade', '🥹', 'Com saudade'),
  needingAffection('precisando_carinho', '🫂', 'Precisando de carinho'),
  stressed('estressado', '🤯', 'Estressado'),
  calm('tranquilo', '😌', 'Tranquilo');

  const DailyMoodOption(this.moodKey, this.emoji, this.label);

  final String moodKey;
  final String emoji;
  final String label;

  bool get isHeavyMood =>
      this == DailyMoodOption.tiredFromWork ||
      this == DailyMoodOption.stressed;

  static DailyMoodOption fromKey(String? rawKey) {
    return DailyMoodOption.values.firstWhere(
      (m) => m.moodKey == rawKey,
      orElse: () => DailyMoodOption.calm,
    );
  }
}

/// Modelo do Humor / "Vibe" do Dia de um integrante (`/couples/{coupleId}/daily_vibes/{uid}`).
///
/// SEGURANÇA E MENOR PRIVILÉGIO:
/// - Cada integrante grava exclusivamente no próprio documento `daily_vibes/{request.auth.uid}`.
/// - Ambos os membros do casal podem ler em tempo real (`isCoupleMember(coupleId)`).
class DailyVibeModel {
  const DailyVibeModel({
    required this.memberUid,
    required this.moodKey,
    required this.emoji,
    required this.label,
    this.note = '',
    required this.updatedAt,
  });

  final String memberUid;
  final String moodKey;
  final String emoji;
  final String label;
  final String note; // frase curta opcional (<= 80 chars)
  final DateTime updatedAt;

  DailyMoodOption get moodOption => DailyMoodOption.fromKey(moodKey);

  static String clampNote(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length <= 80) return trimmed;
    return trimmed.substring(0, 80);
  }

  DailyVibeModel copyWith({
    String? moodKey,
    String? emoji,
    String? label,
    String? note,
    DateTime? updatedAt,
  }) {
    return DailyVibeModel(
      memberUid: memberUid,
      moodKey: moodKey ?? this.moodKey,
      emoji: emoji ?? this.emoji,
      label: label ?? this.label,
      note: note != null ? clampNote(note) : this.note,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'moodKey': moodKey.trim(),
      'emoji': emoji.trim(),
      'label': label.trim(),
      'note': clampNote(note),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory DailyVibeModel.fromFirestore(
    String docId,
    Map<String, dynamic> data,
  ) {
    final opt = DailyMoodOption.fromKey(data['moodKey'] as String?);
    final rawEmoji = (data['emoji'] as String?)?.trim();
    final rawLabel = (data['label'] as String?)?.trim();
    final rawNote = (data['note'] as String?) ?? '';

    return DailyVibeModel(
      memberUid: docId,
      moodKey: opt.moodKey,
      emoji: (rawEmoji != null && rawEmoji.isNotEmpty) ? rawEmoji : opt.emoji,
      label: (rawLabel != null && rawLabel.isNotEmpty) ? rawLabel : opt.label,
      note: clampNote(rawNote),
      updatedAt: _parseTs(data['updatedAt']),
    );
  }

  static DateTime _parseTs(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }
}
