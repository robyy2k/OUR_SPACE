import 'package:flutter/material.dart';

import '../../features/auth_and_profile/presentation/screens/couple_account_screen.dart';
import '../models/couple_preview_state.dart';
import '../theme/app_colors.dart';
import 'our_space_glass_card.dart';

/// Banner compacto exibido apenas quando o usuário ainda não entrou na conta
/// ou quando o espaço do casal ainda aguarda o segundo integrante (1/2).
///
/// Quando o casal autenticado já está completo (2/2), retorna `SizedBox.shrink()`
/// sem exibir indicadores técnicos de sincronia Firebase na tela inicial.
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
    final space = controller.coupleSpace;

    if (isAuth) {
      // Casal completo e autenticado: sem balão técnico de sincronia na Home.
      if (space != null && space.isComplete) {
        return const SizedBox.shrink();
      }

      return OurSpaceGlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: AppColors.softPinkOf(context),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.person_add_alt_1_rounded,
                size: 16,
                color: AppColors.primaryPink,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                space == null
                    ? 'Crie ou entre no espaço do casal'
                    : 'Convide seu par (1/2)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              key: const ValueKey('open_couple_space_button'),
              onPressed: () => _openAccountScreen(context),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: AppColors.primaryPink,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: Text(
                space == null ? 'Espaço' : 'Convite',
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

    return OurSpaceGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: isDemo
                  ? AppColors.softPinkOf(context)
                  : AppColors.softBlueOf(context),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isDemo
                  ? Icons.auto_awesome_rounded
                  : Icons.favorite_border_rounded,
              size: 15,
              color: isDemo ? AppColors.primaryPink : AppColors.primaryBlue,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isDemo ? 'Modo demonstração' : 'Entre na conta do casal',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            tooltip: isDemo ? 'Limpar demonstração' : 'Ver demonstração',
            onPressed: controller.toggleDemoData,
            icon: Icon(
              isDemo
                  ? Icons.layers_clear_outlined
                  : Icons.visibility_outlined,
              size: 17,
              color: AppColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(width: 4),
          TextButton(
            key: const ValueKey('banner_auth_button'),
            onPressed: () => _openAccountScreen(context),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: AppColors.primaryBlue,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
        ],
      ),
    );
  }
}
