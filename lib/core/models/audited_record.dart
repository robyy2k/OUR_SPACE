import 'visibility_scope.dart';

/// Metadados obrigatórios de auditoria e privacidade para todas as movimentações
/// do OUR SPACE (Finanças, Metas, Calendário, Tarefas, Viagens e Projetos).
class AuditMetadata {
  const AuditMetadata({
    required this.ownerUid,
    required this.createdBy,
    required this.updatedBy,
    required this.createdAt,
    required this.updatedAt,
    required this.visibility,
  });

  /// UID do proprietário do registro.
  final String ownerUid;

  /// UID de quem criou o registro originalmente (imutável).
  final String createdBy;

  /// UID da última pessoa que realizou alterações no registro.
  final String updatedBy;

  /// Data/hora de criação.
  final DateTime createdAt;

  /// Data/hora da última alteração.
  final DateTime updatedAt;

  /// Escopo de visibilidade ('shared', 'individual_transparent' ou 'private').
  final VisibilityScope visibility;

  /// Cria uma nova instância atualizando o autor e o horário da última modificação.
  AuditMetadata copyWithModification({
    required String modifiedByUid,
    DateTime? modifiedAt,
    VisibilityScope? newVisibility,
  }) {
    return AuditMetadata(
      ownerUid: ownerUid,
      createdBy: createdBy,
      updatedBy: modifiedByUid,
      createdAt: createdAt,
      updatedAt: modifiedAt ?? DateTime.now(),
      visibility: newVisibility ?? visibility,
    );
  }

  /// Alias conveniente para atualização de auditoria.
  AuditMetadata copyWithUpdate({
    required String updatedBy,
    DateTime? updatedAt,
    VisibilityScope? newVisibility,
  }) {
    return copyWithModification(
      modifiedByUid: updatedBy,
      modifiedAt: updatedAt,
      newVisibility: newVisibility,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'ownerUid': ownerUid,
      'createdBy': createdBy,
      'updatedBy': updatedBy,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'visibility': visibility.firestoreValue,
    };
  }
}
