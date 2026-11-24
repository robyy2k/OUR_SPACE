import 'package:flutter/material.dart';

import '../../features/auth_and_profile/presentation/screens/couple_account_screen.dart';
import '../models/couple_preview_state.dart';
import '../services/firebase_bootstrap_service.dart';
import '../theme/app_colors.dart';

/// Card de status que exibe:
/// - Quando autenticado: o estado real da conta, espaço do casal, convites e sincronização.
/// - Quando não autenticado: acesso rápido para Entrar / Criar Conta no Firebase
///   (`our-space-20d65`) ou alternar a prévia demonstrativa.
class DemoModeBanner extends StatelessWidget {
  const DemoModeBanner({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  void _openAccountScreen(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CoupleAccountScreen(controller: controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAuth = controller.isAuthenticated;
    final isDemo = controller.showDemoData;
    final firebaseReady = FirebaseBootstrapService.isInitialized;
    final space = controller.coupleSpace;

    if (isAuth) {
      final user = controller.currentUser!;
      final spaceSubtitle = space == null
          ? 'Toque em "Espaço" para criar o espaço do casal ou usar um convite.'
          : (space.isComplete
              ? 'Espaço "${space.name}" sincronizado (2/2 integrantes).'
              : 'Espaço "${space.name}" criado (1/2). Gere ou compartilhe o convite.');

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.pureWhite,
          borderRadius: BorderRadius.circular(18),
          boxShadow: AppColors.softCardShadow,
          border: Border.all(
            color: AppColors.softBlue,
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: AppColors.softBlue,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.verified_user_rounded,
                size: 16,
                color: AppColors.primaryBlue,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SINCRONIZAÇÃO EM TEMPO REAL • ${user.displayName.toUpperCase()}',
                    style: const TextStyle(
                      color: AppColors.primaryBlue,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    spaceSubtitle,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              key: const ValueKey('open_couple_space_button'),
              onPressed: () => _openAccountScreen(context),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.pureWhite,
                backgroundColor: AppColors.primaryPink,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: Text(
                space == null ? 'Espaço' : 'Gerenciar',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.pureWhite,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppColors.softCardShadow,
        border: Border.all(
          color: isDemo ? AppColors.pastelPink : AppColors.softBlue,
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: isDemo ? AppColors.pastelPink : AppColors.softBlue,
              shape: BoxShape.circle,
            ),
            child: Icon(
              firebaseReady
                  ? Icons.cloud_done_rounded
                  : (isDemo
                      ? Icons.auto_awesome_rounded
                      : Icons.cloud_off_rounded),
              size: 15,
              color: isDemo ? AppColors.primaryPink : AppColors.primaryBlue,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  firebaseReady
                      ? (isDemo
                          ? 'PRÉVIA DEMONSTRATIVA • CONECTADO'
                          : 'ESPAÇO DO CASAL • AGUARDANDO LOGIN')
                      : (isDemo
                          ? 'MODO DEMONSTRATIVO • OFFLINE'
                          : 'BEM-VINDO AO OUR SPACE • FAÇA LOGIN'),
                  style: TextStyle(
                    color:
                        isDemo ? AppColors.primaryPink : AppColors.primaryBlue,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isDemo
                      ? 'Dados marcados com [DEMO] são apenas para validação visual.'
                      : 'Sem dados fictícios exibidos. Entre na sua conta real.',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          TextButton(
            key: const ValueKey('banner_auth_button'),
            onPressed: () => _openAccountScreen(context),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.pureWhite,
              backgroundColor: AppColors.primaryBlue,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: const Text(
              'Entrar',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
          TextButton(
            onPressed: controller.toggleDemoData,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              backgroundColor:
                  isDemo ? AppColors.pastelPink : AppColors.softBlue,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: Text(
              isDemo ? 'Limpar' : 'Ver Demo',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
