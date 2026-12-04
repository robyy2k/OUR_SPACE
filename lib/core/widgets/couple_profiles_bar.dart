import 'package:flutter/material.dart';

import '../../features/auth_and_profile/presentation/screens/couple_account_screen.dart';
import '../models/couple_preview_state.dart';
import '../theme/app_colors.dart';
import 'couple_avatar_widget.dart';
import 'our_space_glass_card.dart';

/// Barra compacta com os dois perfis do casal (Azul #397BFA e Rosa #F078B5).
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: _PartnerPill(
              profile: blueProfile,
              isSelected: activeUid == blueProfile.uid,
              showLuminousFrame: controller
                  .coupleExperienceController
                  .syncLevel
                  .hasAvatarFrames,
              pastelBg: AppColors.softBlueOf(context),
              accentColor: AppColors.primaryBlue,
              tooltip: controller.isAuthenticated
                  ? 'Conta & Espaço do Casal'
                  : 'Alternar visão (${blueProfile.displayName})',
              onTap: () => _handlePillTap(context, blueProfile),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Tooltip(
              message: controller.hasCoupleSpace
                  ? controller.coupleSpace!.name
                  : 'Casal',
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.softPinkOf(context),
                ),
                child: const Icon(
                  Icons.favorite_rounded,
                  size: 13,
                  color: AppColors.primaryPink,
                ),
              ),
            ),
          ),
          Expanded(
            child: _PartnerPill(
              profile: pinkProfile,
              isSelected: activeUid == pinkProfile.uid,
              showLuminousFrame: controller
                  .coupleExperienceController
                  .syncLevel
                  .hasAvatarFrames,
              pastelBg: AppColors.softPinkOf(context),
              accentColor: AppColors.primaryPink,
              tooltip: controller.isAuthenticated
                  ? 'Conta & Espaço do Casal'
                  : 'Alternar visão (${pinkProfile.displayName})',
              onTap: () => _handlePillTap(context, pinkProfile),
            ),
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
    this.showLuminousFrame = false,
    required this.pastelBg,
    required this.accentColor,
    required this.tooltip,
    required this.onTap,
  });

  final PartnerProfile profile;
  final bool isSelected;
  final bool showLuminousFrame;
  final Color pastelBg;
  final Color accentColor;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? pastelBg : AppColors.backgroundOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? accentColor : AppColors.borderOf(context),
              width: isSelected ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            children: [
              CoupleAvatarWidget(
                cacheKey: 'bar_${profile.uid}',
                initials: profile.initials,
                avatarBase64: profile.avatarBase64,
                radius: 13,
                isBlueTheme: profile.isBlueTheme,
                showLuminousFrame: showLuminousFrame,
                accentColor: accentColor,
                backgroundColor: accentColor.withValues(alpha: 0.16),
                fontSize: 10.5,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  profile.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isSelected)
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: accentColor,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
