import 'package:flutter/material.dart';

/// Selos/adesivos exclusivos liberados no Nível 3 (100+ pts de sintonia).
class CoupleStampOption {
  const CoupleStampOption({
    required this.id,
    required this.emoji,
    required this.label,
  });

  final String id;
  final String emoji;
  final String label;
}

const List<CoupleStampOption> kCoupleStamps = [
  CoupleStampOption(id: 'nosso_momento', emoji: '✨', label: 'Nosso Momento'),
  CoupleStampOption(id: '100_sintonia', emoji: '💫', label: '100% Sintonia'),
  CoupleStampOption(id: 'inseparaveis', emoji: '🫶', label: 'Inseparáveis'),
  CoupleStampOption(id: 'amor_em_alta', emoji: '💖', label: 'Amor em Alta'),
  CoupleStampOption(id: 'memoria_de_ouro', emoji: '🏅', label: 'Memória de Ouro'),
];

CoupleStampOption? findCoupleStampById(String? id) {
  if (id == null || id.trim().isEmpty) return null;
  for (final s in kCoupleStamps) {
    if (s.id == id.trim()) return s;
  }
  return null;
}

/// Molduras luminosas de avatar liberadas no Nível 2 (50+ pts de sintonia).
class AvatarFrameOption {
  const AvatarFrameOption({
    required this.id,
    required this.label,
    required this.glowColor,
  });

  final String id;
  final String label;
  final Color glowColor;
}

const List<AvatarFrameOption> kAvatarFrameOptions = [
  AvatarFrameOption(
    id: 'none',
    label: 'Simples',
    glowColor: Colors.transparent,
  ),
  AvatarFrameOption(
    id: 'gold',
    label: 'Ouro Estelar',
    glowColor: Color(0xFFF59E0B),
  ),
  AvatarFrameOption(
    id: 'neon_pink',
    label: 'Brilho Rosa',
    glowColor: Color(0xFFF078B5),
  ),
  AvatarFrameOption(
    id: 'neon_blue',
    label: 'Brilho Azul',
    glowColor: Color(0xFF397BFA),
  ),
  AvatarFrameOption(
    id: 'aurora',
    label: 'Aurora Verde',
    glowColor: Color(0xFF2DD4BF),
  ),
];

AvatarFrameOption? findAvatarFrameById(String? id) {
  if (id == null || id.trim().isEmpty) return null;
  for (final f in kAvatarFrameOptions) {
    if (f.id == id.trim()) return f;
  }
  return null;
}

/// Estado calculado do Nível de Sintonia do casal a partir de `syncPoints`.
class SyncLevelInfo {
  const SyncLevelInfo({
    required this.level,
    required this.title,
    required this.emoji,
    required this.description,
    required this.syncPoints,
    required this.minPoints,
    required this.nextLevelPoints,
  });

  final int level;
  final String title;
  final String emoji;
  final String description;
  final int syncPoints;
  final int minPoints;
  final int? nextLevelPoints;

  bool get hasAvatarFrames => syncPoints >= 50;
  bool get hasAdvancedPulseTouches => syncPoints >= 50;
  bool get hasStamps => syncPoints >= 100;
  bool get hasAuroraTheme => syncPoints >= 200;

  int get pointsToNextLevel =>
      nextLevelPoints == null ? 0 : (nextLevelPoints! - syncPoints).clamp(0, 999);

  int get pointsNeededForAurora => (200 - syncPoints).clamp(0, 200);

  double get progressToNextLevel {
    if (nextLevelPoints == null) return 1.0;
    final span = nextLevelPoints! - minPoints;
    if (span <= 0) return 1.0;
    return ((syncPoints - minPoints) / span).clamp(0.0, 1.0);
  }

  static SyncLevelInfo fromPoints(int rawPoints) {
    final pts = rawPoints < 0 ? 0 : rawPoints;
    if (pts >= 200) {
      return SyncLevelInfo(
        level: 4,
        title: 'Sintonia Máxima',
        emoji: '🌌',
        description:
            'Desbloqueia o Tema Visual Secreto Aurora Boreal (#050B14 + Verde Aurora & Violeta Cósmico).',
        syncPoints: pts,
        minPoints: 200,
        nextLevelPoints: null,
      );
    }
    if (pts >= 100) {
      return SyncLevelInfo(
        level: 3,
        title: 'Cumplicidade',
        emoji: '🏅',
        description:
            'Libera selos e adesivos exclusivos para aplicar nas Memórias e Cartinhas.',
        syncPoints: pts,
        minPoints: 100,
        nextLevelPoints: 200,
      );
    }
    if (pts >= 50) {
      return SyncLevelInfo(
        level: 2,
        title: 'Conexão',
        emoji: '✨',
        description:
            'Libera molduras luminosas no avatar e os Toques Fantasma SOS Saudade e Beijo Triplo.',
        syncPoints: pts,
        minPoints: 50,
        nextLevelPoints: 100,
      );
    }
    return SyncLevelInfo(
      level: 1,
      title: 'Faísca',
      emoji: '🌱',
      description:
          'Visual base, moldura simples e Toque Fantasma padrão (Batida de Coração).',
      syncPoints: pts,
      minPoints: 0,
      nextLevelPoints: 50,
    );
  }
}
