import 'package:flutter/material.dart';
import '../models/visibility_scope.dart';
import '../theme/app_colors.dart';

/// Selo delicado em tons pastéis que identifica o nível de visibilidade
/// ('shared', 'individual_transparent' ou 'private').
class ScopeBadge extends StatelessWidget {
  const ScopeBadge({
    super.key,
    required this.scope,
    this.compact = false,
  });

  final VisibilityScope scope;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color bgColor, Color accentColor) = switch (scope) {
      VisibilityScope.shared => (
          Icons.favorite_rounded,
          AppColors.badgePinkOf(context),
          AppColors.primaryPink,
        ),
      VisibilityScope.individualTransparent => (
          Icons.visibility_outlined,
          AppColors.badgeBlueOf(context),
          AppColors.primaryBlue,
        ),
      VisibilityScope.privateScope => (
          Icons.lock_outline_rounded,
          AppColors.isDark(context)
              ? AppColors.darkElevatedSurface
              : const Color(0xFFF5EBF7),
          AppColors.textPrimaryOf(context),
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: accentColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              scope.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
