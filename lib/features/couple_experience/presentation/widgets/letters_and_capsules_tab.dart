import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/image_sync_codec.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../../our_ai/data/services/our_ai_attachment_native_channel.dart';
import '../../data/models/open_when_letter_model.dart';
import '../../data/models/sync_level_model.dart';
import '../../data/models/special_date_model.dart';
import '../../data/models/time_capsule_model.dart';

/// Aba integrada de **Cartinhas "Abra Quando..."** e **Cápsula do Tempo do Casal**
/// dentro do módulo Experiências & Atividades.
class LettersAndCapsulesTab extends StatefulWidget {
  const LettersAndCapsulesTab({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  State<LettersAndCapsulesTab> createState() => _LettersAndCapsulesTabState();
}

class _LettersAndCapsulesTabState extends State<LettersAndCapsulesTab> {
  int _sectionIndex = 0; // 0 = Cartinhas, 1 = Cápsula do Tempo

  @override
  Widget build(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;
    final viewerUid = widget.controller.activeViewer.uid;

    return ListenableBuilder(
      listenable: exp,
      builder: (context, _) {
        final letters = exp.openWhenLettersFor(viewerUid);
        final capsules = exp.timeCapsules;
        final unreadLettersCount =
            exp.receivedUnopenedLettersFor(viewerUid).length;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    key: const ValueKey('letters_section_chip'),
                    label: Text(
                      unreadLettersCount > 0
                          ? '💌 Cartinhas ($unreadLettersCount)'
                          : '💌 Cartinhas',
                      overflow: TextOverflow.ellipsis,
                    ),
                    selected: _sectionIndex == 0,
                    onSelected: (_) => setState(() => _sectionIndex = 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    key: const ValueKey('capsules_section_chip'),
                    label: Text(
                      '⏳ Cápsula (${capsules.length})',
                      overflow: TextOverflow.ellipsis,
                    ),
                    selected: _sectionIndex == 1,
                    onSelected: (_) => setState(() => _sectionIndex = 1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_sectionIndex == 0)
              _buildLettersSection(context, letters, viewerUid)
            else
              _buildCapsulesSection(context, capsules, viewerUid),
          ],
        );
      },
    );
  }

  Widget _buildLettersSection(
    BuildContext context,
    List<OpenWhenLetterModel> letters,
    String viewerUid,
  ) {
    final partner = widget.controller.companionViewer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const ValueKey('create_open_when_letter_btn'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryPink,
            foregroundColor: Colors.white,
          ),
          onPressed: () => showOpenWhenLetterFormDialog(
            context: context,
            controller: widget.controller,
          ),
          icon: const Icon(Icons.mail_outline_rounded, size: 18),
          label: Text('Escrever cartinha para ${partner.displayName}'),
        ),
        const SizedBox(height: 12),
        if (letters.isEmpty)
          OurSpaceGlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Icon(
                  Icons.mark_email_unread_outlined,
                  size: 40,
                  color: AppColors.primaryPink,
                ),
                const SizedBox(height: 10),
                Text(
                  'Nenhuma cartinha criada ainda',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Deixe cartas especiais com gatilhos emocionais para seu par abrir quando precisar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          )
        else
          for (final letter in letters) ...[
            _OpenWhenLetterCard(
              controller: widget.controller,
              letter: letter,
              viewerUid: viewerUid,
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _buildCapsulesSection(
    BuildContext context,
    List<TimeCapsuleModel> capsules,
    String viewerUid,
  ) {
    final now = widget.controller.currentLocalTime;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const ValueKey('create_time_capsule_btn'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryBlue,
            foregroundColor: Colors.white,
          ),
          onPressed: () => showTimeCapsuleFormDialog(
            context: context,
            controller: widget.controller,
          ),
          icon: const Icon(Icons.hourglass_bottom_rounded, size: 18),
          label: const Text('Criar Cápsula do Tempo'),
        ),
        const SizedBox(height: 12),
        if (capsules.isEmpty)
          OurSpaceGlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Icon(
                  Icons.hourglass_empty_rounded,
                  size: 40,
                  color: AppColors.primaryBlue,
                ),
                const SizedBox(height: 10),
                Text(
                  'Nenhuma Cápsula do Tempo criada',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Guarde textos e fotos com uma data futura (ex.: aniversário de 1 ano) para destrancarem juntos.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          )
        else
          for (final capsule in capsules) ...[
            _TimeCapsuleCard(
              controller: widget.controller,
              capsule: capsule,
              now: now,
              viewerUid: viewerUid,
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _OpenWhenLetterCard extends StatelessWidget {
  const _OpenWhenLetterCard({
    required this.controller,
    required this.letter,
    required this.viewerUid,
  });

  final CoupleWorkspaceController controller;
  final OpenWhenLetterModel letter;
  final String viewerUid;

  @override
  Widget build(BuildContext context) {
    final exp = controller.coupleExperienceController;
    final isSender = letter.senderUid == viewerUid;
    final canOpen = !isSender || letter.recipientUid == viewerUid;

    return OurSpaceGlassCard(
      key: ValueKey('open_when_letter_card_${letter.id}'),
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: letter.isOpened
                      ? AppColors.badgeBlueOf(context)
                      : AppColors.badgePinkOf(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  letter.trigger.emoji,
                  style: const TextStyle(fontSize: 19),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      letter.displayTitle,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isSender
                          ? (letter.isOpened
                              ? 'Enviada por você • Aberta!'
                              : 'Enviada por você • Envelope fechado')
                          : 'De ${letter.senderName} • ${letter.isOpened ? 'Aberta' : 'Envelope fechado'}',
                      style: TextStyle(
                        color: letter.isOpened
                            ? AppColors.primaryBlue
                            : AppColors.primaryPink,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (findCoupleStampById(letter.stampId) case final stamp?) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.badgePinkOf(context),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${stamp.emoji} ${stamp.label}',
                          style: TextStyle(
                            color: AppColors.accentPinkOf(context),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isSender)
                IconButton(
                  key: ValueKey('delete_letter_${letter.id}'),
                  tooltip: 'Excluir cartinha',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => exp.deleteOpenWhenLetter(
                    letterId: letter.id,
                    actorUid: viewerUid,
                  ),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: AppColors.alertCoral,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (!letter.isOpened)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (canOpen)
                  FilledButton.icon(
                    key: ValueKey('open_letter_btn_${letter.id}'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryPink,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () async {
                      final opened = await exp.openOpenWhenLetter(
                        letterId: letter.id,
                        actorUid: viewerUid,
                      );
                      if (context.mounted) {
                        await _showOpenedLetterDialog(context, opened);
                      }
                    },
                    icon: const Icon(Icons.drafts_outlined, size: 17),
                    label: const Text('Abrir Carta'),
                  )
                else
                  Text(
                    'Aguardando seu par abrir este envelope 💌',
                    style: TextStyle(
                      color: AppColors.textSecondaryOf(context),
                      fontSize: 12,
                    ),
                  ),
              ],
            )
          else ...[
            Text(
              letter.message,
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 13.5,
                height: 1.4,
              ),
            ),
            if (letter.hasSyncedPhoto) ...[
              const SizedBox(height: 10),
              _SyncedPhotoPreview(
                cacheKey: 'letter_${letter.id}',
                photoBase64: letter.photoBase64!,
              ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _showOpenedLetterDialog(
    BuildContext context,
    OpenWhenLetterModel opened,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${opened.trigger.emoji} ${opened.displayTitle}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'De ${opened.senderName}:',
                style: TextStyle(
                  color: AppColors.primaryPink,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                opened.message,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(ctx),
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
              if (opened.hasSyncedPhoto) ...[
                const SizedBox(height: 12),
                _SyncedPhotoPreview(
                  cacheKey: 'letter_${opened.id}',
                  photoBase64: opened.photoBase64!,
                ),
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Guardar com carinho'),
          ),
        ],
      ),
    );
  }
}

class _TimeCapsuleCard extends StatelessWidget {
  const _TimeCapsuleCard({
    required this.controller,
    required this.capsule,
    required this.now,
    required this.viewerUid,
  });

  final CoupleWorkspaceController controller;
  final TimeCapsuleModel capsule;
  final DateTime now;
  final String viewerUid;

  @override
  Widget build(BuildContext context) {
    final exp = controller.coupleExperienceController;
    final ready = capsule.isReadyToUnlock(now: now);
    final sealed = capsule.isSealed(now: now);
    final daysRemaining = capsule.daysUntilUnlock(now: now);
    final unlockCivil = capsule.unlockCivilDate;

    return OurSpaceGlassCard(
      key: ValueKey('time_capsule_card_${capsule.id}'),
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: sealed
                      ? AppColors.badgeBlueOf(context)
                      : AppColors.badgePinkOf(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  sealed ? Icons.lock_clock_rounded : Icons.lock_open_rounded,
                  color: sealed ? AppColors.primaryBlue : AppColors.primaryPink,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      capsule.title,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${capsule.isJoint ? 'Cápsula do casal' : 'Por ${capsule.authorName}'} • Abertura: ${unlockCivil != null ? CivilDateUtils.formatBr(unlockCivil) : capsule.unlockDateIso}',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(context),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: ValueKey('delete_capsule_${capsule.id}'),
                tooltip: 'Excluir cápsula',
                visualDensity: VisualDensity.compact,
                onPressed: () => exp.deleteTimeCapsule(
                  capsuleId: capsule.id,
                  actorUid: viewerUid,
                ),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: AppColors.alertCoral,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!ready)
            Container(
              key: ValueKey('capsule_sealed_badge_${capsule.id}'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.elevatedSurfaceOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderOf(context)),
              ),
              child: Text(
                daysRemaining == 1
                    ? '🔒 Cápsula selada — falta 1 dia para abrir!'
                    : '🔒 Cápsula selada — faltam $daysRemaining dias para abrir.',
                style: TextStyle(
                  color: AppColors.primaryBlue,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else if (!capsule.isUnlocked)
            FilledButton.icon(
              key: ValueKey('unlock_capsule_btn_${capsule.id}'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryPink,
                foregroundColor: Colors.white,
              ),
              onPressed: () => exp.unlockTimeCapsule(
                capsuleId: capsule.id,
                actorUid: viewerUid,
                now: now,
              ),
              icon: const Icon(Icons.lock_open_rounded, size: 17),
              label: const Text('Destrancar Cápsula do Tempo'),
            )
          else ...[
            Text(
              capsule.message,
              key: ValueKey('capsule_unlocked_message_${capsule.id}'),
              style: TextStyle(
                color: AppColors.textPrimaryOf(context),
                fontSize: 13.5,
                height: 1.4,
              ),
            ),
            if (capsule.hasSyncedPhoto) ...[
              const SizedBox(height: 10),
              _SyncedPhotoPreview(
                cacheKey: 'capsule_${capsule.id}',
                photoBase64: capsule.photoBase64!,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SyncedPhotoPreview extends StatelessWidget {
  const _SyncedPhotoPreview({
    required this.cacheKey,
    required this.photoBase64,
  });

  final String cacheKey;
  final String photoBase64;

  @override
  Widget build(BuildContext context) {
    final bytes = ImageSyncCodec.decodePhotoCached(
      cacheKey: cacheKey,
      photoBase64: photoBase64,
    );
    if (bytes == null) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.memory(
        bytes,
        height: 155,
        width: double.infinity,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      ),
    );
  }
}

Future<void> showOpenWhenLetterFormDialog({
  required BuildContext context,
  required CoupleWorkspaceController controller,
}) async {
  OpenWhenTrigger selectedTrigger = OpenWhenTrigger.hardDay;
  final customTitleCtrl = TextEditingController();
  final msgCtrl = TextEditingController();
  String? photoBase64;
  String? selectedStampId;
  bool compressing = false;
  final nativeChannel = OurAiAttachmentNativeChannel();

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: const Text('Nova cartinha "Abra Quando..."'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<OpenWhenTrigger>(
                    key: const ValueKey('letter_trigger_dropdown'),
                    initialValue: selectedTrigger,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Gatilho'),
                    items: OpenWhenTrigger.values
                        .map(
                          (t) => DropdownMenuItem(
                            value: t,
                            child: Text(
                              '${t.emoji} ${t.label}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedTrigger = v);
                    },
                  ),
                  if (selectedTrigger == OpenWhenTrigger.custom) ...[
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('letter_custom_title_field'),
                      controller: customTitleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Título do gatilho personalizado',
                        hintText: 'Ex.: Abra antes da nossa viagem',
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('letter_message_field'),
                    controller: msgCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Sua mensagem',
                      hintText: 'Escreva algo do coração...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: compressing
                        ? null
                        : () async {
                            try {
                              final picked =
                                  await nativeChannel.pickAttachmentFile(
                                source: OurAiAttachmentPickerSource.gallery,
                                storageSubdir: 'open_when_letters',
                              );
                              if (picked == null) return;
                              setDialogState(() => compressing = true);
                              final res =
                                  await ImageSyncCodec.compressFileForFirestore(
                                picked.filePath,
                                nativeChannel: nativeChannel,
                              );
                              setDialogState(() {
                                compressing = false;
                                photoBase64 = res.base64Data;
                              });
                            } catch (_) {
                              setDialogState(() => compressing = false);
                            }
                          },
                    icon: const Icon(Icons.photo_library_outlined, size: 17),
                    label: Text(
                      compressing
                          ? 'Comprimindo foto...'
                          : (photoBase64 != null
                              ? 'Foto anexada (trocar)'
                              : 'Anexar foto opcional'),
                    ),
                  ),
                  if (controller.coupleExperienceController.syncLevel.hasStamps) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Selo exclusivo (Nível 3+)',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(ctx),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: kCoupleStamps.map((stamp) {
                        final selected = selectedStampId == stamp.id;
                        return ChoiceChip(
                          label: Text(
                            '${stamp.emoji} ${stamp.label}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          selected: selected,
                          onSelected: (v) => setDialogState(() {
                            selectedStampId = v ? stamp.id : null;
                          }),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                key: const ValueKey('save_open_when_letter_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryPink,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  if (msgCtrl.text.trim().isEmpty) return;
                  if (selectedTrigger == OpenWhenTrigger.custom &&
                      customTitleCtrl.text.trim().isEmpty) {
                    return;
                  }
                  await controller.coupleExperienceController
                      .saveOpenWhenLetter(
                    trigger: selectedTrigger,
                    customTitle: customTitleCtrl.text.trim(),
                    message: msgCtrl.text.trim(),
                    photoBase64: photoBase64,
                    stampId: selectedStampId,
                    senderUid: controller.activeViewer.uid,
                    senderName: controller.activeViewer.displayName,
                    recipientUid: controller.companionViewer.uid,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                child: const Text('Selar envelope'),
              ),
            ],
          );
        },
      );
    },
  );

  customTitleCtrl.dispose();
  msgCtrl.dispose();
}

Future<void> showTimeCapsuleFormDialog({
  required BuildContext context,
  required CoupleWorkspaceController controller,
}) async {
  final now = controller.currentLocalTime;
  final titleCtrl = TextEditingController();
  final msgCtrl = TextEditingController();
  DateTime unlockDate = DateTime(now.year + 1, now.month, now.day);
  bool isJoint = true;
  String? photoBase64;
  String? selectedStampId;
  bool compressing = false;
  final nativeChannel = OurAiAttachmentNativeChannel();

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: const Text('Nova Cápsula do Tempo'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('capsule_title_field'),
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Título da cápsula',
                      hintText: 'Ex.: Nosso 1º ano juntos',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('capsule_message_field'),
                    controller: msgCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Mensagem para o futuro',
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.lock_clock_rounded,
                      color: AppColors.primaryBlue,
                    ),
                    title: Text(CivilDateUtils.formatBr(unlockDate)),
                    subtitle: const Text('Data de abertura da cápsula'),
                    onTap: () async {
                      final tomorrow = DateTime(now.year, now.month, now.day)
                          .add(const Duration(days: 1));
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate:
                            unlockDate.isBefore(tomorrow) ? tomorrow : unlockDate,
                        firstDate: tomorrow,
                        lastDate: DateTime(2100, 12, 31),
                      );
                      if (picked != null) {
                        setDialogState(() {
                          unlockDate =
                              DateTime(picked.year, picked.month, picked.day);
                        });
                      }
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Cápsula conjunta do casal'),
                    value: isJoint,
                    onChanged: (v) => setDialogState(() => isJoint = v),
                  ),
                  OutlinedButton.icon(
                    onPressed: compressing
                        ? null
                        : () async {
                            try {
                              final picked =
                                  await nativeChannel.pickAttachmentFile(
                                source: OurAiAttachmentPickerSource.gallery,
                                storageSubdir: 'time_capsules',
                              );
                              if (picked == null) return;
                              setDialogState(() => compressing = true);
                              final res =
                                  await ImageSyncCodec.compressFileForFirestore(
                                picked.filePath,
                                nativeChannel: nativeChannel,
                              );
                              setDialogState(() {
                                compressing = false;
                                photoBase64 = res.base64Data;
                              });
                            } catch (_) {
                              setDialogState(() => compressing = false);
                            }
                          },
                    icon: const Icon(Icons.photo_library_outlined, size: 17),
                    label: Text(
                      compressing
                          ? 'Comprimindo foto...'
                          : (photoBase64 != null
                              ? 'Foto anexada (trocar)'
                              : 'Anexar foto opcional'),
                    ),
                  ),
                  if (controller.coupleExperienceController.syncLevel.hasStamps) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Selo exclusivo (Nível 3+)',
                      style: TextStyle(
                        color: AppColors.textSecondaryOf(ctx),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: kCoupleStamps.map((stamp) {
                        final selected = selectedStampId == stamp.id;
                        return ChoiceChip(
                          label: Text(
                            '${stamp.emoji} ${stamp.label}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          selected: selected,
                          onSelected: (v) => setDialogState(() {
                            selectedStampId = v ? stamp.id : null;
                          }),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                key: const ValueKey('save_time_capsule_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  if (titleCtrl.text.trim().isEmpty ||
                      msgCtrl.text.trim().isEmpty) {
                    return;
                  }
                  await controller.coupleExperienceController.saveTimeCapsule(
                    title: titleCtrl.text.trim(),
                    message: msgCtrl.text.trim(),
                    photoBase64: photoBase64,
                    isJoint: isJoint,
                    unlockDate: unlockDate,
                    authorUid: controller.activeViewer.uid,
                    authorName: controller.activeViewer.displayName,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                child: const Text('Selar Cápsula'),
              ),
            ],
          );
        },
      );
    },
  );

  titleCtrl.dispose();
  msgCtrl.dispose();
}
