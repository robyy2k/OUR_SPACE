import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/couple_house_model.dart';
import 'couple_house_2d_stage.dart';

/// Abre o criador/editor do bonequinho chibi em pixel art do usuário logado.
Future<void> showCoupleAvatarEditorSheet(
  BuildContext context, {
  required CoupleWorkspaceController controller,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surfaceOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => CoupleAvatarEditorSheet(controller: controller),
  );
}

class CoupleAvatarEditorSheet extends StatefulWidget {
  const CoupleAvatarEditorSheet({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  State<CoupleAvatarEditorSheet> createState() =>
      _CoupleAvatarEditorSheetState();
}

class _CoupleAvatarEditorSheetState extends State<CoupleAvatarEditorSheet> {
  late CharacterConfig _config;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final viewer = widget.controller.activeViewer;
    _config = viewer.characterConfig ??
        CharacterConfig(outfitColorIndex: viewer.isBlueTheme ? 0 : 1);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.controller.updateMyCharacterConfig(_config);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary = AppColors.textPrimaryOf(context);
    final accentBlue = AppColors.accentBlueOf(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Meu Bonequinho Pixel Art',
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Prévia ampliada em pixel art nítido
              Center(
                child: Container(
                  key: const ValueKey('character_editor_preview'),
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    color: AppColors.elevatedSurfaceOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.borderOf(context)),
                  ),
                  child: CustomPaint(
                    painter: _ChibiPreviewPainter(config: _config),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              _SectionLabel('Tom de Pele'),
              Wrap(
                spacing: 8,
                children: [
                  for (var i = 0; i < CharacterConfig.skinTones.length; i++)
                    _ColorDot(
                      color: CharacterConfig.skinTones[i],
                      selected: _config.skinToneIndex == i,
                      onTap: () => setState(
                        () => _config = _config.copyWith(skinToneIndex: i),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              _SectionLabel('Estilo de Cabelo'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < CharacterConfig.hairStyles.length; i++)
                    ChoiceChip(
                      label: Text(
                        CharacterConfig.hairStyles[i],
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      selected: _config.hairStyleIndex == i,
                      onSelected: (_) => setState(
                        () => _config = _config.copyWith(hairStyleIndex: i),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              _SectionLabel('Cor do Cabelo'),
              Wrap(
                spacing: 8,
                children: [
                  for (var i = 0; i < CharacterConfig.hairColors.length; i++)
                    _ColorDot(
                      color: CharacterConfig.hairColors[i],
                      selected: _config.hairColorIndex == i,
                      onTap: () => setState(
                        () => _config = _config.copyWith(hairColorIndex: i),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              _SectionLabel('Roupa'),
              Wrap(
                spacing: 6,
                children: [
                  for (var i = 0; i < CharacterConfig.outfitStyles.length; i++)
                    ChoiceChip(
                      label: Text(
                        CharacterConfig.outfitStyles[i],
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      selected: _config.outfitStyleIndex == i,
                      onSelected: (_) => setState(
                        () => _config = _config.copyWith(outfitStyleIndex: i),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              _SectionLabel('Cor da Roupa'),
              Wrap(
                spacing: 8,
                children: [
                  for (var i = 0; i < CharacterConfig.outfitColors.length; i++)
                    _ColorDot(
                      color: CharacterConfig.outfitColors[i],
                      selected: _config.outfitColorIndex == i,
                      onTap: () => setState(
                        () => _config = _config.copyWith(outfitColorIndex: i),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              _SectionLabel('Acessório'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < CharacterConfig.accessories.length; i++)
                    ChoiceChip(
                      label: Text(
                        CharacterConfig.accessories[i],
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      selected: _config.accessoryIndex == i,
                      onSelected: (_) => setState(
                        () => _config = _config.copyWith(accessoryIndex: i),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),

              FilledButton.icon(
                key: const ValueKey('save_character_config_btn'),
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: accentBlue,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.check_rounded),
                label: Text(_saving ? 'Salvando...' : 'Salvar Bonequinho'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          color: AppColors.textPrimaryOf(context),
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? AppColors.accentBlueOf(context)
                : Colors.white.withValues(alpha: 0.4),
            width: selected ? 3 : 1.5,
          ),
        ),
      ),
    );
  }
}

class _ChibiPreviewPainter extends CustomPainter {
  _ChibiPreviewPainter({required this.config});
  final CharacterConfig config;

  @override
  void paint(Canvas canvas, Size size) {
    PixelChibiPainter.drawChibi(
      canvas,
      center: Offset(size.width * 0.5, size.height * 0.62),
      config: config,
      pixelSize: 6.2,
    );
  }

  @override
  bool shouldRepaint(covariant _ChibiPreviewPainter oldDelegate) =>
      oldDelegate.config != config;
}
