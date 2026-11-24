import 'package:flutter/material.dart';

import '../../../../core/models/couple_preview_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/our_space_glass_card.dart';
import '../../data/models/partner_guide_model.dart';

/// Cartão modular do Guia do Parceiro para a Home (meia ou largura inteira).
class PartnerGuideHomeCard extends StatelessWidget {
  const PartnerGuideHomeCard({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    final exp = controller.coupleExperienceController;
    return ListenableBuilder(
      listenable: exp,
      builder: (context, _) {
        final viewerUid = controller.activeViewer.uid;
        final partner = controller.companionViewer;
        final partnerGuide = exp.visiblePartnerGuideFor(
          viewerUid: viewerUid,
          partnerUid: partner.uid,
        );
        final hiddenByPrivacy = exp.isPartnerGuideHiddenByPrivacy(
          viewerUid: viewerUid,
          partnerUid: partner.uid,
        );

        String subtitle;
        if (hiddenByPrivacy) {
          subtitle = '${partner.displayName} manteve privado';
        } else if (partnerGuide != null && partnerGuide.populatedEntries.isNotEmpty) {
          final first = partnerGuide.populatedEntries.first;
          subtitle = '${first.key}: ${first.value}';
        } else {
          subtitle = 'Tamanhos, gostos e café';
        }

        return OurSpaceGlassCard(
          key: const ValueKey('home_card_partner_guide'),
          padding: const EdgeInsets.all(14),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PartnerGuideScreen(controller: controller),
              ),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.softBlueOf(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.favorite_border_rounded,
                      color: AppColors.primaryBlue,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Guia do Parceiro',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                partner.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(context),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Tela completa do Guia do Parceiro com separação estrita entre:
/// 1) Meu Guia Compartilhável (editável apenas por mim, com toggle de compartilhamento)
/// 2) Minhas Anotações Privadas (armazenadas separadamente, nunca visíveis ao parceiro)
/// 3) Guia do Parceiro (somente leitura, respeitando permissão de compartilhamento)
class PartnerGuideScreen extends StatefulWidget {
  const PartnerGuideScreen({
    super.key,
    required this.controller,
  });

  final CoupleWorkspaceController controller;

  @override
  State<PartnerGuideScreen> createState() => _PartnerGuideScreenState();
}

class _PartnerGuideScreenState extends State<PartnerGuideScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TextEditingController _shirtCtrl;
  late final TextEditingController _pantsCtrl;
  late final TextEditingController _shoeCtrl;
  late final TextEditingController _foodCtrl;
  late final TextEditingController _drinkCtrl;
  late final TextEditingController _coffeeCtrl;
  late final TextEditingController _prefsCtrl;
  late final TextEditingController _allergiesCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _privateNotesCtrl;

  bool _isSharedWithPartner = true;
  bool _savingShared = false;
  bool _savingPrivate = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final exp = widget.controller.coupleExperienceController;
    final viewerUid = widget.controller.activeViewer.uid;
    final myGuide = exp.mySharedGuideFor(viewerUid);
    final myPrivate = exp.myPrivateNotesFor(viewerUid);

    _shirtCtrl = TextEditingController(text: myGuide.shirtSize);
    _pantsCtrl = TextEditingController(text: myGuide.pantsSize);
    _shoeCtrl = TextEditingController(text: myGuide.shoeSize);
    _foodCtrl = TextEditingController(text: myGuide.favoriteFood);
    _drinkCtrl = TextEditingController(text: myGuide.favoriteDrink);
    _coffeeCtrl = TextEditingController(text: myGuide.favoriteCoffee);
    _prefsCtrl = TextEditingController(text: myGuide.preferences);
    _allergiesCtrl = TextEditingController(text: myGuide.allergies);
    _notesCtrl = TextEditingController(text: myGuide.importantNotes);
    _privateNotesCtrl = TextEditingController(text: myPrivate.privateNotes);
    _isSharedWithPartner = myGuide.isSharedWithPartner;
  }

  @override
  void dispose() {
    _tabController.dispose();
    _shirtCtrl.dispose();
    _pantsCtrl.dispose();
    _shoeCtrl.dispose();
    _foodCtrl.dispose();
    _drinkCtrl.dispose();
    _coffeeCtrl.dispose();
    _prefsCtrl.dispose();
    _allergiesCtrl.dispose();
    _notesCtrl.dispose();
    _privateNotesCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveSharedGuide() async {
    setState(() => _savingShared = true);
    try {
      final viewerUid = widget.controller.activeViewer.uid;
      final model = PartnerSharedGuideModel(
        ownerUid: viewerUid,
        shirtSize: _shirtCtrl.text,
        pantsSize: _pantsCtrl.text,
        shoeSize: _shoeCtrl.text,
        favoriteFood: _foodCtrl.text,
        favoriteDrink: _drinkCtrl.text,
        favoriteCoffee: _coffeeCtrl.text,
        preferences: _prefsCtrl.text,
        allergies: _allergiesCtrl.text,
        importantNotes: _notesCtrl.text,
        isSharedWithPartner: _isSharedWithPartner,
        updatedAt: DateTime.now(),
      );
      await widget.controller.coupleExperienceController.saveMySharedGuide(
        actorUid: viewerUid,
        guide: model,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Seu Guia foi salvo com sucesso.')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingShared = false);
    }
  }

  Future<void> _savePrivateNotes() async {
    setState(() => _savingPrivate = true);
    try {
      final viewerUid = widget.controller.activeViewer.uid;
      await widget.controller.coupleExperienceController.saveMyPrivateNotes(
        actorUid: viewerUid,
        privateNotes: _privateNotesCtrl.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Anotações privadas salvas (visíveis só para você).'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingPrivate = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final partner = widget.controller.companionViewer;
    final exp = widget.controller.coupleExperienceController;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Guia do Parceiro'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primaryPink,
          labelColor: AppColors.textPrimaryOf(context),
          unselectedLabelColor: AppColors.textSecondaryOf(context),
          tabs: [
            const Tab(text: 'Meu Guia'),
            Tab(text: 'Sobre ${partner.displayName}'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildMyGuideTab(context),
          ListenableBuilder(
            listenable: exp,
            builder: (ctx, _) => _buildPartnerReadOnlyTab(ctx),
          ),
        ],
      ),
    );
  }

  Widget _buildMyGuideTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        OurSpaceGlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.people_alt_rounded,
                    color: AppColors.primaryBlue,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Informações compartilhadas',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Compartilhar com meu par',
                          style: TextStyle(
                            color: AppColors.textPrimaryOf(context),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isSharedWithPartner
                              ? 'Seu par pode consultar estes dados'
                              : 'Oculto para o seu par no momento',
                          style: TextStyle(
                            color: AppColors.textSecondaryOf(context),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    key: const ValueKey('partner_guide_share_switch'),
                    value: _isSharedWithPartner,
                    activeThumbColor: AppColors.primaryPink,
                    onChanged: (v) => setState(() => _isSharedWithPartner = v),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _guideField(
                key: const ValueKey('guide_shirt_field'),
                controller: _shirtCtrl,
                label: 'Tamanho de camiseta',
                hint: 'Ex.: M ou G',
              ),
              _guideField(
                controller: _pantsCtrl,
                label: 'Tamanho de calça',
                hint: 'Ex.: 40',
              ),
              _guideField(
                controller: _shoeCtrl,
                label: 'Número de calçado',
                hint: 'Ex.: 38',
              ),
              _guideField(
                key: const ValueKey('guide_food_field'),
                controller: _foodCtrl,
                label: 'Comida favorita',
                hint: 'Ex.: Massa ao molho branco, sushi',
              ),
              _guideField(
                controller: _drinkCtrl,
                label: 'Bebida favorita',
                hint: 'Ex.: Suco de maracujá, vinho tinto',
              ),
              _guideField(
                key: const ValueKey('guide_coffee_field'),
                controller: _coffeeCtrl,
                label: 'Café favorito',
                hint: 'Ex.: Cappuccino sem açúcar',
              ),
              _guideField(
                controller: _prefsCtrl,
                label: 'Preferências',
                hint: 'Cores, flores, estilos de passeio...',
                maxLines: 2,
              ),
              _guideField(
                controller: _allergiesCtrl,
                label: 'Alergias ou restrições',
                hint: 'Ex.: Lactose, amendoim',
              ),
              _guideField(
                controller: _notesCtrl,
                label: 'Observações importantes',
                hint: 'Qualquer detalhe útil para o dia a dia',
                maxLines: 3,
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('save_shared_guide_btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _savingShared ? null : _saveSharedGuide,
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: Text(
                    _savingShared ? 'Salvando...' : 'Salvar Meu Guia',
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Seção fisicamente e visualmente separada: Notas Privadas
        OurSpaceGlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    color: AppColors.warningAmber,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Anotações Privadas (só você vê)',
                      style: TextStyle(
                        color: AppColors.textPrimaryOf(context),
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Salvas separadamente das informações compartilhadas. Nunca ficam visíveis para o seu par.',
                style: TextStyle(
                  color: AppColors.textSecondaryOf(context),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('guide_private_notes_field'),
                controller: _privateNotesCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Ideias secretas ou lembretes pessoais',
                  hintText: 'Ex.: Ideias de surpresa de aniversário...',
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const ValueKey('save_private_guide_notes_btn'),
                  onPressed: _savingPrivate ? null : _savePrivateNotes,
                  icon: const Icon(Icons.lock_rounded, size: 17),
                  label: Text(
                    _savingPrivate
                        ? 'Salvando...'
                        : 'Salvar Anotações Privadas',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPartnerReadOnlyTab(BuildContext context) {
    final exp = widget.controller.coupleExperienceController;
    final viewerUid = widget.controller.activeViewer.uid;
    final partner = widget.controller.companionViewer;
    final partnerGuide = exp.visiblePartnerGuideFor(
      viewerUid: viewerUid,
      partnerUid: partner.uid,
    );
    final hiddenByPrivacy = exp.isPartnerGuideHiddenByPrivacy(
      viewerUid: viewerUid,
      partnerUid: partner.uid,
    );

    if (hiddenByPrivacy) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: OurSpaceGlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.visibility_off_rounded,
                  size: 38,
                  color: AppColors.primaryPink,
                ),
                const SizedBox(height: 10),
                Text(
                  '${partner.displayName} manteve o guia privado',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Quando ${partner.displayName} ativar o compartilhamento, as preferências aparecerão aqui.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (partnerGuide == null || partnerGuide.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: OurSpaceGlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.favorite_outline_rounded,
                  size: 38,
                  color: AppColors.primaryBlue,
                ),
                const SizedBox(height: 10),
                Text(
                  '${partner.displayName} ainda não preencheu o guia',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Assim que ${partner.displayName} salvar tamanhos, café favorito ou preferências, tudo aparecerá sincronizado aqui.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(context),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final entries = partnerGuide.populatedEntries;
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, index) {
        final entry = entries[index];
        return OurSpaceGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.key,
                style: TextStyle(
                  color: AppColors.textSecondaryOf(ctx),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                entry.value,
                style: TextStyle(
                  color: AppColors.textPrimaryOf(ctx),
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _guideField({
    Key? key,
    required TextEditingController controller,
    required String label,
    required String hint,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        key: key,
        controller: controller,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
        ),
      ),
    );
  }
}
