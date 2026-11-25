import 'package:flutter/material.dart';
import '../../../../core/models/audited_record.dart';
import '../../../../core/models/visibility_scope.dart';
import '../../../../core/services/firebase_bootstrap_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/floral_decorations.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../../../core/widgets/scope_badge.dart';
import '../../../../firebase_options.dart';

/// Área de Diagnóstico Técnico e Desenvolvimento.
/// Exibe o status real da inicialização do Firebase, os tokens visuais
/// e o simulador do contrato de auditoria Firestore.
class BootstrapVerificationScreen extends StatefulWidget {
  const BootstrapVerificationScreen({super.key});

  @override
  State<BootstrapVerificationScreen> createState() =>
      _BootstrapVerificationScreenState();
}

class _BootstrapVerificationScreenState
    extends State<BootstrapVerificationScreen> {
  VisibilityScope _selectedScope = VisibilityScope.shared;
  String _activeActor = 'Perfil Azul';

  late AuditMetadata _demoAudit = AuditMetadata(
    ownerUid: 'uid_perfil_azul',
    createdBy: 'Perfil Azul',
    updatedBy: 'Perfil Azul',
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
    visibility: VisibilityScope.shared,
  );

  void _simulateUpdate(VisibilityScope scope) {
    setState(() {
      _selectedScope = scope;
      _demoAudit = _demoAudit.copyWithModification(
        modifiedByUid: _activeActor,
        modifiedAt: DateTime.now(),
        newVisibility: scope,
      );
    });
  }

  void _toggleActor() {
    setState(() {
      _activeActor =
          _activeActor == 'Perfil Azul' ? 'Perfil Rosa' : 'Perfil Azul';
      _demoAudit = _demoAudit.copyWithModification(
        modifiedByUid: _activeActor,
        modifiedAt: DateTime.now(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final firebaseReady = FirebaseBootstrapService.isInitialized;
    final errorMsg = FirebaseBootstrapService.initializationError;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Diagnóstico de Desenvolvimento'),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned(
              top: 0,
              right: -8,
              child: TopRightFloralHeader(width: 165, height: 68),
            ),
            ListView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
              children: [
                // Card de Diagnóstico de Conexão Firebase
                OurSpaceGlassCard(
                  backgroundColor:
                      firebaseReady ? AppColors.badgeBlueOf(context) : AppColors.badgePinkOf(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            firebaseReady
                                ? Icons.cloud_done_rounded
                                : Icons.info_outline_rounded,
                            color: firebaseReady
                                ? AppColors.primaryBlue
                                : AppColors.primaryPink,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            firebaseReady
                                ? 'FIREBASE INICIALIZADO COM SUCESSO'
                                : 'DIAGNÓSTICO FIREBASE (AMBIENTE DE TESTE)',
                            style: TextStyle(
                              color: firebaseReady
                                  ? AppColors.primaryBlue
                                  : AppColors.primaryPink,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Project ID: ${DefaultFirebaseOptions.android.projectId}',
                        style: textTheme.titleLarge?.copyWith(fontSize: 18),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'App ID Android: ${DefaultFirebaseOptions.android.appId}',
                        style: TextStyle(
                          color: AppColors.textSecondaryOf(context),
                          fontSize: 12,
                        ),
                      ),
                      if (errorMsg != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Detalhe: $errorMsg',
                          style: const TextStyle(
                            color: AppColors.primaryPink,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                OurSpaceGlassCard(
                  useGradientBorder: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Simulador de Contrato Firestore',
                              style: textTheme.titleLarge,
                            ),
                          ),
                          ScopeBadge(scope: _selectedScope),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _selectedScope.description,
                        style: textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: VisibilityScope.values.map((scope) {
                          final isSelected = scope == _selectedScope;
                          return ChoiceChip(
                            label: Text(scope.label),
                            selected: isSelected,
                            onSelected: (_) => _simulateUpdate(scope),
                            selectedColor: AppColors.badgePinkOf(context),
                            backgroundColor: AppColors.backgroundOf(context),
                            labelStyle: TextStyle(
                              color: isSelected
                                  ? AppColors.textPrimaryOf(context)
                                  : AppColors.textSecondaryOf(context),
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontSize: 12.5,
                            ),
                          );
                        }).toList(),
                      ),
                      const Divider(height: 26),
                      _AuditRow(
                        label: 'Criado por (createdBy)',
                        value: _demoAudit.createdBy,
                        accent: AppColors.primaryBlue,
                      ),
                      const SizedBox(height: 8),
                      _AuditRow(
                        label: 'Última alteração (updatedBy)',
                        value: _demoAudit.updatedBy,
                        accent: AppColors.primaryPink,
                      ),
                      const SizedBox(height: 8),
                      _AuditRow(
                        label: 'Código Firestore (visibility)',
                        value: _demoAudit.visibility.firestoreValue,
                        accent: AppColors.textSecondaryOf(context),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _toggleActor,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textPrimaryOf(context),
                            side: const BorderSide(
                              color: AppColors.primaryPink,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                          label: Text(
                            'Simular edição como: $_activeActor',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                OurSpaceGlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Paleta Oficial Clara & Floral',
                        style: textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _ColorSwatchChip(
                            name: 'Rosa pastel',
                            hex: '#FCE8F0',
                            color: AppColors.badgePinkOf(context),
                          ),
                          _ColorSwatchChip(
                            name: 'Azul suave',
                            hex: '#E7EEFF',
                            color: AppColors.badgeBlueOf(context),
                          ),
                          _ColorSwatchChip(
                            name: 'Branco',
                            hex: '#FFFFFF',
                            color: AppColors.surfaceOf(context),
                          ),
                          _ColorSwatchChip(
                            name: 'Azul principal',
                            hex: '#397BFA',
                            color: AppColors.primaryBlue,
                          ),
                          _ColorSwatchChip(
                            name: 'Rosa principal',
                            hex: '#F078B5',
                            color: AppColors.primaryPink,
                          ),
                          _ColorSwatchChip(
                            name: 'Texto escuro',
                            hex: '#493B50',
                            color: AppColors.textPrimaryOf(context),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AuditRow extends StatelessWidget {
  const _AuditRow({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppColors.textSecondaryOf(context),
            fontSize: 12.5,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: accent,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _ColorSwatchChip extends StatelessWidget {
  const _ColorSwatchChip({
    required this.name,
    required this.hex,
    required this.color,
  });

  final String name;
  final String hex;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.backgroundOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: AppColors.textPrimaryOf(context).withValues(alpha: 0.2),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                hex,
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
