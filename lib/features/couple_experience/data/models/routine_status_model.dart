/// Estados rápidos de Rotina / Turno & Disponibilidade do parceiro.
enum PartnerRoutineStatus {
  freeNow('free', '🟢', 'Livre agora'),
  atWork('work', '💼', 'No trabalho'),
  commuting('commuting', '🚌', 'Em deslocamento'),
  resting('resting', '😴', 'Modo descanso');

  const PartnerRoutineStatus(this.code, this.emoji, this.label);

  final String code;
  final String emoji;
  final String label;

  static PartnerRoutineStatus? fromCode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    for (final v in PartnerRoutineStatus.values) {
      if (v.code == raw.trim()) return v;
    }
    return null;
  }
}
