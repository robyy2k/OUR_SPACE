import '../models/our_ai_message_model.dart';
import '../models/our_ai_pending_action_model.dart';
import '../repositories/our_ai_repository.dart';
import 'our_ai_memory_service.dart';
import 'our_ai_tool_validators.dart';
import 'our_ai_workspace_bridge.dart';
import 'our_ai_write_tools.dart';

/// Resultado da tentativa de confirmar ou cancelar uma prévia de ação da OUR AI.
class OurAiActionConfirmationOutcome {
  const OurAiActionConfirmationOutcome({
    required this.accepted,
    required this.status,
    required this.message,
    this.createdRecordId,
  });

  final bool accepted;
  final OurAiActionStatus status;
  final String message;
  final String? createdRecordId;
}

/// Serviço responsável pela integridade, autorização, expiração e execução
/// sem duplicidade do fluxo obrigatório de prévia + confirmação (Seção 5).
class OurAiActionConfirmationService {
  OurAiActionConfirmationService({
    OurAiWriteTools? writeTools,
  }) : _writeTools = writeTools ?? const OurAiWriteTools();

  final OurAiWriteTools _writeTools;
  final Set<String> _inFlightActionIds = <String>{};
  final Set<String> _finalizedActionIds = <String>{};

  Future<OurAiActionConfirmationOutcome> confirmPendingAction({
    required OurAiMessageModel message,
    required OurAiWorkspaceBridge bridge,
    required OurAiRepository aiRepository,
    required OurAiMemoryService memoryService,
    required OurAiThreadKind activeThreadKind,
    DateTime? nowOverride,
  }) async {
    final action =
        OurAiPendingActionModel.tryFromJsonString(message.pendingActionJson);
    if (action == null) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: 'Esta mensagem não possui uma prévia de ação válida.',
      );
    }

    // 1. Prevenção estrita de duplicidade (toque duplo ou corrida)
    if (_inFlightActionIds.contains(action.actionId) ||
        _finalizedActionIds.contains(action.actionId) ||
        message.actionStatus == OurAiActionStatus.confirmed ||
        message.actionStatus == OurAiActionStatus.cancelled ||
        action.isConfirmed ||
        action.isCancelled) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message:
            'Esta prévia já foi processada anteriormente e não pode ser executada duas vezes.',
      );
    }

    // 2. Bloqueio de prévia adulterada / diferente da apresentada originalmente
    if (!action.verifyDigest()) {
      const msg =
          'Bloqueado por segurança: os dados da prévia não correspondem à proposta original apresentada pela OUR AI.';
      await _persistStatusSafely(
        aiRepository: aiRepository,
        bridge: bridge,
        message: message,
        status: OurAiActionStatus.failed,
        updatedAction: action.copyWith(
          status: OurAiActionStatus.failed,
          errorMessage: msg,
        ),
      );
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: msg,
      );
    }

    // 3. Verificação de casal, thread e integrante solicitante
    try {
      OurAiAuthorizationGuard.assertCoupleAccess(
        bridge: bridge,
        requestedCoupleId: action.coupleId,
      );
    } on OurAiToolValidationException catch (e) {
      return OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: e.message,
      );
    }

    if (action.threadKind != activeThreadKind ||
        message.threadKind != activeThreadKind) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message:
            'A prévia só pode ser confirmada dentro do mesmo modo de conversa em que foi gerada.',
      );
    }

    if (action.requestedByUid != bridge.viewerUid) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message:
            'Somente o integrante que solicitou esta prévia pode confirmar sua execução.',
      );
    }

    // 4. Expiração da prévia
    final now = nowOverride ?? bridge.now;
    if (action.isExpired(now)) {
      const expiredMsg =
          'Esta prévia expirou. Envie novamente a solicitação para gerar uma prévia atualizada.';
      await _persistStatusSafely(
        aiRepository: aiRepository,
        bridge: bridge,
        message: message,
        status: OurAiActionStatus.failed,
        updatedAction: action.copyWith(
          status: OurAiActionStatus.failed,
          errorMessage: expiredMsg,
        ),
      );
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: expiredMsg,
      );
    }

    // 5. Execução real somente após confirmação explícita e aguardando retorno real
    _inFlightActionIds.add(action.actionId);
    try {
      final execResult = await _writeTools.executeConfirmedAction(
        action: action,
        bridge: bridge,
        aiRepository: aiRepository,
        memoryService: memoryService,
        activeThreadKind: activeThreadKind,
      );

      final confirmedAction = action.copyWith(
        status: OurAiActionStatus.confirmed,
        executedAt: now,
        executionResultMessage: execResult.successMessage,
        createdRecordId: execResult.createdRecordId,
        clearErrorMessage: true,
      );

      await aiRepository.updateMessageActionStatus(
        coupleId: bridge.coupleId,
        threadKind: message.threadKind,
        messageId: message.id,
        actionStatus: OurAiActionStatus.confirmed,
        actorUid: bridge.viewerUid,
        pendingActionJson: confirmedAction.toJsonString(),
      );

      _finalizedActionIds.add(action.actionId);
      return OurAiActionConfirmationOutcome(
        accepted: true,
        status: OurAiActionStatus.confirmed,
        message: execResult.successMessage,
        createdRecordId: execResult.createdRecordId,
      );
    } catch (e) {
      final errMsg =
          'Não foi possível concluir a operação no repositório: $e';
      await _persistStatusSafely(
        aiRepository: aiRepository,
        bridge: bridge,
        message: message,
        status: OurAiActionStatus.failed,
        updatedAction: action.copyWith(
          status: OurAiActionStatus.failed,
          errorMessage: errMsg,
        ),
      );
      return OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: errMsg,
      );
    } finally {
      _inFlightActionIds.remove(action.actionId);
    }
  }

  Future<OurAiActionConfirmationOutcome> cancelPendingAction({
    required OurAiMessageModel message,
    required OurAiWorkspaceBridge bridge,
    required OurAiRepository aiRepository,
  }) async {
    final action =
        OurAiPendingActionModel.tryFromJsonString(message.pendingActionJson);
    if (action == null) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: 'Prévia de ação inválida.',
      );
    }
    if (_finalizedActionIds.contains(action.actionId) ||
        message.actionStatus == OurAiActionStatus.confirmed ||
        message.actionStatus == OurAiActionStatus.cancelled) {
      return const OurAiActionConfirmationOutcome(
        accepted: false,
        status: OurAiActionStatus.failed,
        message: 'Esta prévia já foi finalizada anteriormente.',
      );
    }

    final cancelledAction = action.copyWith(
      status: OurAiActionStatus.cancelled,
      executionResultMessage:
          'Operação cancelada por ${bridge.viewerName}. Nenhuma alteração foi salva.',
      clearErrorMessage: true,
    );

    await aiRepository.updateMessageActionStatus(
      coupleId: bridge.coupleId,
      threadKind: message.threadKind,
      messageId: message.id,
      actionStatus: OurAiActionStatus.cancelled,
      actorUid: bridge.viewerUid,
      pendingActionJson: cancelledAction.toJsonString(),
    );

    _finalizedActionIds.add(action.actionId);
    return OurAiActionConfirmationOutcome(
      accepted: true,
      status: OurAiActionStatus.cancelled,
      message: cancelledAction.executionResultMessage!,
    );
  }

  Future<void> _persistStatusSafely({
    required OurAiRepository aiRepository,
    required OurAiWorkspaceBridge bridge,
    required OurAiMessageModel message,
    required OurAiActionStatus status,
    required OurAiPendingActionModel updatedAction,
  }) async {
    try {
      await aiRepository.updateMessageActionStatus(
        coupleId: bridge.coupleId,
        threadKind: message.threadKind,
        messageId: message.id,
        actionStatus: status,
        actorUid: bridge.viewerUid,
        pendingActionJson: updatedAction.toJsonString(),
      );
    } catch (_) {
      // Se o repositório/rede também falhar ao gravar o status de erro,
      // mantemos o retorno explícito de erro na UI sem afirmar sucesso.
    }
  }
}
