import 'package:flutter/material.dart';

import '../../features/couple_experience/data/models/sync_level_model.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme_controller.dart';
import '../utils/image_sync_codec.dart';

/// Avatar reutilizável do casal com foto real (`avatarBase64`) em cache LRU
/// (`BoxFit.cover`), fallback para iniciais estilizadas e suporte a moldura
/// luminosa (Nível 2+ de Sintonia).
class CoupleAvatarWidget extends StatelessWidget {
  const CoupleAvatarWidget({
    super.key,
    required this.cacheKey,
    required this.initials,
    this.avatarBase64,
    this.radius = 20,
    this.isBlueTheme = true,
    this.showLuminousFrame = false,
    this.accentColor,
    this.backgroundColor,
    this.fontSize,
  });

  final String cacheKey;
  final String initials;
  final String? avatarBase64;
  final double radius;
  final bool isBlueTheme;
  final bool showLuminousFrame;
  final Color? accentColor;
  final Color? backgroundColor;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final resolvedAccent = accentColor ??
        (isBlueTheme ? AppColors.primaryBlue : AppColors.primaryPink);
    final resolvedBg = backgroundColor ??
        (isBlueTheme
            ? AppColors.badgeBlueOf(context)
            : AppColors.badgePinkOf(context));
    final provider = ImageSyncCodec.cachedAvatarProvider(
      cacheKey: cacheKey,
      avatarBase64: avatarBase64,
    );

    final frameOption = showLuminousFrame
        ? findAvatarFrameById(AppThemeController.instance.avatarFrameId)
        : null;
    final hasGlow = showLuminousFrame &&
        frameOption != null &&
        frameOption.id != 'none';
    final frameColor = hasGlow ? frameOption.glowColor : resolvedAccent;

    final size = radius * 2;
    final avatarCore = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: resolvedBg,
        border: Border.all(
          color: hasGlow
              ? frameColor
              : resolvedAccent.withValues(alpha: 0.35),
          width: hasGlow ? 2.2 : 1.0,
        ),
        boxShadow: hasGlow
            ? [
                BoxShadow(
                  color: frameColor.withValues(alpha: 0.48),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: ClipOval(
        child: provider != null
            ? Image(
                image: provider,
                width: size,
                height: size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => _buildInitials(resolvedAccent),
              )
            : _buildInitials(resolvedAccent),
      ),
    );

    return avatarCore;
  }

  Widget _buildInitials(Color resolvedAccent) {
    final trimmed = initials.trim();
    final display = trimmed.isEmpty ? 'OS' : trimmed;
    return Center(
      child: Text(
        display,
        style: TextStyle(
          color: resolvedAccent,
          fontWeight: FontWeight.w800,
          fontSize: fontSize ?? (radius * 0.62).clamp(10.0, 20.0),
        ),
      ),
    );
  }
}
