import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';

/// Três modalidades de divisão de despesas do casal.
enum ExpenseSplitMode {
  equal5050(
    firestoreValue: 'equal_50_50',
    label: '50/50 (Igualitária)',
    shortLabel: '50/50',
  ),
  custom(
    firestoreValue: 'custom',
    label: 'Personalizada',
    shortLabel: 'Personalizada',
  ),
  singleResponsible(
    firestoreValue: 'single_responsible',
    label: 'Responsável Único',
    shortLabel: 'Resp. Único',
  );

  const ExpenseSplitMode({
    required this.firestoreValue,
    required this.label,
    required this.shortLabel,
  });

  final String firestoreValue;
  final String label;
  final String shortLabel;

  static ExpenseSplitMode fromFirestore(String? value) {
    for (final mode in ExpenseSplitMode.values) {
      if (mode.firestoreValue == value) return mode;
    }
    return ExpenseSplitMode.singleResponsible;
  }
}

/// Detalhamento de quanto cada integrante deve pagar e quanto já foi pago.
class ExpenseSplitBreakdown {
  const ExpenseSplitBreakdown({
    required this.mode,
    required this.partnerAUid,
    required this.partnerBUid,
    required this.partnerAShareAmount,
    required this.partnerBShareAmount,
    required this.partnerAPaidAmount,
    required this.partnerBPaidAmount,
  });

  final ExpenseSplitMode mode;
  final String partnerAUid;
  final String partnerBUid;
  final double partnerAShareAmount;
  final double partnerBShareAmount;
  final double partnerAPaidAmount;
  final double partnerBPaidAmount;

  double get partnerARemainingToPay =>
      (partnerAShareAmount - partnerAPaidAmount).clamp(0.0, double.infinity);

  double get partnerBRemainingToPay =>
      (partnerBShareAmount - partnerBPaidAmount).clamp(0.0, double.infinity);

  double get totalAssigned => partnerAShareAmount + partnerBShareAmount;
  double get totalPaid => partnerAPaidAmount + partnerBPaidAmount;
  double get totalRemaining => partnerARemainingToPay + partnerBRemainingToPay;

  bool get isFullyPaid => totalRemaining < 0.01;

  double shareForUid(String uid) {
    if (uid == partnerAUid) return partnerAShareAmount;
    if (uid == partnerBUid) return partnerBShareAmount;
    return 0.0;
  }

  double paidByUid(String uid) {
    if (uid == partnerAUid) return partnerAPaidAmount;
    if (uid == partnerBUid) return partnerBPaidAmount;
    return 0.0;
  }

  double remainingForUid(String uid) {
    if (uid == partnerAUid) return partnerARemainingToPay;
    if (uid == partnerBUid) return partnerBRemainingToPay;
    return 0.0;
  }

  factory ExpenseSplitBreakdown.equal5050({
    required double totalAmount,
    required String partnerAUid,
    required String partnerBUid,
    double? partnerAPaidAmount,
    double? partnerBPaidAmount,
  }) {
    final half = double.parse((totalAmount / 2.0).toStringAsFixed(2));
    final otherHalf =
        double.parse((totalAmount - half).toStringAsFixed(2));
    return ExpenseSplitBreakdown(
      mode: ExpenseSplitMode.equal5050,
      partnerAUid: partnerAUid,
      partnerBUid: partnerBUid,
      partnerAShareAmount: half,
      partnerBShareAmount: otherHalf,
      partnerAPaidAmount: partnerAPaidAmount ?? half,
      partnerBPaidAmount: partnerBPaidAmount ?? otherHalf,
    );
  }

  factory ExpenseSplitBreakdown.customByPercentage({
    required double totalAmount,
    required String partnerAUid,
    required String partnerBUid,
    required double partnerAPercent,
    double? partnerAPaidAmount,
    double? partnerBPaidAmount,
  }) {
    final clampedPct = partnerAPercent.clamp(0.0, 100.0);
    final shareA =
        double.parse((totalAmount * (clampedPct / 100.0)).toStringAsFixed(2));
    final shareB = double.parse((totalAmount - shareA).toStringAsFixed(2));
    return ExpenseSplitBreakdown(
      mode: ExpenseSplitMode.custom,
      partnerAUid: partnerAUid,
      partnerBUid: partnerBUid,
      partnerAShareAmount: shareA,
      partnerBShareAmount: shareB,
      partnerAPaidAmount: partnerAPaidAmount ?? shareA,
      partnerBPaidAmount: partnerBPaidAmount ?? shareB,
    );
  }

  factory ExpenseSplitBreakdown.customByAmounts({
    required String partnerAUid,
    required String partnerBUid,
    required double partnerAShareAmount,
    required double partnerBShareAmount,
    double? partnerAPaidAmount,
    double? partnerBPaidAmount,
  }) {
    return ExpenseSplitBreakdown(
      mode: ExpenseSplitMode.custom,
      partnerAUid: partnerAUid,
      partnerBUid: partnerBUid,
      partnerAShareAmount:
          double.parse(partnerAShareAmount.toStringAsFixed(2)),
      partnerBShareAmount:
          double.parse(partnerBShareAmount.toStringAsFixed(2)),
      partnerAPaidAmount:
          partnerAPaidAmount ?? double.parse(partnerAShareAmount.toStringAsFixed(2)),
      partnerBPaidAmount:
          partnerBPaidAmount ?? double.parse(partnerBShareAmount.toStringAsFixed(2)),
    );
  }

  factory ExpenseSplitBreakdown.singleResponsible({
    required double totalAmount,
    required String responsibleUid,
    required String partnerAUid,
    required String partnerBUid,
    bool isAlreadyPaid = true,
  }) {
    final isA = responsibleUid == partnerAUid;
    final shareA = isA ? totalAmount : 0.0;
    final shareB = isA ? 0.0 : totalAmount;
    return ExpenseSplitBreakdown(
      mode: ExpenseSplitMode.singleResponsible,
      partnerAUid: partnerAUid,
      partnerBUid: partnerBUid,
      partnerAShareAmount: shareA,
      partnerBShareAmount: shareB,
      partnerAPaidAmount: isAlreadyPaid ? shareA : 0.0,
      partnerBPaidAmount: isAlreadyPaid ? shareB : 0.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'mode': mode.firestoreValue,
      'partnerAUid': partnerAUid,
      'partnerBUid': partnerBUid,
      'partnerAShareAmount': partnerAShareAmount,
      'partnerBShareAmount': partnerBShareAmount,
      'partnerAPaidAmount': partnerAPaidAmount,
      'partnerBPaidAmount': partnerBPaidAmount,
    };
  }

  factory ExpenseSplitBreakdown.fromMap(
    Map<String, dynamic> map, {
    required double fallbackAmount,
    required String fallbackOwnerUid,
  }) {
    final mode = ExpenseSplitMode.fromFirestore(map['mode'] as String?);
    final pAUid = map['partnerAUid'] as String? ?? fallbackOwnerUid;
    final pBUid = map['partnerBUid'] as String? ?? 'partner_b';
    final sA = (map['partnerAShareAmount'] as num?)?.toDouble() ?? fallbackAmount;
    final sB = (map['partnerBShareAmount'] as num?)?.toDouble() ?? 0.0;
    final paidA = (map['partnerAPaidAmount'] as num?)?.toDouble() ?? sA;
    final paidB = (map['partnerBPaidAmount'] as num?)?.toDouble() ?? sB;

    return ExpenseSplitBreakdown(
      mode: mode,
      partnerAUid: pAUid,
      partnerBUid: pBUid,
      partnerAShareAmount: sA,
      partnerBShareAmount: sB,
      partnerAPaidAmount: paidA,
      partnerBPaidAmount: paidB,
    );
  }
}

/// Modelo completo de Movimentação Financeira (Receita ou Despesa) do OUR SPACE.
class FinanceTransactionModel {
  const FinanceTransactionModel({
    required this.id,
    required this.coupleId,
    required this.title,
    required this.amount,
    required this.isIncome,
    required this.categoryName,
    required this.transactionDate,
    required this.responsibleUid,
    required this.notes,
    required this.audit,
    this.incomeSource = 'Salário / Renda',
    this.paymentMethod = 'PIX',
    this.dueDate,
    this.split,
  });

  final String id;
  final String coupleId;
  final String title;
  final double amount;
  final bool isIncome;
  final String categoryName;
  final DateTime transactionDate;
  final String responsibleUid;
  final String notes;
  final AuditMetadata audit;

  /// Específico de Receitas: origem da receita (ex.: Salário, Freelance, Investimento).
  final String incomeSource;

  /// Específico de Despesas: forma de pagamento (ex.: PIX, Cartão de Crédito, Débito).
  final String paymentMethod;

  /// Específico de Despesas: data de vencimento opcional.
  final DateTime? dueDate;

  /// Específico de Despesas: modalidade de divisão e valores devidos/pagos.
  final ExpenseSplitBreakdown? split;

  String get monthKey =>
      '${transactionDate.year}-${transactionDate.month.toString().padLeft(2, '0')}';

  String get formattedDate {
    final d = transactionDate.day.toString().padLeft(2, '0');
    final m = transactionDate.month.toString().padLeft(2, '0');
    final y = transactionDate.year;
    return '$d/$m/$y';
  }

  String? get formattedDueDate {
    if (dueDate == null) return null;
    final d = dueDate!.day.toString().padLeft(2, '0');
    final m = dueDate!.month.toString().padLeft(2, '0');
    final y = dueDate!.year;
    return '$d/$m/$y';
  }

  /// Verifica se o usuário autenticado pode editar ou excluir esta movimentação
  /// segundo os 3 níveis de privacidade (`shared` = ambos; `individual_transparent`
  /// e `private` = somente `ownerUid`).
  bool canUserModify(String userUid) {
    if (audit.visibility == VisibilityScope.shared) {
      return true;
    }
    return audit.ownerUid == userUid;
  }

  /// Verifica se o usuário autenticado pode visualizar esta movimentação.
  bool canUserRead(String userUid) {
    if (audit.visibility == VisibilityScope.shared ||
        audit.visibility == VisibilityScope.individualTransparent) {
      return true;
    }
    return audit.ownerUid == userUid;
  }

  FinanceTransactionModel copyWith({
    String? title,
    double? amount,
    bool? isIncome,
    String? categoryName,
    DateTime? transactionDate,
    String? responsibleUid,
    String? notes,
    AuditMetadata? audit,
    String? incomeSource,
    String? paymentMethod,
    DateTime? dueDate,
    bool clearDueDate = false,
    ExpenseSplitBreakdown? split,
  }) {
    return FinanceTransactionModel(
      id: id,
      coupleId: coupleId,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      isIncome: isIncome ?? this.isIncome,
      categoryName: categoryName ?? this.categoryName,
      transactionDate: transactionDate ?? this.transactionDate,
      responsibleUid: responsibleUid ?? this.responsibleUid,
      notes: notes ?? this.notes,
      audit: audit ?? this.audit,
      incomeSource: incomeSource ?? this.incomeSource,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      split: split ?? this.split,
    );
  }

  /// Serializa os campos completos da Etapa 2 para o Firestore.
  Map<String, dynamic> toFirestoreStage2Map() {
    final createdTs = Timestamp.fromDate(audit.createdAt);
    final updatedTs = Timestamp.fromDate(audit.updatedAt);
    final txDateTs = Timestamp.fromDate(transactionDate);

    return {
      'id': id,
      'coupleId': coupleId,
      'ownerUid': audit.ownerUid,
      'title': title.trim(),
      'category': encodeCategoryWithMetadata(),
      'amount': amount,
      'isIncome': isIncome,
      'transactionDate': txDateTs,
      'visibility': audit.visibility.firestoreValue,
      'createdBy': audit.createdBy,
      'createdAt': createdTs,
      'updatedBy': audit.updatedBy,
      'updatedAt': updatedTs,
    };
  }

  /// Mapa de atualização compatível com as regras estritas do Firestore.
  Map<String, dynamic> toFirestoreUpdateMap() {
    return {
      'title': title.trim(),
      'category': encodeCategoryWithMetadata(),
      'amount': amount,
      'isIncome': isIncome,
      'transactionDate': Timestamp.fromDate(transactionDate),
      'visibility': audit.visibility.firestoreValue,
      'updatedBy': audit.updatedBy,
      'updatedAt': Timestamp.fromDate(audit.updatedAt),
    };
  }

  /// Codifica o nome da categoria e os metadados ricos da Etapa 2 (divisão 50/50,
  /// personalizada, vencimento, forma de pagamento, origem, responsável, observações)
  /// de forma legível e 100% compatível com o campo `category` validado no Firestore.
  String encodeCategoryWithMetadata() {
    final meta = <String, dynamic>{
      'cat': categoryName.trim(),
      'resp': responsibleUid,
      'notes': notes.trim(),
      if (isIncome) 'src': incomeSource.trim(),
      if (!isIncome) 'pm': paymentMethod.trim(),
      if (!isIncome && dueDate != null) 'due': dueDate!.toIso8601String(),
      if (!isIncome && split != null) 'split': split!.toMap(),
    };
    return '${categoryName.trim()}||OS2:${ jsonEncode(meta)}';
  }

  factory FinanceTransactionModel.fromFirestore(Map<String, dynamic> data) {
    final rawCategory = data['category'] as String? ?? 'Outros';
    final ownerUid = data['ownerUid'] as String? ?? '';
    final amount = (data['amount'] as num?)?.toDouble() ?? 0.0;
    final isIncome = data['isIncome'] as bool? ?? false;
    final txDate = _extractDate(data['transactionDate']);

    var categoryName = rawCategory;
    var responsibleUid = data['responsibleUid'] as String? ?? ownerUid;
    var notes = data['notes'] as String? ?? '';
    var incomeSource = data['incomeSource'] as String? ?? 'Salário / Renda';
    var paymentMethod = data['paymentMethod'] as String? ?? 'PIX';
    DateTime? dueDate = data['dueDate'] != null ? _extractDate(data['dueDate']) : null;
    ExpenseSplitBreakdown? split;

    if (rawCategory.contains('||OS2:')) {
      final parts = rawCategory.split('||OS2:');
      categoryName = parts.first.trim().isEmpty ? 'Outros' : parts.first.trim();
      try {
        final decoded = jsonDecode(parts.last) as Map<String, dynamic>;
        categoryName = decoded['cat'] as String? ?? categoryName;
        responsibleUid = decoded['resp'] as String? ?? responsibleUid;
        notes = decoded['notes'] as String? ?? notes;
        incomeSource = decoded['src'] as String? ?? incomeSource;
        paymentMethod = decoded['pm'] as String? ?? paymentMethod;
        if (decoded['due'] is String) {
          dueDate = DateTime.tryParse(decoded['due'] as String);
        }
        if (decoded['split'] is Map<String, dynamic>) {
          split = ExpenseSplitBreakdown.fromMap(
            decoded['split'] as Map<String, dynamic>,
            fallbackAmount: amount,
            fallbackOwnerUid: ownerUid,
          );
        }
      } catch (_) {
        // Fallback seguro caso o JSON não esteja presente
      }
    } else if (data['split'] is Map<String, dynamic>) {
      split = ExpenseSplitBreakdown.fromMap(
        data['split'] as Map<String, dynamic>,
        fallbackAmount: amount,
        fallbackOwnerUid: ownerUid,
      );
    }

    if (!isIncome && split == null) {
      split = ExpenseSplitBreakdown.singleResponsible(
        totalAmount: amount,
        responsibleUid: responsibleUid,
        partnerAUid: ownerUid,
        partnerBUid: 'partner_b',
      );
    }

    return FinanceTransactionModel(
      id: data['id'] as String? ?? '',
      coupleId: data['coupleId'] as String? ?? '',
      title: data['title'] as String? ?? '',
      amount: amount,
      isIncome: isIncome,
      categoryName: categoryName,
      transactionDate: txDate,
      responsibleUid: responsibleUid,
      notes: notes,
      incomeSource: incomeSource,
      paymentMethod: paymentMethod,
      dueDate: dueDate,
      split: split,
      audit: AuditMetadata(
        ownerUid: ownerUid,
        createdBy: data['createdBy'] as String? ?? ownerUid,
        updatedBy: data['updatedBy'] as String? ?? ownerUid,
        createdAt: _extractDate(data['createdAt']),
        updatedAt: _extractDate(data['updatedAt']),
        visibility: VisibilityScope.fromFirestore(
          data['visibility'] as String? ?? 'shared',
        ),
      ),
    );
  }

  static DateTime _extractDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
