import 'package:flutter/material.dart';

import '../../features/auth_and_profile/presentation/screens/couple_account_screen.dart';
import '../models/couple_preview_state.dart';
import '../theme/app_colors.dart';
import 'our_space_glass_card.dart';

/// Card branco delicado com a identificação dos dois perfis do casal
/// (Perfil Azul #E7EEFF / #397BFA e Perfil Rosa #FCE8F0 / #F078B5).
class CoupleProfilesBar extends StatelessWidget {
  const CoupleProfilesBar({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  void _handlePillTap(BuildContext context, PartnerProfile profile) {
    if (controller.isAuthenticated) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CoupleAccountScreen(controller: controller),
        ),
      );
      return;
    }
    controller.switchActiveViewer(profile);
  }

  @override
  Widget build(BuildContext context) {
    final activeUid = controller.activeViewer.uid;
    final blueProfile = controller.bluePartnerProfile;
    final pinkProfile = controller.pinkPartnerProfile;

    return OurSpaceGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.softPinkOf(context),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    controller.hasCoupleSpace
                        ? controller.coupleSpace!.name.toUpperCase()
                        : 'PERFIS DO CASAL',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.primaryPink,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                Text(
                  controller.isAuthenticated
                      ? 'Toque para gerenciar casal'
                      : 'Toque para alternar visão',
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _PartnerPill(
                  profile: blueProfile,
                  isSelected: activeUid == blueProfile.uid,
                  pastelBg: AppColors.softBlueOf(context),
                  accentColor: AppColors.primaryBlue,
                  onTap: () => _handlePillTap(context, blueProfile),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.softPinkOf(context),
                  ),
                  child: const Icon(
                    Icons.favorite_rounded,
                    size: 15,
                    color: AppColors.primaryPink,
                  ),
                ),
              ),
              Expanded(
                child: _PartnerPill(
                  profile: pinkProfile,
                  isSelected: activeUid == pinkProfile.uid,
                  pastelBg: AppColors.softPinkOf(context),
                  accentColor: AppColors.primaryPink,
                  onTap: () => _handlePillTap(context, pinkProfile),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PartnerPill extends StatelessWidget {
  const _PartnerPill({
    required this.profile,
    required this.isSelected,
    required this.pastelBg,
    required this.accentColor,
    required this.onTap,
  });

  final PartnerProfile profile;
  final bool isSelected;
  final Color pastelBg;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? pastelBg : AppColors.backgroundOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? accentColor : AppColors.borderOf(context),
            width: isSelected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 15,
              backgroundColor: accentColor.withValues(alpha: 0.16),
              child: Text(
                profile.initials,
                style: TextStyle(
                  color: accentColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textPrimaryOf(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    isSelected ? 'Visão ativa' : 'Selecionar',
                    style: TextStyle(
                      color: isSelected
                          ? accentColor
                          : AppColors.textSecondaryOf(context),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
