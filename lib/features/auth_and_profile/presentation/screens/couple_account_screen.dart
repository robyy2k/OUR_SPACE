import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme_controller.dart';
import '../../../../core/utils/image_sync_codec.dart';
import '../../../../core/utils/platform_runtime.dart';
import '../../../../core/widgets/couple_avatar_widget.dart';
import '../../../../core/widgets/release_notes_dialog.dart';
import '../../../couple_experience/data/models/sync_level_model.dart';
import '../../../couple_experience/presentation/widgets/sync_level_sheet.dart';
import '../../../our_ai/data/services/our_ai_attachment_native_channel.dart';
import '../../../planning/data/services/planning_notification_service.dart';
import '../../data/models/private_gift_vault_model.dart';
import '../../data/models/user_profile_model.dart';
import '../../data/repositories/private_gift_vault_repository.dart';
import '../../../../core/widgets/floral_decorations.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../../../core/widgets/scope_badge.dart';

/// Tela completa da Etapa 1:
/// - Cadastro com nome, e-mail, senha e escolha do Perfil Azul ou Rosa
/// - Login e Logout com persistência de sessão
/// - Recuperação de senha
/// - Criação do Espaço Privado do Casal (limite de 2 integrantes)
/// - Geração, cópia e revogação de código de convite seguro de uso único
/// - Vinculação do 2º integrante por código de convite
/// - Adição de registros reais no Firestore com escolha dos 3 níveis de privacidade
class CoupleAccountScreen extends StatefulWidget {
  const CoupleAccountScreen({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  State<CoupleAccountScreen> createState() => _CoupleAccountScreenState();
}

enum _AuthFormMode { signIn, signUp, resetPassword }

class _CoupleAccountScreenState extends State<CoupleAccountScreen> {
  _AuthFormMode _authMode = _AuthFormMode.signIn;
  String _selectedTheme = 'pink';

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  final TextEditingController _spaceNameController =
      TextEditingController(text: 'Nosso Espaço');
  final TextEditingController _targetEmailController = TextEditingController();
  final TextEditingController _inviteCodeInputController =
      TextEditingController();

  // Campos para adicionar lançamento/meta/compromisso real no Firestore
  int _realRecordType = 0; // 0 = Finanças, 1 = Meta, 2 = Compromisso
  bool _txIsIncome = true;
  VisibilityScope _recordScope = VisibilityScope.shared;
  final TextEditingController _recordTitleController = TextEditingController();
  final TextEditingController _recordSubtitleOrCategoryController =
      TextEditingController(text: 'Geral');
  final TextEditingController _recordAmountController = TextEditingController();
  final TextEditingController _recordTargetAmountController =
      TextEditingController(text: '1000');

  String? _feedbackBannerMessage;
  bool _isFeedbackSuccess = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _spaceNameController.dispose();
    _targetEmailController.dispose();
    _inviteCodeInputController.dispose();
    _recordTitleController.dispose();
    _recordSubtitleOrCategoryController.dispose();
    _recordAmountController.dispose();
    _recordTargetAmountController.dispose();
    super.dispose();
  }

  void _showFeedback(String message, {required bool isSuccess}) {
    if (!mounted) return;
    setState(() {
      _feedbackBannerMessage = message;
      _isFeedbackSuccess = isSuccess;
    });
  }

  String _readableError(Object e) {
    final raw = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
    if (raw.contains('[firebase_')) {
      return 'Não foi possível concluir agora. Verifique sua conexão e tente novamente.';
    }
    return raw.isEmpty ? 'Ocorreu um erro inesperado. Tente novamente.' : raw;
  }

  Future<void> _submitAuth() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _feedbackBannerMessage = null;
    });

    try {
      if (_authMode == _AuthFormMode.signUp) {
        final user = await widget.controller.signUp(
          displayName: _nameController.text,
          email: _emailController.text,
          password: _passwordController.text,
          partnerTheme: _selectedTheme,
        );
        _showFeedback(
          'Conta criada com sucesso para ${user.displayName}!',
          isSuccess: true,
        );
      } else if (_authMode == _AuthFormMode.signIn) {
        final user = await widget.controller.signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );
        _showFeedback(
          'Bem-vindo(a) de volta, ${user.displayName}!',
          isSuccess: true,
        );
      } else {
        await widget.controller.sendPasswordReset(_emailController.text);
        _showFeedback(
          'Link de recuperação enviado para ${_emailController.text.trim()}.',
          isSuccess: true,
        );
      }
    } catch (e) {
      _showFeedback(_readableError(e), isSuccess: false);
    }
  }

  Future<void> _handleCreateSpace() async {
    FocusScope.of(context).unfocus();
    try {
      final space = await widget.controller.createCoupleSpace(
        spaceName: _spaceNameController.text,
      );
      _showFeedback(
        'Espaço "${space.name}" criado! Agora gere o convite para o seu par.',
        isSuccess: true,
      );
    } catch (e) {
      _showFeedback(_readableError(e), isSuccess: false);
    }
  }

  Future<void> _handleGenerateInvite() async {
    FocusScope.of(context).unfocus();
    try {
      final invite = await widget.controller.generateInviteCode(
        targetEmail: _targetEmailController.text,
      );
      _showFeedback(
        'Convite seguro ${invite.code} gerado (uso único • válido por 48h).',
        isSuccess: true,
      );
    } catch (e) {
      _showFeedback(_readableError(e), isSuccess: false);
    }
  }

  Future<void> _handleJoinWithInvite() async {
    FocusScope.of(context).unfocus();
    try {
      final space = await widget.controller.joinCoupleWithInvite(
        _inviteCodeInputController.text,
      );
      _inviteCodeInputController.clear();
      _showFeedback(
        'Vinculação concluída! Você entrou no espaço "${space.name}".',
        isSuccess: true,
      );
    } catch (e) {
      _showFeedback(_readableError(e), isSuccess: false);
    }
  }

  Future<void> _handleAddRealRecord() async {
    FocusScope.of(context).unfocus();
    final title = _recordTitleController.text.trim();
    if (title.isEmpty) {
      _showFeedback('Informe um título para o registro.', isSuccess: false);
      return;
    }

    try {
      if (_realRecordType == 0) {
        final amount = double.tryParse(
              _recordAmountController.text.trim().replaceAll(',', '.'),
            ) ??
            0.0;
        if (amount <= 0) {
          _showFeedback('Informe um valor maior que zero.', isSuccess: false);
          return;
        }
        await widget.controller.addRealTransaction(
          title: title,
          category: _recordSubtitleOrCategoryController.text.trim().isEmpty
              ? 'Geral'
              : _recordSubtitleOrCategoryController.text.trim(),
          amount: amount,
          isIncome: _txIsIncome,
          visibility: _recordScope,
        );
      } else if (_realRecordType == 1) {
        final current = double.tryParse(
              _recordAmountController.text.trim().replaceAll(',', '.'),
            ) ??
            0.0;
        final target = double.tryParse(
              _recordTargetAmountController.text.trim().replaceAll(',', '.'),
            ) ??
            1000.0;
        await widget.controller.addRealGoal(
          title: title,
          subtitle: _recordSubtitleOrCategoryController.text.trim().isEmpty
              ? 'Meta sincronizada'
              : _recordSubtitleOrCategoryController.text.trim(),
          currentAmount: current,
          targetAmount: target <= 0 ? 1000.0 : target,
          deadlineLabel: 'Meta Ativa',
          visibility: _recordScope,
        );
      } else {
        await widget.controller.addRealCalendarEvent(
          title: title,
          notes: _recordSubtitleOrCategoryController.text.trim(),
          eventType: 'Compromisso',
          eventDate: DateTime.now().add(const Duration(days: 1)),
          visibility: _recordScope,
        );
      }

      _recordTitleController.clear();
      _recordAmountController.clear();
      _showFeedback(
        'Registro salvo e sincronizado em tempo real (${_recordScope.label})!',
        isSuccess: true,
      );
    } catch (e) {
      _showFeedback(_readableError(e), isSuccess: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final isAuthenticated = controller.isAuthenticated;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              isAuthenticated
                  ? 'Conta & Espaço do Casal'
                  : 'Entrar no OUR SPACE',
            ),
          ),
          body: SafeArea(
            child: Stack(
              children: [
                const Positioned(
                  top: 0,
                  right: -8,
                  child: TopRightFloralHeader(width: 175, height: 74),
                ),
                ListView(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
                  children: [
                    _AppearanceSelectorCard(controller: controller),
                    const SizedBox(height: 12),
                    _NotificationDiagnosticsCard(controller: controller),
                    const SizedBox(height: 12),
                    _PrivateGiftVaultCard(controller: controller),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const ValueKey('open_release_notes_btn'),
                        onPressed: () => showReleaseNotesDialog(context),
                        icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                        label: const Text('Ver novidades da versão 1.2.0'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (controller.isOffline)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.badgePinkOf(context),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.wifi_off_rounded,
                                color: AppColors.primaryPink,
                                size: 18,
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Modo offline detectado. O Firestore sincronizará automaticamente assim que a conexão voltar.',
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(context),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (_feedbackBannerMessage != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: _isFeedbackSuccess
                                ? AppColors.badgeBlueOf(context)
                                : AppColors.badgePinkOf(context),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _isFeedbackSuccess
                                  ? AppColors.primaryBlue
                                  : AppColors.primaryPink,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _isFeedbackSuccess
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.error_outline_rounded,
                                color: _isFeedbackSuccess
                                    ? AppColors.primaryBlue
                                    : AppColors.primaryPink,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _feedbackBannerMessage!,
                                  style: TextStyle(
                                    color: AppColors.textPrimaryOf(context),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (!isAuthenticated)
                      _buildAuthCard(controller)
                    else ...[
                      _buildAuthenticatedProfileCard(controller),
                      const SizedBox(height: 16),
                      _buildCoupleSpaceSection(controller),
                      if (controller.hasCoupleSpace) ...[
                        const SizedBox(height: 16),
                        _buildRealRecordCreatorCard(controller),
                      ],
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAuthCard(CoupleWorkspaceController controller) {
    return OurSpaceGlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.badgePinkOf(context),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.lock_person_rounded,
                  color: AppColors.primaryPink,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Acesso Exclusivo do Casal',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Conta privada protegida para vocês dois',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Seletor Entrar / Criar Conta / Recuperar Senha
          Row(
            children: [
              Expanded(
                child: _ModePillButton(
                  label: 'Entrar',
                  isSelected: _authMode == _AuthFormMode.signIn,
                  onTap: () => setState(() => _authMode = _AuthFormMode.signIn),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ModePillButton(
                  label: 'Criar Conta',
                  isSelected: _authMode == _AuthFormMode.signUp,
                  onTap: () => setState(() => _authMode = _AuthFormMode.signUp),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ModePillButton(
                  label: 'Recuperar',
                  isSelected: _authMode == _AuthFormMode.resetPassword,
                  onTap: () =>
                      setState(() => _authMode = _AuthFormMode.resetPassword),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          if (_authMode == _AuthFormMode.signUp) ...[
            TextField(
              key: const ValueKey('auth_name_field'),
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Seu nome ou apelido',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Escolha sua identidade visual no casal:',
              style: TextStyle(
                color: AppColors.textSecondaryOf(context),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: const ValueKey('theme_choice_blue'),
                    onTap: () => setState(() => _selectedTheme = 'blue'),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 12,
                      ),
                      decoration: BoxDecoration(
                        color: _selectedTheme == 'blue'
                            ? AppColors.badgeBlueOf(context)
                            : AppColors.backgroundOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _selectedTheme == 'blue'
                              ? AppColors.primaryBlue
                              : AppColors.borderOf(context),
                          width: 1.4,
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.circle,
                            size: 12,
                            color: AppColors.primaryBlue,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Perfil Azul',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    key: const ValueKey('theme_choice_pink'),
                    onTap: () => setState(() => _selectedTheme = 'pink'),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 12,
                      ),
                      decoration: BoxDecoration(
                        color: _selectedTheme == 'pink'
                            ? AppColors.badgePinkOf(context)
                            : AppColors.backgroundOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _selectedTheme == 'pink'
                              ? AppColors.primaryPink
                              : AppColors.borderOf(context),
                          width: 1.4,
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.circle,
                            size: 12,
                            color: AppColors.primaryPink,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Perfil Rosa',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],

          TextField(
            key: const ValueKey('auth_email_field'),
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'E-mail',
              prefixIcon: Icon(Icons.alternate_email_rounded),
            ),
          ),

          if (_authMode != _AuthFormMode.resetPassword) ...[
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('auth_password_field'),
              controller: _passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Senha (mínimo 6 caracteres)',
                prefixIcon: Icon(Icons.lock_outline_rounded),
              ),
            ),
          ],

          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('auth_submit_button'),
              onPressed: controller.isBusy ? null : _submitAuth,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryPink,
                foregroundColor: AppColors.surfaceOf(context),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                controller.isBusy
                    ? 'Processando...'
                    : switch (_authMode) {
                        _AuthFormMode.signIn => 'Entrar na Conta',
                        _AuthFormMode.signUp => 'Cadastrar Conta Individual',
                        _AuthFormMode.resetPassword =>
                          'Enviar E-mail de Recuperação',
                      },
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<String?> _pickLinuxImagePath() async {
    try {
      final zenity = await Process.run(
        'zenity',
        [
          '--file-selection',
          '--title=Escolher foto de perfil',
          '--file-filter=Imagens | *.png *.jpg *.jpeg *.webp',
        ],
      );
      if (zenity.exitCode == 0) {
        final path = (zenity.stdout as String).trim();
        if (path.isNotEmpty) return path;
      }
    } catch (_) {}

    try {
      final kdialog = await Process.run(
        'kdialog',
        ['--getopenfilename', '.', '*.png *.jpg *.jpeg *.webp|Imagens'],
      );
      if (kdialog.exitCode == 0) {
        final path = (kdialog.stdout as String).trim();
        if (path.isNotEmpty) return path;
      }
    } catch (_) {}

    return null;
  }

  Future<void> _pickAndSaveAvatar(OurAiAttachmentPickerSource source) async {
    try {
      String? filePath;
      if (isLinuxDesktopRuntime) {
        filePath = await _pickLinuxImagePath();
      } else {
        final picked = await OurAiAttachmentNativeChannel().pickAttachmentFile(
          source: source,
          storageSubdir: 'couple_avatars',
        );
        filePath = picked?.filePath;
      }
      if (filePath == null || filePath.trim().isEmpty) return;

      final compressed = await ImageSyncCodec.compressAvatarForFirestore(
        filePath,
      );
      await widget.controller.updateMyAvatarBase64(compressed.base64Data);
      _showFeedback('Foto de perfil atualizada!', isSuccess: true);
    } catch (e) {
      final raw = e.toString();
      final is403 = raw.contains('PERMISSION_DENIED') ||
          raw.contains('permission-denied') ||
          raw.contains('403');
      _showFeedback(
        is403
            ? 'Permissão negada no Firestore (403). Publique as regras atualizadas em firebase/firestore.rules.'
            : 'Não foi possível atualizar a foto: $e',
        isSuccess: false,
      );
    }
  }

  Future<void> _removeAvatar() async {
    try {
      await widget.controller.updateMyAvatarBase64(null);
      _showFeedback('Foto de perfil removida.', isSuccess: true);
    } catch (e) {
      final raw = e.toString();
      final is403 = raw.contains('PERMISSION_DENIED') ||
          raw.contains('permission-denied') ||
          raw.contains('403');
      _showFeedback(
        is403
            ? 'Permissão negada no Firestore (403). Publique as regras atualizadas em firebase/firestore.rules.'
            : 'Não foi possível remover a foto: $e',
        isSuccess: false,
      );
    }
  }

  Future<void> _showAvatarOptionsSheet(UserProfileModel user) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Foto de perfil',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(
                isLinuxDesktopRuntime
                    ? 'Escolher imagem no computador'
                    : 'Escolher da galeria',
              ),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _pickAndSaveAvatar(OurAiAttachmentPickerSource.gallery);
              },
            ),
            if (!isLinuxDesktopRuntime)
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Tirar foto com a câmera'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _pickAndSaveAvatar(OurAiAttachmentPickerSource.camera);
                },
              ),
            if (user.avatarBase64 != null && user.avatarBase64!.isNotEmpty)
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.redAccent,
                ),
                title: const Text(
                  'Remover foto atual',
                  style: TextStyle(color: Colors.redAccent),
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _removeAvatar();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthenticatedProfileCard(CoupleWorkspaceController controller) {
    final user = controller.currentUser!;
    final isBlue = user.isBlueTheme;

    return OurSpaceGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InkWell(
                key: const ValueKey('account_avatar_picker_btn'),
                borderRadius: BorderRadius.circular(999),
                onTap: () => _showAvatarOptionsSheet(user),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CoupleAvatarWidget(
                      cacheKey: 'account_${user.uid}',
                      initials: user.initials,
                      avatarBase64: user.avatarBase64,
                      radius: 26,
                      isBlueTheme: isBlue,
                      showLuminousFrame: controller
                          .coupleExperienceController
                          .syncLevel
                          .hasAvatarFrames,
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: isBlue
                              ? AppColors.primaryBlue
                              : AppColors.primaryPink,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.surfaceOf(context),
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.photo_camera_rounded,
                          size: 11,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.displayName,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      user.email,
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isBlue
                            ? AppColors.badgeBlueOf(context)
                            : AppColors.badgePinkOf(context),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        isBlue
                            ? 'Perfil Azul Autenticado'
                            : 'Perfil Rosa Autenticado',
                        style: TextStyle(
                          color: isBlue
                              ? AppColors.primaryBlue
                              : AppColors.primaryPink,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                key: const ValueKey('logout_button'),
                onPressed: controller.isBusy
                    ? null
                    : () async {
                        await controller.signOut();
                        _showFeedback('Sessão encerrada com segurança.', isSuccess: true);
                      },
                icon: const Icon(Icons.logout_rounded, size: 17),
                label: const Text('Sair'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: () => _showAvatarOptionsSheet(user),
                icon: const Icon(Icons.add_a_photo_outlined, size: 16),
                label: Text(
                  user.avatarBase64 != null && user.avatarBase64!.isNotEmpty
                      ? 'Trocar foto'
                      : 'Adicionar foto de perfil',
                ),
              ),
              if (user.avatarBase64 != null && user.avatarBase64!.isNotEmpty)
                TextButton.icon(
                  onPressed: _removeAvatar,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 16,
                    color: Colors.redAccent,
                  ),
                  label: const Text(
                    'Remover foto',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCoupleSpaceSection(CoupleWorkspaceController controller) {
    final space = controller.coupleSpace;

    if (space == null) {
      return Column(
        children: [
          // Criar novo espaço
          OurSpaceGlassCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '1. Criar Espaço Privado do Casal',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Crie o ambiente exclusivo para vocês dois e gere um código de convite de uso único.',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('space_name_field'),
                  controller: _spaceNameController,
                  decoration: const InputDecoration(
                    labelText: 'Nome do espaço do casal',
                    prefixIcon: Icon(Icons.favorite_border_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const ValueKey('create_space_button'),
                    onPressed: controller.isBusy ? null : _handleCreateSpace,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      foregroundColor: AppColors.surfaceOf(context),
                    ),
                    child: const Text('Criar Nosso Espaço'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Entrar por código de convite
          OurSpaceGlassCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '2. Ou Entrar com Código de Convite',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Recebeu o código do seu par? Digite abaixo para vincular sua conta atomicamente.',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('join_invite_code_field'),
                  controller: _inviteCodeInputController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Código de Convite (ex.: OS-ABCD-1234)',
                    prefixIcon: Icon(Icons.vpn_key_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const ValueKey('join_space_button'),
                    onPressed: controller.isBusy ? null : _handleJoinWithInvite,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryPink,
                      foregroundColor: AppColors.surfaceOf(context),
                    ),
                    child: const Text('Entrar no Espaço do Casal'),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final membersCount = space.memberUids.length;
    final isComplete = membersCount >= 2;
    final inviteCode =
        controller.activeInvitation?.code ?? space.activeInviteCode;

    return OurSpaceGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isComplete ? AppColors.badgeBlueOf(context) : AppColors.badgePinkOf(context),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    isComplete
                        ? 'CASAL COMPLETO • 2/2 INTEGRANTES'
                        : 'AGUARDANDO PARCEIRO(A) • 1/2',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isComplete
                          ? AppColors.primaryBlue
                          : AppColors.primaryPink,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (kDebugMode)
                Text(
                  'ID: ${space.coupleId.substring(0, space.coupleId.length.clamp(1, 8))}',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11,
                  ),
                )
              else
                Text(
                  'Espaço privado',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            space.name,
            style: TextStyle(
              color: AppColors.textPrimaryOf(context),
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          for (final member in controller.coupleMembers)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  CoupleAvatarWidget(
                    cacheKey: 'space_member_${member.userId}',
                    initials: member.displayName.trim().isNotEmpty
                        ? member.displayName
                            .trim()
                            .substring(
                              0,
                              member.displayName.trim().length.clamp(1, 2),
                            )
                            .toUpperCase()
                        : 'OS',
                    avatarBase64: (member.avatarBase64 != null &&
                            member.avatarBase64!.trim().isNotEmpty)
                        ? member.avatarBase64
                        : (member.userId == controller.currentUser?.uid
                            ? controller.currentUser?.avatarBase64
                            : (controller.partnerUserProfile?.uid == member.userId
                                ? controller.partnerUserProfile?.avatarBase64
                                : null)),
                    radius: 14,
                    isBlueTheme: member.partnerTheme == 'blue',
                    showLuminousFrame: controller
                        .coupleExperienceController
                        .syncLevel
                        .hasAvatarFrames,
                    fontSize: 10,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${member.displayName} (${member.role == 'creator' ? 'Criador' : 'Parceiro(a)'})',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          if (!isComplete && space.ownerUid == controller.currentUser?.uid) ...[
            const Divider(height: 24),
            if (inviteCode != null && inviteCode.isNotEmpty) ...[
              Text(
                'Código de Convite Seguro Ativo (Uso Único):',
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.backgroundOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.primaryPink),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        inviteCode,
                        key: const ValueKey('generated_invite_code_text'),
                        style: TextStyle(
                          color: AppColors.textPrimaryOf(context),
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copiar código',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: inviteCode));
                        _showFeedback(
                          'Código $inviteCode copiado para a área de transferência!',
                          isSuccess: true,
                        );
                      },
                      icon: const Icon(
                        Icons.copy_rounded,
                        size: 19,
                        color: AppColors.primaryPink,
                      ),
                    ),
                    TextButton(
                      onPressed: controller.isBusy
                          ? null
                          : controller.revokeActiveInvite,
                      child: const Text('Revogar'),
                    ),
                  ],
                ),
              ),
            ] else ...[
              TextField(
                controller: _targetEmailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'E-mail do parceiro(a) (opcional)',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('generate_invite_button'),
                  onPressed: controller.isBusy ? null : _handleGenerateInvite,
                  icon: const Icon(Icons.key_rounded, size: 18),
                  label: const Text('Gerar Convite Seguro de Uso Único'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryPink,
                    foregroundColor: AppColors.surfaceOf(context),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildRealRecordCreatorCard(CoupleWorkspaceController controller) {
    return OurSpaceGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Registro Rápido',
            style: TextStyle(
              color: AppColors.textPrimaryOf(context),
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Crie lançamentos, metas ou compromissos rápidos com controle de privacidade.',
            style: TextStyle(
              color: AppColors.textSecondaryOf(context),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _ModePillButton(
                  label: 'Finanças',
                  isSelected: _realRecordType == 0,
                  onTap: () => setState(() => _realRecordType = 0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ModePillButton(
                  label: 'Meta',
                  isSelected: _realRecordType == 1,
                  onTap: () => setState(() => _realRecordType = 1),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ModePillButton(
                  label: 'Agenda',
                  isSelected: _realRecordType == 2,
                  onTap: () => setState(() => _realRecordType = 2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('real_record_title_field'),
            controller: _recordTitleController,
            decoration: const InputDecoration(
              labelText: 'Título',
              prefixIcon: Icon(Icons.edit_note_rounded),
            ),
          ),
          const SizedBox(height: 10),
          if (_realRecordType != 2) ...[
            if (_realRecordType == 0) ...[
              TextField(
                key: const ValueKey('real_record_amount_field'),
                controller: _recordAmountController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Valor (R\$)',
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Receita')),
                    ButtonSegment(value: false, label: Text('Despesa')),
                  ],
                  selected: {_txIsIncome},
                  onSelectionChanged: (s) =>
                      setState(() => _txIsIncome = s.first),
                ),
              ),
            ] else
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('real_record_amount_field'),
                      controller: _recordAmountController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Valor Atual',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _recordTargetAmountController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Meta Total (R\$)',
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 10),
          ],
          Text(
            'Nível de Privacidade:',
            style: TextStyle(
              color: AppColors.textSecondaryOf(context),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: VisibilityScope.values.map((scope) {
              final selected = _recordScope == scope;
              return InkWell(
                key: ValueKey('scope_choice_${scope.firestoreValue}'),
                onTap: () => setState(() => _recordScope = scope),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: selected
                          ? AppColors.primaryPink
                          : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: ScopeBadge(scope: scope),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('save_real_record_button'),
              onPressed: controller.isBusy ? null : _handleAddRealRecord,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: AppColors.surfaceOf(context),
              ),
              child: const Text('Salvar registro'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModePillButton extends StatelessWidget {
  const _ModePillButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.badgePinkOf(context)
              : AppColors.backgroundOf(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primaryPink : AppColors.borderOf(context),
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color:
                  isSelected ? AppColors.primaryPink : AppColors.textSecondaryOf(context),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _AppearanceSelectorCard extends StatelessWidget {
  const _AppearanceSelectorCard({required this.controller});

  final CoupleWorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppThemeController.instance,
        controller.coupleExperienceController,
      ]),
      builder: (context, _) {
        final themeCtrl = AppThemeController.instance;
        final current = themeCtrl.visualTheme;
        final syncLevel = controller.coupleExperienceController.syncLevel;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.borderOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    AppColors.isChristmas(context)
                        ? Icons.park_rounded
                        : Icons.palette_outlined,
                    size: 18,
                    color: AppColors.accentPinkOf(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Aparência do OUR SPACE',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('account_release_notes_btn'),
                    onPressed: () => showReleaseNotesDialog(context),
                    icon: const Icon(Icons.new_releases_outlined, size: 15),
                    label: const Text(
                      'Ver novidades da versão',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppVisualTheme.values.map((v) {
                  final isAuroraLocked =
                      v == AppVisualTheme.aurora && !syncLevel.hasAuroraTheme;
                  final selected = current == v;
                  return ChoiceChip(
                    key: ValueKey('account_theme_${v.code}'),
                    avatar: isAuroraLocked
                        ? const Icon(Icons.lock_outline_rounded, size: 15)
                        : null,
                    label: Text(
                      isAuroraLocked
                          ? 'Aurora Boreal (faltam ${syncLevel.pointsNeededForAurora} pts)'
                          : v.label,
                    ),
                    selected: selected,
                    onSelected: (_) {
                      if (isAuroraLocked) {
                        showSyncLevelMapDialog(context, controller);
                        return;
                      }
                      themeCtrl.setVisualTheme(v, markPromptSeen: true);
                    },
                  );
                }).toList(),
              ),
              if (syncLevel.hasAvatarFrames) ...[
                const SizedBox(height: 14),
                Text(
                  'Moldura luminosa do Avatar (Nível 2+)',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: kAvatarFrameOptions.map((frame) {
                    final selected = themeCtrl.avatarFrameId == frame.id;
                    return ChoiceChip(
                      label: Text(
                        frame.label,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      selected: selected,
                      onSelected: (_) => themeCtrl.setAvatarFrameId(frame.id),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _NotificationDiagnosticsCard extends StatefulWidget {
  const _NotificationDiagnosticsCard({required this.controller});

  final CoupleWorkspaceController controller;

  @override
  State<_NotificationDiagnosticsCard> createState() =>
      _NotificationDiagnosticsCardState();
}

class _NotificationDiagnosticsCardState
    extends State<_NotificationDiagnosticsCard> {
  bool? _permissionGranted;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    final granted = await widget.controller.planningNotificationService
        .checkNotificationPermission();
    if (mounted) {
      setState(() => _permissionGranted = granted);
    }
  }

  Future<void> _requestOrOpenSettings() async {
    setState(() => _busy = true);
    final service = widget.controller.planningNotificationService;
    await service.createNotificationChannels();
    final granted = await service.requestNotificationPermission();
    if (!granted) {
      await service.openNotificationSettings();
    }
    if (mounted) {
      setState(() {
        _permissionGranted = granted;
        _busy = false;
      });
    }
  }

  Future<void> _sendTestNotification() async {
    setState(() => _busy = true);
    final service = widget.controller.planningNotificationService;
    await service.createNotificationChannels();
    await service.requestNotificationPermission();
    final ok = await service.showLocalNotification(
      preferences: widget.controller.notificationPreferences,
      uniqueKey: 'test_notif_${DateTime.now().millisecondsSinceEpoch}',
      title: 'OUR SPACE • Teste de Notificação',
      body: 'As notificações nativas do casal estão funcionando perfeitamente!',
      channelId: PlanningNotificationService.chatChannelId,
      targetRoute: 'coupleChat',
    );
    await _refreshStatus();
    if (mounted) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Notificação de teste enviada!'
                : 'Não foi possível enviar: verifique a permissão do sistema.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final granted = _permissionGranted;
    final statusLabel = granted == null
        ? 'Verificando...'
        : (granted ? 'Ativada' : 'Desativada');
    final statusColor = granted == true
        ? AppColors.christmasEmerald
        : AppColors.accentPinkOf(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_active_outlined,
                size: 18,
                color: AppColors.accentBlueOf(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Notificações do Aparelho',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (granted != true)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _requestOrOpenSettings,
                  icon: const Icon(Icons.security_rounded, size: 16),
                  label: const Text('Ativar permissão'),
                ),
              FilledButton.icon(
                key: const ValueKey('send_test_notification_btn'),
                onPressed: _busy ? null : _sendTestNotification,
                icon: const Icon(Icons.send_rounded, size: 16),
                label: const Text('Enviar notificação de teste'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PrivateGiftVaultCard extends StatefulWidget {
  const _PrivateGiftVaultCard({required this.controller});

  final CoupleWorkspaceController controller;

  @override
  State<_PrivateGiftVaultCard> createState() => _PrivateGiftVaultCardState();
}

class _PrivateGiftVaultCardState extends State<_PrivateGiftVaultCard> {
  final PrivateGiftVaultRepository _repo = PrivateGiftVaultRepository();
  int _refreshNonce = 0;

  Future<void> _showAddItemDialog(BuildContext context, String uid) async {
    final titleCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    var category = 'Roupa/Calçado';
    const categories = ['Roupa/Calçado', 'Cor/Estilo', 'Desejo/Link', 'Outro'];

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Nova dica no Cofre Secreto'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'O que anotar (ex.: Tênis branco 37)',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: categories.map((c) {
                    return ChoiceChip(
                      label: Text(c, style: const TextStyle(fontSize: 11.5)),
                      selected: category == c,
                      onSelected: (_) => setModalState(() => category = c),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Detalhes, cores, links ou tamanhos',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Faixa de preço opcional (R\$)',
                    prefixText: 'R\$ ',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Salvar em segredo'),
            ),
          ],
        ),
      ),
    );

    if (saved != true || titleCtrl.text.trim().isEmpty) return;
    final price = double.tryParse(priceCtrl.text.replaceAll(',', '.').trim());
    final item = PrivateGiftVaultItem(
      id: 'gift_${DateTime.now().millisecondsSinceEpoch}',
      title: titleCtrl.text.trim(),
      category: category,
      notes: notesCtrl.text.trim(),
      estimatedPrice: price,
      updatedAt: DateTime.now(),
    );
    await _repo.saveItem(uid: uid, item: item);
    if (mounted) {
      setState(() => _refreshNonce++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = widget.controller.activeViewer.uid;

    return Container(
      key: const ValueKey('private_gift_vault_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 18,
                color: AppColors.accentPinkOf(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cofre Privado de Presentes',
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Adicionar dica secreta',
                onPressed: () => _showAddItemDialog(context, uid),
                icon: Icon(
                  Icons.add_circle_outline_rounded,
                  color: AppColors.accentBlueOf(context),
                ),
              ),
            ],
          ),
          Text(
            '100% invisível para o seu par: anote tamanhos, cores e ideias.',
            style: TextStyle(
              color: AppColors.textSecondaryOf(context),
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: 10),
          StreamBuilder<List<PrivateGiftVaultItem>>(
            key: ValueKey('vault_stream_${uid}_$_refreshNonce'),
            stream: _repo.watchItems(uid),
            builder: (context, snapshot) {
              final items = snapshot.data ?? const <PrivateGiftVaultItem>[];
              if (items.isEmpty) {
                return Text(
                  'Nenhuma dica secreta salva ainda.',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12,
                  ),
                );
              }
              return Column(
                children: [
                  ...items.map((item) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.elevatedSurfaceOf(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.borderOf(context)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${item.title} • ${item.category}',
                                    style: TextStyle(
                                      color: AppColors.textPrimaryOf(context),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (item.notes.isNotEmpty ||
                                      item.estimatedPrice != null)
                                    Text(
                                      [
                                        if (item.notes.isNotEmpty) item.notes,
                                        if (item.estimatedPrice != null)
                                          '~R\$ ${item.estimatedPrice!.toStringAsFixed(0)}',
                                      ].join(' • '),
                                      style: TextStyle(
                                        color:
                                            AppColors.textSecondaryOf(context),
                                        fontSize: 11.5,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 18),
                              onPressed: () async {
                                await _repo.deleteItem(
                                  uid: uid,
                                  itemId: item.id,
                                );
                                if (mounted) {
                                  setState(() => _refreshNonce++);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.controller.setTabIndex(4);
                      },
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text('Pedir sugestões à OUR AI'),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
