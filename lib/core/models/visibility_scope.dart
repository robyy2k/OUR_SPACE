/// Níveis oficiais de visibilidade aprovados para o OUR SPACE.
///
/// Aplicados tanto na interface quanto nas Security Rules do Cloud Firestore.
enum VisibilityScope {
  /// Informações compartilhadas e editáveis pelos dois membros do casal.
  shared(
    firestoreValue: 'shared',
    label: 'Compartilhado',
    description: 'Visível e gerenciado pelos dois',
  ),

  /// Informações individuais, porém visíveis com transparência para o parceiro.
  individualTransparent(
    firestoreValue: 'individual_transparent',
    label: 'Individual Transparente',
    description: 'Individual, mas visível aos dois',
  ),

  /// Informações estritamente privadas, acessíveis exclusivamente ao proprietário.
  privateScope(
    firestoreValue: 'private',
    label: 'Privado',
    description: 'Acessível exclusivamente ao proprietário',
  );

  const VisibilityScope({
    required this.firestoreValue,
    required this.label,
    required this.description,
  });

  final String firestoreValue;
  final String label;
  final String description;

  String get shortLabel => label;

  static VisibilityScope fromFirestore(String? value) {
    for (final scope in VisibilityScope.values) {
      if (scope.firestoreValue == value) {
        return scope;
      }
    }
    return VisibilityScope.shared;
  }

  static VisibilityScope fromFirestoreValue(String? value) =>
      fromFirestore(value);

  bool canPartnerRead({required bool isAuthor}) {
    if (this == VisibilityScope.shared ||
        this == VisibilityScope.individualTransparent) {
      return true;
    }
    return isAuthor;
  }
}
