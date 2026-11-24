import 'dart:math' as math;

import '../../../../core/models/visibility_scope.dart';
import '../models/our_ai_attachment_model.dart';
import '../models/our_ai_message_model.dart';
import '../models/our_ai_pending_action_model.dart';
import 'our_ai_read_tools.dart';
import 'our_ai_workspace_bridge.dart';
import 'our_ai_write_tools.dart';

/// Dados financeiros extraídos localmente de um anexo (nota, comprovante ou extrato).
class OurAiExtractedReceiptDraft {
  const OurAiExtractedReceiptDraft({
    required this.isIncome,
    required this.title,
    required this.amount,
    required this.categoryName,
    required this.transactionDate,
    required this.dateWasInferredFromText,
    required this.sourceFileName,
  });

  final bool isIncome;
  final String title;
  final double amount;
  final String categoryName;
  final DateTime transactionDate;
  final bool dateWasInferredFromText;
  final String sourceFileName;
}

/// Resultado da análise local de anexos no fluxo da OUR AI (Subfase 5C).
class OurAiAttachmentAnalysisResult {
  const OurAiAttachmentAnalysisResult({
    required this.handled,
    required this.replyText,
    this.usedToolName,
    this.pendingAction,
    this.needsClarification = false,
  });

  final bool handled;
  final String replyText;
  final String? usedToolName;
  final OurAiPendingActionModel? pendingAction;
  final bool needsClarification;
}

/// Analisador local e honesto para anexos da OUR AI (imagens, PDFs, planilhas e documentos).
///
/// Regras obrigatórias:
/// - Nunca inventa informações ausentes no texto extraído localmente.
/// - Sempre deixa explícito quando a resposta veio de extração local (OCR/parser)
///   e quando o provedor visual avançado está indisponível em modo simulado.
/// - Para comprovantes e notas fiscais, nunca grava transações automaticamente:
///   prepara prévia editável/confirmável reutilizando [OurAiWriteTools].
class OurAiAttachmentAnalyzerService {
  const OurAiAttachmentAnalyzerService({
    required this.writeTools,
  });

  final OurAiWriteTools writeTools;

  /// Resolve anexos disponíveis apenas na conversa autorizada atual ([threadKind]).
  ///
  /// Ordem de prioridade: do anexo ativo atual para os mais recentes na mesma thread.
  static List<OurAiAttachmentModel> collectAuthorizedAttachments({
    OurAiAttachmentModel? activeAttachment,
    List<OurAiAttachmentModel> recentThreadAttachments = const [],
  }) {
    final result = <OurAiAttachmentModel>[];
    final seenIds = <String>{};

    void addIfUnique(OurAiAttachmentModel att) {
      final key = att.id.isNotEmpty ? att.id : '${att.fileName}|${att.sha256}';
      if (seenIds.add(key)) {
        result.add(att);
      }
    }

    if (activeAttachment != null) {
      addIfUnique(activeAttachment);
    }
    for (final att in recentThreadAttachments) {
      addIfUnique(att);
    }
    return result;
  }

  /// Tenta atender solicitações que dependem do anexo enviado agora ou recente na mesma thread.
  OurAiAttachmentAnalysisResult? tryAnalyze({
    required String rawUserMessage,
    required String normUserMessage,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required List<OurAiAttachmentModel> authorizedAttachments,
    required bool hasActiveAttachment,
    required bool isSimulatedMode,
    VisibilityScope? requestedVisibility,
  }) {
    if (authorizedAttachments.isEmpty) return null;

    final wantsAttachmentContext = hasActiveAttachment ||
        _referencesAttachment(normUserMessage) ||
        _asksReceiptRegistration(normUserMessage);

    if (!wantsAttachmentContext) return null;

    final target = _selectTargetAttachment(
      normUserMessage: normUserMessage,
      attachments: authorizedAttachments,
    );

    final extracted = target.extractedText.trim();
    final isFollowUpQuestion = !hasActiveAttachment &&
        _referencesAttachment(normUserMessage);

    if (_wantsFinancePreviewFromAttachment(normUserMessage, target, extracted)) {
      return _buildFinanceReceiptResponse(
        rawUserMessage: rawUserMessage,
        normUserMessage: normUserMessage,
        target: target,
        bridge: bridge,
        threadKind: threadKind,
        isSimulatedMode: isSimulatedMode,
        requestedVisibility: requestedVisibility,
      );
    }

    if (extracted.isEmpty) {
      return OurAiAttachmentAnalysisResult(
        handled: true,
        usedToolName: 'inspect_local_attachment',
        replyText: _buildEmptyExtractionReply(
          target: target,
          isSimulatedMode: isSimulatedMode,
        ),
      );
    }

    return OurAiAttachmentAnalysisResult(
      handled: true,
      usedToolName: 'answer_local_attachment_question',
      replyText: _buildQuestionAnswerReply(
        rawUserMessage: rawUserMessage,
        normUserMessage: normUserMessage,
        target: target,
        now: bridge.now,
        isFollowUp: isFollowUpQuestion,
        isSimulatedMode: isSimulatedMode,
      ),
    );
  }

  OurAiAttachmentAnalysisResult _buildFinanceReceiptResponse({
    required String rawUserMessage,
    required String normUserMessage,
    required OurAiAttachmentModel target,
    required OurAiWorkspaceBridge bridge,
    required OurAiThreadKind threadKind,
    required bool isSimulatedMode,
    VisibilityScope? requestedVisibility,
  }) {
    final extracted = target.extractedText.trim();
    if (extracted.isEmpty) {
      return OurAiAttachmentAnalysisResult(
        handled: true,
        needsClarification: true,
        usedToolName: 'inspect_local_attachment',
        replyText:
            'Recebi "${target.fileName}", mas não consegui extrair texto legível localmente '
            'para identificar valor ou estabelecimento${isSimulatedMode ? ' (e a visão avançada por IA está desativada no modo simulado atual)' : ''}. '
            'Se quiser registrar manualmente, me diga o valor e a descrição (por exemplo: "Registre uma despesa de R\$ 45,90 no mercado").',
      );
    }

    final draft = extractReceiptDraft(
      attachment: target,
      rawUserMessage: rawUserMessage,
      normUserMessage: normUserMessage,
      bridge: bridge,
    );

    if (draft == null) {
      return OurAiAttachmentAnalysisResult(
        handled: true,
        needsClarification: true,
        usedToolName: 'inspect_local_attachment',
        replyText:
            'Li localmente "${target.fileName}", mas não identifiquei com segurança um valor monetário '
            'para montar o lançamento sem risco de erro.\n\n'
            'Trecho extraído:\n${_excerptLines(extracted, maxLines: 5)}\n\n'
            'Informe o valor correto (ex.: "Lançar R\$ 78,50 desse comprovante") para que eu gere a prévia editável.',
      );
    }

    final preview = writeTools.prepareCreateTransactionPreview(
      bridge: bridge,
      threadKind: threadKind,
      isIncome: draft.isIncome,
      title: draft.title,
      amount: draft.amount,
      categoryName: draft.categoryName,
      transactionDate: draft.transactionDate,
      requestedVisibility: requestedVisibility,
      splitMode: normUserMessage.contains('individual') ||
              normUserMessage.contains('so meu') ||
              normUserMessage.contains('so minha')
          ? 'single_responsible'
          : 'equal_50_50',
      notes: 'Extraído localmente de: ${target.fileName}',
    );

    final honestyMode = isSimulatedMode
        ? 'Analisei o texto extraído localmente no dispositivo (o modo atual é simulado e sem IA visual externa).'
        : 'Analisei os dados extraídos do documento.';
    final dateNote = draft.dateWasInferredFromText
        ? 'Data identificada no documento: ${OurAiReadTools.formatDateBr(draft.transactionDate)}.'
        : 'Não encontrei data explícita no texto; usei ${OurAiReadTools.formatDateBr(draft.transactionDate)} como padrão — toque em "Editar" na prévia se precisar ajustar.';

    return OurAiAttachmentAnalysisResult(
      handled: true,
      usedToolName: preview.toolName,
      pendingAction: preview,
      replyText: '$honestyMode\n'
          'Identifiquei um possível lançamento em "${target.fileName}": '
          '${draft.title} • ${OurAiReadTools.formatBrl(draft.amount)} (${draft.categoryName}). '
          '$dateNote\n'
          'Nada foi salvo ainda: revise em "Editar" ou confirme abaixo para efetivar em Finanças.',
    );
  }

  /// Extrai rascunho conservador de comprovante/nota fiscal a partir de texto OCR/documento.
  static OurAiExtractedReceiptDraft? extractReceiptDraft({
    required OurAiAttachmentModel attachment,
    required String rawUserMessage,
    required String normUserMessage,
    required OurAiWorkspaceBridge bridge,
  }) {
    final text = attachment.extractedText.trim();
    if (text.isEmpty) return null;

    final userAmount = _extractExplicitMoneyValue(rawUserMessage);
    final amount = userAmount ?? _extractReceiptMoneyValue(text);
    if (amount == null || amount <= 0) return null;

    final normAll = normalizePt('$text\n$rawUserMessage');
    final isIncome = _looksLikeIncomeReceipt(normUserMessage, normalizePt(text));

    final extractedDate = _extractReceiptDate(text, bridge.now);
    final txDate = extractedDate ?? bridge.now;

    final title = _extractMerchantOrTitle(
      text: text,
      attachment: attachment,
      isIncome: isIncome,
    );

    final categoryName = inferCategory(
      normAll,
      bridge,
      isIncome: isIncome,
    );

    return OurAiExtractedReceiptDraft(
      isIncome: isIncome,
      title: title,
      amount: amount,
      categoryName: categoryName,
      transactionDate: txDate,
      dateWasInferredFromText: extractedDate != null,
      sourceFileName: attachment.fileName,
    );
  }

  String _buildEmptyExtractionReply({
    required OurAiAttachmentModel target,
    required bool isSimulatedMode,
  }) {
    final buffer = StringBuffer()
      ..writeln('Recebi o anexo "${target.fileName}" (${target.kind.label}, ${target.formattedByteSize}).')
      ..writeln(
        'Não há texto legível extraído localmente neste arquivo (${target.extractionEngine}).',
      );
    if (target.warnings.isNotEmpty) {
      buffer.writeln('Observação técnica: ${target.warnings.first}');
    }
    if (isSimulatedMode) {
      buffer.writeln(
        'No momento o app está operando com resposta simulada e processamento local no dispositivo, sem modelo visual externo para interpretar fotos sem texto.',
      );
    }
    if (target.kind == OurAiAttachmentKind.image) {
      buffer.write(
        'Se a imagem tiver texto (como nota fiscal ou documento), tente enviar uma foto mais nítida e bem iluminada.',
      );
    }
    return buffer.toString().trim();
  }

  String _buildQuestionAnswerReply({
    required String rawUserMessage,
    required String normUserMessage,
    required OurAiAttachmentModel target,
    required DateTime now,
    required bool isFollowUp,
    required bool isSimulatedMode,
  }) {
    final extracted = target.extractedText.trim();
    final headerParts = <String>[
      target.kind.label,
      target.formattedByteSize,
      if (target.pageCount != null && target.pageCount! > 0)
        '${target.processedPages ?? target.pageCount}/${target.pageCount} pág.',
      if (target.sheetSummaries.isNotEmpty)
        '${target.sheetSummaries.length} aba(s)',
    ];

    final modeBanner = isSimulatedMode
        ? 'Baseado apenas na leitura local no dispositivo (${target.extractionEngine}); o provedor visual externo não está ativo no modo simulado.'
        : 'Baseado no conteúdo extraído de "${target.fileName}".';

    final buffer = StringBuffer()
      ..writeln(
        '${isFollowUp ? 'Sobre o anexo' : 'Anexo recebido:'} "${target.fileName}" (${headerParts.join(' • ')}).',
      )
      ..writeln(modeBanner);

    if (target.truncated && target.truncationReason != null) {
      buffer.writeln('Aviso: ${target.truncationReason}');
    }

    // Perguntas específicas sobre valores ou totais encontrados no texto.
    if (_asksAboutMoney(normUserMessage)) {
      final moneyMatches = _extractAllMoneyCandidates(extracted);
      if (moneyMatches.isNotEmpty) {
        final totalSuggested = _extractReceiptMoneyValue(extracted);
        buffer.writeln();
        if (totalSuggested != null) {
          buffer.writeln(
            'Principal valor encontrado no texto: ${OurAiReadTools.formatBrl(totalSuggested)}.',
          );
        }
        buffer.writeln(
          'Valores identificados: ${moneyMatches.take(5).map(OurAiReadTools.formatBrl).join(', ')}.',
        );
      } else {
        buffer.writeln('\nNão encontrei valores monetários explícitos no texto extraído.');
      }
    }

    // Perguntas específicas sobre datas.
    if (_asksAboutDate(normUserMessage)) {
      final date = _extractReceiptDate(extracted, now);
      buffer.writeln();
      if (date != null) {
        buffer.writeln(
          'Data identificada no texto extraído: ${OurAiReadTools.formatDateBr(date)}.',
        );
      } else {
        buffer.writeln('Não encontrei uma data explícita no texto extraído.');
      }
    }

    // Busca linhas relevantes para a pergunta do usuário quando há pergunta específica.
    final relevantLines = _findRelevantLines(
      normQuestion: normUserMessage,
      extractedText: extracted,
    );
    if (relevantLines.isNotEmpty && !_isGenericSummaryPrompt(normUserMessage)) {
      buffer
        ..writeln()
        ..writeln('Trechos mais relacionados à sua pergunta:')
        ..writeln(relevantLines.map((l) => '• $l').join('\n'));
    } else {
      buffer
        ..writeln()
        ..writeln('Conteúdo extraído:')
        ..writeln(_excerptLines(extracted, maxLines: 8));
    }

    if (target.sheetSummaries.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('Estrutura das abas:')
        ..writeln(
          target.sheetSummaries
              .map(
                (s) =>
                    '• ${s.name}: ${s.totalRowCount} linha(s) x ${s.totalColumnCount} coluna(s)${s.truncated ? ' (parcial)' : ''}',
              )
              .join('\n'),
        );
    }

    return buffer.toString().trim();
  }

  static bool _referencesAttachment(String normText) {
    if (normText.isEmpty) return true;
    const cues = [
      'anexo',
      'arquivo',
      'documento',
      'imagem',
      'foto',
      'pdf',
      'planilha',
      'tabela',
      'csv',
      'xlsx',
      'docx',
      'comprovante',
      'nota fiscal',
      'cupom',
      'fatura',
      'boleto',
      'recibo',
      'resuma',
      'resumo',
      'resume',
      'o que diz',
      'o que aparece',
      'o que esta escrito',
      'o que tem n',
      'leia',
      'ler ',
      'extraia',
      'analise',
      'interprete',
      'quantas linhas',
      'quantas paginas',
      'quantas abas',
      'nesse ',
      'nessa ',
      'neste ',
      'nesta ',
      'desse ',
      'dessa ',
      'deste ',
      'desta ',
    ];
    for (final c in cues) {
      if (normText.contains(c)) return true;
    }
    return false;
  }

  static bool _asksReceiptRegistration(String normText) {
    const receiptCues = [
      'nota fiscal',
      'cupom fiscal',
      'comprovante',
      'recibo',
      'boleto',
      'fatura',
    ];
    const actionCues = [
      'lanca',
      'lance',
      'lancar',
      'registra',
      'registre',
      'registrar',
      'salva',
      'salve',
      'adiciona',
      'adicione',
      'cadastra',
      'cadastre',
      'despesa',
      'receita',
      'gasto',
      'importa',
    ];
    final hasReceipt = receiptCues.any(normText.contains);
    final hasAction = actionCues.any(normText.contains);
    return hasReceipt && hasAction;
  }

  static bool _wantsFinancePreviewFromAttachment(
    String normUser,
    OurAiAttachmentModel target,
    String extracted,
  ) {
    final normDoc = normalizePt(extracted);
    final userAskedFinance = _asksReceiptRegistration(normUser) ||
        (normUser.contains('lanca') ||
                normUser.contains('registra') ||
                normUser.contains('salva') ||
                normUser.contains('adiciona') ||
                normUser.contains('despesa') ||
                normUser.contains('receita')) &&
            (_referencesAttachment(normUser) || extracted.isNotEmpty);

    if (userAskedFinance) return true;

    // Se o usuário apenas enviou o anexo ou pediu para analisar uma nota/comprovante claro,
    // também oferecemos a prévia editável automaticamente (sem gravar).
    final userWantsOnlySummary = normUser.contains('so resum') ||
        normUser.contains('apenas resum') ||
        normUser.contains('nao lanc') ||
        normUser.contains('não lanc');
    if (userWantsOnlySummary) return false;

    final userSentBlankOrAnalyze = normUser.isEmpty ||
        normUser.startsWith('anexo enviado') ||
        normUser.contains('analise') ||
        normUser.contains('leia') ||
        normUser.contains('comprovante') ||
        normUser.contains('nota') ||
        normUser.contains('recibo') ||
        normUser.contains('fatura');

    if (!userSentBlankOrAnalyze) return false;

    return _looksLikeFinancialReceiptDocument(normDoc) &&
        _extractReceiptMoneyValue(extracted) != null;
  }

  static bool _looksLikeFinancialReceiptDocument(String normDoc) {
    if (normDoc.isEmpty) return false;
    var score = 0;
    const strongMarkers = [
      'nota fiscal',
      'cupom fiscal',
      'danfe',
      'nfc-e',
      'nfce',
      'comprovante',
      'valor total',
      'total a pagar',
      'valor pago',
      'pix',
      'subtotal',
      'cnpj',
      'estabelecimento',
      'fatura',
      'boleto',
      'recebedor',
      'pagador',
    ];
    for (final marker in strongMarkers) {
      if (normDoc.contains(marker)) score++;
    }
    return score >= 2 ||
        (normDoc.contains('r\$') &&
            (normDoc.contains('total') || normDoc.contains('pago')));
  }

  static OurAiAttachmentModel _selectTargetAttachment({
    required String normUserMessage,
    required List<OurAiAttachmentModel> attachments,
  }) {
    if (attachments.length == 1) return attachments.first;

    if (normUserMessage.contains('pdf')) {
      for (final att in attachments) {
        if (att.kind == OurAiAttachmentKind.pdf) return att;
      }
    }
    if (normUserMessage.contains('planilha') ||
        normUserMessage.contains('xlsx') ||
        normUserMessage.contains('csv')) {
      for (final att in attachments) {
        if (att.kind == OurAiAttachmentKind.spreadsheet) return att;
      }
    }
    if (normUserMessage.contains('foto') ||
        normUserMessage.contains('imagem')) {
      for (final att in attachments) {
        if (att.kind == OurAiAttachmentKind.image) return att;
      }
    }

    for (final att in attachments) {
      final normName = normalizePt(att.fileName);
      if (normName.length >= 4 && normUserMessage.contains(normName)) {
        return att;
      }
    }

    return attachments.first;
  }

  static bool _looksLikeIncomeReceipt(String normUser, String normDoc) {
    if (normUser.contains('receita') ||
        normUser.contains('recebi') ||
        normUser.contains('entrada') ||
        normUser.contains('salario')) {
      return true;
    }
    if (normUser.contains('despesa') || normUser.contains('gasto')) {
      return false;
    }
    return normDoc.contains('credito em conta') ||
        normDoc.contains('transferencia recebida') ||
        normDoc.contains('pix recebido') ||
        normDoc.contains('contracheque') ||
        normDoc.contains('holerite');
  }

  static double? _extractExplicitMoneyValue(String rawText) {
    final m = RegExp(
      r'r\$\s*(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d{1,2}))?',
      caseSensitive: false,
    ).firstMatch(rawText);
    if (m == null) return null;
    final intPart = m.group(1)!.replaceAll('.', '');
    final decPart = (m.group(2) ?? '00').padRight(2, '0');
    return double.tryParse('$intPart.$decPart');
  }

  static double? _extractReceiptMoneyValue(String extractedText) {
    final lines = extractedText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    // 1. Linhas prioritárias de total / valor pago
    final totalLineRegex = RegExp(
      r'(?:valor\s+total|total\s+a\s+pagar|total\s+geral|valor\s+pago|valor\s+do\s+pix|valor\s+liquido|valor\s+documento|\btotal\b|\bvalor\b)',
      caseSensitive: false,
    );
    final totalCandidates = <double>[];
    for (final line in lines) {
      final normLine = normalizePt(line);
      if (normLine.contains('tribut') ||
          normLine.contains('aproxim') ||
          normLine.contains('troco') ||
          normLine.contains('desconto')) {
        continue;
      }
      if (totalLineRegex.hasMatch(normLine)) {
        totalCandidates.addAll(_extractMoneyFromLine(line));
      }
    }
    if (totalCandidates.isNotEmpty) {
      // Em cupom/comprovante com "Subtotal" + "Total", o último total ou o maior não-troco costuma ser o total final.
      return totalCandidates.last;
    }

    // 2. Qualquer ocorrência com R$ no documento
    final rCandidates = <double>[];
    for (final line in lines) {
      final normLine = normalizePt(line);
      if (normLine.contains('tribut') || normLine.contains('troco')) continue;
      for (final m in RegExp(
        r'r\$\s*(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d{2}))?',
        caseSensitive: false,
      ).allMatches(line)) {
        final intPart = m.group(1)!.replaceAll('.', '');
        final decPart = m.group(2) ?? '00';
        final val = double.tryParse('$intPart.$decPart');
        if (val != null && val > 0) rCandidates.add(val);
      }
    }
    if (rCandidates.isNotEmpty) {
      return rCandidates.reduce(math.max);
    }

    // 3. Candidatos decimais `,XX` (nunca inteiros soltos para evitar CNPJ/CEP/data)
    final all = _extractAllMoneyCandidates(extractedText);
    if (all.isEmpty) return null;
    return all.reduce(math.max);
  }

  static List<double> _extractMoneyFromLine(String line) {
    final values = <double>[];
    for (final m in RegExp(
      r'(?:r\$\s*)?(\d{1,3}(?:\.\d{3})+|\d+),(\d{2})(?![.\-/\d])',
      caseSensitive: false,
    ).allMatches(line)) {
      final intPart = m.group(1)!.replaceAll('.', '');
      final decPart = m.group(2)!;
      final val = double.tryParse('$intPart.$decPart');
      if (val != null && val > 0 && val < 10000000) {
        values.add(val);
      }
    }
    return values;
  }

  static List<double> _extractAllMoneyCandidates(String text) {
    final values = <double>[];
    for (final line in text.split('\n')) {
      final normLine = normalizePt(line);
      if (normLine.contains('cnpj') ||
          normLine.contains('cpf') ||
          normLine.contains('cep') ||
          normLine.contains('chave de acesso') ||
          normLine.contains('tribut')) {
        continue;
      }
      values.addAll(_extractMoneyFromLine(line));
    }
    return values;
  }

  static DateTime? _extractReceiptDate(String text, DateTime now) {
    final match = RegExp(r'\b(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{2,4})\b')
        .firstMatch(text);
    if (match != null) {
      final day = int.tryParse(match.group(1)!);
      final month = int.tryParse(match.group(2)!);
      final rawYear = int.tryParse(match.group(3)!);
      if (day != null &&
          month != null &&
          rawYear != null &&
          month >= 1 &&
          month <= 12 &&
          day >= 1 &&
          day <= 31) {
        final year = rawYear < 100 ? 2000 + rawYear : rawYear;
        final candidate = DateTime(year, month, day);
        if (candidate.month == month &&
            candidate.day == day &&
            year >= 2000 &&
            year <= now.year + 2) {
          return candidate;
        }
      }
    }

    final isoMatch = RegExp(r'\b(20\d{2})[\/\-](\d{2})[\/\-](\d{2})\b')
        .firstMatch(text);
    if (isoMatch != null) {
      final year = int.tryParse(isoMatch.group(1)!);
      final month = int.tryParse(isoMatch.group(2)!);
      final day = int.tryParse(isoMatch.group(3)!);
      if (year != null && month != null && day != null) {
        final candidate = DateTime(year, month, day);
        if (candidate.month == month && candidate.day == day) {
          return candidate;
        }
      }
    }
    return null;
  }

  static String _extractMerchantOrTitle({
    required String text,
    required OurAiAttachmentModel attachment,
    required bool isIncome,
  }) {
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.length >= 3)
        .toList();

    for (final line in lines) {
      final explicit = RegExp(
        r'^(?:estabelecimento|recebedor|favorecido|beneficiario|empresa|loja|origem|pagador|razao social)\s*[:\-]\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(normalizePt(line));
      if (explicit != null) {
        final rawColonIdx = line.indexOf(':');
        final rawDashIdx = line.indexOf('-');
        final cutIdx = rawColonIdx >= 0 ? rawColonIdx : rawDashIdx;
        if (cutIdx >= 0 && cutIdx + 1 < line.length) {
          final extractedName = _cleanTitle(line.substring(cutIdx + 1));
          if (extractedName.length >= 3) return extractedName;
        }
      }
    }

    const skipNoise = [
      'cupom fiscal',
      'nota fiscal',
      'danfe',
      'nfce',
      'nfc-e',
      'documento auxiliar',
      'comprovante',
      'transacao',
      'cnpj',
      'cpf',
      'inscricao estadual',
      'ie:',
      'data:',
      'hora:',
      'valor',
      'total',
      'pix',
      'autenticacao',
      'id da transacao',
      'via do cliente',
      '=== pagina',
      '=== aba',
    ];

    for (final line in lines.take(6)) {
      final norm = normalizePt(line);
      if (skipNoise.any(norm.contains)) continue;
      if (RegExp(r'^[\d\s.,:/\-]+$').hasMatch(line)) continue;
      if (RegExp(r'r\$', caseSensitive: false).hasMatch(line)) continue;
      final candidate = _cleanTitle(line);
      if (candidate.length >= 3 && candidate.length <= 60) {
        return candidate;
      }
    }

    final baseName = attachment.fileName
        .replaceFirst(RegExp(r'\.[^.]+$'), '')
        .replaceAll(RegExp(r'[_\-]+'), ' ')
        .trim();
    if (baseName.length >= 3) {
      return isIncome ? 'Receita ($baseName)' : baseName;
    }
    return isIncome ? 'Comprovante de receita' : 'Comprovante de despesa';
  }

  static String _cleanTitle(String raw) {
    return raw.replaceAll(RegExp(r'\s+'), ' ').trim().takeFirst(60);
  }

  /// Infere a categoria financeira preservando as categorias reais configuradas no workspace.
  static String inferCategory(
    String normAll,
    OurAiWorkspaceBridge bridge, {
    required bool isIncome,
  }) {
    for (final cat in bridge.financeCategories) {
      if (normAll.contains(normalizePt(cat.name))) {
        return cat.name;
      }
    }
    if (isIncome && normAll.contains('salario')) return 'Outros';

    const rules = <List<String>>[
      [
        'Alimentação',
        'mercado',
        'supermercado',
        'atacadao',
        'assai',
        'carrefour',
        'extra ',
        'padaria',
        'lanche',
        'almoco',
        'jantar',
        'cafe',
        'ifood',
        'comida',
        'restaurante',
        'hortifruti',
        'pao de acucar',
      ],
      [
        'Transporte',
        'uber',
        '99pop',
        'gasolina',
        'etanol',
        'combustivel',
        'posto',
        'estacionamento',
        'pedagio',
        'onibus',
        'metro',
      ],
      [
        'Moradia',
        'aluguel',
        'condominio',
        'energia',
        'enel',
        'cemig',
        'light',
        'agua',
        'sabesp',
        'internet',
        'iptu',
      ],
      [
        'Saúde',
        'farmacia',
        'drogaria',
        'droga raia',
        'drogasil',
        'pague menos',
        'remedio',
        'clinica',
        'hospital',
        'consulta',
        'exame',
        'dentista',
      ],
      [
        'Lazer',
        'cinema',
        'ingresso',
        'show',
        'parque',
        'teatro',
        'bar ',
      ],
      [
        'Assinaturas',
        'netflix',
        'spotify',
        'amazon',
        'prime',
        'icloud',
        'youtube',
        'streaming',
      ],
      [
        'Viagens',
        'hotel',
        'pousada',
        'passagem',
        'aerea',
        'airbnb',
        'hospedagem',
      ],
      [
        'Compras',
        'loja',
        'shopping',
        'roupa',
        'magazine',
        'americanas',
      ],
    ];

    for (final group in rules) {
      final targetCategory = group.first;
      for (final kw in group.skip(1)) {
        if (normAll.contains(kw)) {
          return targetCategory;
        }
      }
    }
    return 'Outros';
  }

  static bool _asksAboutMoney(String normText) {
    return normText.contains('valor') ||
        normText.contains('total') ||
        normText.contains('quanto') ||
        normText.contains('preco') ||
        normText.contains('custo') ||
        normText.contains('r\$');
  }

  static bool _asksAboutDate(String normText) {
    return normText.contains('data') ||
        normText.contains('quando') ||
        normText.contains('que dia');
  }

  static bool _isGenericSummaryPrompt(String normText) {
    return normText.isEmpty ||
        normText.startsWith('anexo enviado') ||
        normText.contains('resum') ||
        normText.contains('o que diz') ||
        normText.contains('o que aparece') ||
        normText.contains('o que esta escrito') ||
        normText.contains('leia') ||
        normText.contains('analis');
  }

  static List<String> _findRelevantLines({
    required String normQuestion,
    required String extractedText,
  }) {
    final stopWords = <String>{
      'qual',
      'quais',
      'esse',
      'essa',
      'este',
      'esta',
      'nesse',
      'nessa',
      'desse',
      'dessa',
      'arquivo',
      'anexo',
      'documento',
      'imagem',
      'planilha',
      'pdf',
      'sobre',
      'para',
      'como',
      'aparece',
      'mostra',
      'valor',
      'data',
    };

    final tokens = normQuestion
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 3 && !stopWords.contains(t))
        .toSet();

    if (tokens.isEmpty) return const [];

    final scored = <({int score, String line})>[];
    for (final rawLine in extractedText.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('===')) continue;
      final normLine = normalizePt(line);
      var hits = 0;
      for (final token in tokens) {
        if (normLine.contains(token)) hits++;
      }
      if (hits > 0) {
        scored.add((score: hits, line: line));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(5).map((e) => e.line).toList();
  }

  static String _excerptLines(String text, {int maxLines = 8}) {
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return '';
    final slice = lines.take(maxLines).join('\n');
    if (lines.length > maxLines) {
      return '$slice\n(...)';
    }
    return slice;
  }

  static String normalizePt(String input) {
    var s = input.toLowerCase();
    const map = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'é': 'e',
      'ê': 'e',
      'è': 'e',
      'í': 'i',
      'î': 'i',
      'ó': 'o',
      'ô': 'o',
      'õ': 'o',
      'ú': 'u',
      'ü': 'u',
      'ç': 'c',
    };
    map.forEach((k, v) => s = s.replaceAll(k, v));
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}

extension on String {
  String takeFirst(int maxChars) {
    if (length <= maxChars) return this;
    return substring(0, maxChars).trimRight();
  }
}
