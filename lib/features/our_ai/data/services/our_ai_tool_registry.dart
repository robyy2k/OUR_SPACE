import '../models/our_ai_message_model.dart';
import '../models/our_ai_tool_definition.dart';

/// Registro central das ferramentas autorizadas da OUR AI (leitura e escrita).
///
/// Todas as definições possuem JSON Schema compatível com Function Calling no
/// Gateway Cloudflare Workers (`POST /v1/our-ai/respond`).
class OurAiToolRegistry {
  OurAiToolRegistry._();

  static final List<OurAiToolDefinition> allTools = List.unmodifiable([
    // =========================================================================
    // READ TOOLS — INÍCIO
    // =========================================================================
    const OurAiToolDefinition(
      name: 'read_home_routine_summary',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.home,
      description:
          'Consulta o resumo da rotina atual do casal: status ao vivo de cada integrante, próximo encontro com contagem regressiva e situação geral de compromissos e tarefas.',
      parametersSchema: {
        'type': 'object',
        'properties': {},
        'additionalProperties': false,
      },
    ),

    // =========================================================================
    // READ TOOLS — FINANÇAS
    // =========================================================================
    const OurAiToolDefinition(
      name: 'read_finance_balances',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.finance,
      description:
          'Consulta saldo compartilhado do casal e saldo individual autorizado.',
      parametersSchema: {
        'type': 'object',
        'properties': {},
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_finance_monthly_report',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.finance,
      description:
          'Consulta relatório financeiro mensal: receitas, despesas, resultado líquido e comparação com o mês anterior.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'monthKey': {'type': 'string', 'description': 'Mês no formato YYYY-MM'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_finance_transactions',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.finance,
      description:
          'Consulta histórico de receitas e despesas com filtros opcionais por tipo, categoria, mês e escopo.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'type': {
            'type': 'string',
            'enum': ['all', 'income', 'expense'],
          },
          'category': {'type': 'string'},
          'monthKey': {'type': 'string'},
          'limit': {'type': 'integer', 'minimum': 1, 'maximum': 30},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_finance_expenses_by_category',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.finance,
      description:
          'Consulta gastos por categoria no mês selecionado ou em uma categoria específica.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'monthKey': {'type': 'string'},
          'category': {'type': 'string'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_finance_budgets',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.finance,
      description:
          'Consulta orçamentos mensais, limites por categoria e alertas de consumo.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'monthKey': {'type': 'string'},
        },
        'additionalProperties': false,
      },
    ),

    // =========================================================================
    // READ TOOLS — METAS
    // =========================================================================
    const OurAiToolDefinition(
      name: 'read_goals_list',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.goals,
      description:
          'Lista metas individuais autorizadas e compartilhadas, com progresso e valores restantes.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'scopeFilter': {
            'type': 'string',
            'enum': ['all', 'shared', 'individual'],
          },
          'includeArchived': {'type': 'boolean'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_goal_progress',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.goals,
      description:
          'Consulta progresso detalhado, contribuições/retiradas e estimativa de conclusão de uma meta.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'goalId': {'type': 'string'},
          'goalQuery': {'type': 'string'},
        },
        'additionalProperties': false,
      },
    ),

    // =========================================================================
    // READ TOOLS — PLANEJAMENTO
    // =========================================================================
    const OurAiToolDefinition(
      name: 'read_planning_calendar',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.planning,
      description:
          'Consulta compromissos e eventos do calendário em uma data ou intervalo, além de tarefas e listas.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'startDateIso': {'type': 'string'},
          'endDateIso': {'type': 'string'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_planning_tasks',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.planning,
      description:
          'Consulta tarefas pendentes, atrasadas ou concluídas e listas personalizadas autorizadas.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'includeCompleted': {'type': 'boolean'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_couple_availability',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.planning,
      description:
          'Compara disponibilidade, dias livres e folgas em comum do casal em um período usando o ScheduleComparisonService.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'startDateIso': {'type': 'string'},
          'endDateIso': {'type': 'string'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_day_offs_and_shifts',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.planning,
      description:
          'Consulta folgas e escalas cadastradas dos integrantes para um mês ou integrante específico.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'monthKey': {'type': 'string'},
          'targetMember': {'type': 'string'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_encounter_history_and_evaluations',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.planning,
      description:
          'Consulta histórico de encontros e avaliações pós-encontro respeitando sigilo mútuo até ambos responderem.',
      parametersSchema: {
        'type': 'object',
        'properties': {},
        'additionalProperties': false,
      },
    ),

    // =========================================================================
    // WRITE TOOLS — FINANÇAS (SEMPRE EXIGEM CONFIRMAÇÃO)
    // =========================================================================
    const OurAiToolDefinition(
      name: 'create_finance_income',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.finance,
      requiresConfirmation: true,
      description: 'Prepara prévia de criação de uma nova receita.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'amount': {'type': 'number', 'exclusiveMinimum': 0},
          'categoryName': {'type': 'string'},
          'transactionDateIso': {'type': 'string'},
          'visibility': {
            'type': 'string',
            'enum': ['shared', 'individual_transparent', 'private'],
          },
          'incomeSource': {'type': 'string'},
          'notes': {'type': 'string'},
        },
        'required': ['title', 'amount'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'create_finance_expense',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.finance,
      requiresConfirmation: true,
      description:
          'Prepara prévia de criação de uma nova despesa com categoria, data, responsável e divisão.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'amount': {'type': 'number', 'exclusiveMinimum': 0},
          'categoryName': {'type': 'string'},
          'transactionDateIso': {'type': 'string'},
          'visibility': {
            'type': 'string',
            'enum': ['shared', 'individual_transparent', 'private'],
          },
          'splitMode': {
            'type': 'string',
            'enum': ['equal_50_50', 'single_responsible'],
          },
          'paymentMethod': {'type': 'string'},
          'notes': {'type': 'string'},
        },
        'required': ['title', 'amount'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'update_finance_transaction',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.finance,
      requiresConfirmation: true,
      description: 'Prepara prévia de edição de receita ou despesa existente.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'transactionId': {'type': 'string'},
          'newTitle': {'type': 'string'},
          'newAmount': {'type': 'number', 'exclusiveMinimum': 0},
          'newCategoryName': {'type': 'string'},
          'newTransactionDateIso': {'type': 'string'},
          'newNotes': {'type': 'string'},
        },
        'required': ['transactionId'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'delete_finance_transaction',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.finance,
      requiresConfirmation: true,
      isDestructive: true,
      description:
          'Prepara prévia com aviso destacado para exclusão definitiva de uma transação financeira.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'transactionId': {'type': 'string'},
        },
        'required': ['transactionId'],
        'additionalProperties': false,
      },
    ),

    // =========================================================================
    // WRITE TOOLS — METAS
    // =========================================================================
    const OurAiToolDefinition(
      name: 'create_goal',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.goals,
      requiresConfirmation: true,
      description: 'Prepara prévia de criação de uma nova meta financeira.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'targetAmount': {'type': 'number', 'exclusiveMinimum': 0},
          'initialSavedAmount': {'type': 'number', 'minimum': 0},
          'categoryName': {'type': 'string'},
          'endDateIso': {'type': 'string'},
          'isSharedType': {'type': 'boolean'},
          'visibility': {
            'type': 'string',
            'enum': ['shared', 'individual_transparent', 'private'],
          },
          'description': {'type': 'string'},
        },
        'required': ['title', 'targetAmount'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'update_goal',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.goals,
      requiresConfirmation: true,
      description: 'Prepara prévia de edição de uma meta existente.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'goalId': {'type': 'string'},
          'newTitle': {'type': 'string'},
          'newTargetAmount': {'type': 'number', 'exclusiveMinimum': 0},
          'newCategoryName': {'type': 'string'},
          'newEndDateIso': {'type': 'string'},
          'isArchived': {'type': 'boolean'},
        },
        'required': ['goalId'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'add_goal_contribution',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.goals,
      requiresConfirmation: true,
      description: 'Prepara prévia de aporte em uma meta existente.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'goalId': {'type': 'string'},
          'amount': {'type': 'number', 'exclusiveMinimum': 0},
          'description': {'type': 'string'},
          'operationDateIso': {'type': 'string'},
        },
        'required': ['goalId', 'amount'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'add_goal_withdrawal',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.goals,
      requiresConfirmation: true,
      description:
          'Prepara prévia de retirada de saldo de uma meta existente sem permitir saldo negativo.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'goalId': {'type': 'string'},
          'amount': {'type': 'number', 'exclusiveMinimum': 0},
          'description': {'type': 'string'},
          'operationDateIso': {'type': 'string'},
        },
        'required': ['goalId', 'amount'],
        'additionalProperties': false,
      },
    ),

    // =========================================================================
    // WRITE TOOLS — PLANEJAMENTO
    // =========================================================================
    const OurAiToolDefinition(
      name: 'create_planning_event',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description: 'Prepara prévia de criação de evento ou encontro no calendário.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'eventDateIso': {'type': 'string'},
          'startTimeMinutes': {'type': 'integer', 'minimum': 0, 'maximum': 1439},
          'endTimeMinutes': {'type': 'integer', 'minimum': 1, 'maximum': 1440},
          'category': {'type': 'string'},
          'location': {'type': 'string'},
          'description': {'type': 'string'},
          'visibility': {
            'type': 'string',
            'enum': ['shared', 'individual_transparent', 'private'],
          },
        },
        'required': ['title', 'eventDateIso', 'startTimeMinutes', 'endTimeMinutes'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'update_planning_event',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description: 'Prepara prévia de edição de um evento ou encontro existente.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'eventId': {'type': 'string'},
          'newTitle': {'type': 'string'},
          'newEventDateIso': {'type': 'string'},
          'newStartTimeMinutes': {'type': 'integer'},
          'newEndTimeMinutes': {'type': 'integer'},
          'newLocation': {'type': 'string'},
          'newCategory': {'type': 'string'},
        },
        'required': ['eventId'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'create_planning_task',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description: 'Prepara prévia de criação de tarefa para o casal ou integrante.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'dueDateIso': {'type': 'string'},
          'priority': {
            'type': 'string',
            'enum': ['low', 'medium', 'high', 'urgent'],
          },
          'category': {'type': 'string'},
          'listId': {'type': 'string'},
          'listName': {'type': 'string'},
          'assignedToUid': {'type': 'string'},
          'visibility': {
            'type': 'string',
            'enum': ['shared', 'individual_transparent', 'private'],
          },
        },
        'required': ['title'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'create_planning_list',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description: 'Prepara prévia de criação de uma lista personalizada de tarefas.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
          'description': {'type': 'string'},
          'visibility': {
            'type': 'string',
            'enum': ['shared', 'individual_transparent', 'private'],
          },
        },
        'required': ['name'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'register_day_offs_batch',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description:
          'Prepara prévia para registrar dias de folga em lote no calendário mensal reutilizando o ScheduleInterpretationService.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'targetMemberUid': {'type': 'string'},
          'monthKey': {'type': 'string'},
          'dateKeys': {
            'type': 'array',
            'items': {'type': 'string'},
          },
          'mergeWithExisting': {'type': 'boolean'},
        },
        'required': ['monthKey', 'dateKeys'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'upsert_trip_plan',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description: 'Prepara prévia para criar ou atualizar um plano de viagem.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'tripId': {'type': 'string'},
          'name': {'type': 'string'},
          'destination': {'type': 'string'},
          'departureDateIso': {'type': 'string'},
          'returnDateIso': {'type': 'string'},
          'plannedBudget': {'type': 'number', 'minimum': 0},
          'notes': {'type': 'string'},
        },
        'required': ['name', 'destination', 'departureDateIso', 'returnDateIso'],
        'additionalProperties': false,
      },
    ),

    // =========================================================================
    // WRITE TOOLS — MEMÓRIAS
    // =========================================================================
    const OurAiToolDefinition(
      name: 'save_private_memory',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.memories,
      requiresConfirmation: true,
      allowedInSharedThread: false,
      description:
          'Prepara prévia para salvar memória privada exclusiva do usuário (bloqueado no Chat Compartilhado).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'content': {'type': 'string', 'maxLength': 280},
          'category': {
            'type': 'string',
            'enum': [
              'preference',
              'routine',
              'finance_rule',
              'relationship',
              'goal_context',
              'constraint',
            ],
          },
          'isPinned': {'type': 'boolean'},
        },
        'required': ['content'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'save_shared_memory',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.memories,
      requiresConfirmation: true,
      description: 'Prepara prévia para salvar memória compartilhada do casal.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'content': {'type': 'string', 'maxLength': 280},
          'category': {
            'type': 'string',
            'enum': [
              'preference',
              'routine',
              'finance_rule',
              'relationship',
              'goal_context',
              'constraint',
            ],
          },
          'isPinned': {'type': 'boolean'},
        },
        'required': ['content'],
        'additionalProperties': false,
      },
    ),

    // =========================================================================
    // ETAPA 3 — LISTAS COMPARTILHADAS E WISHLIST (COM SIGILO DE RESERVA)
    // =========================================================================
    const OurAiToolDefinition(
      name: 'read_couple_lists',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.planning,
      description:
          'Consulta as listas compartilhadas do casal (compras, mercado, casa, viagens, tarefas), seu progresso e itens pendentes ou concluídos.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'listTitle': {'type': 'string'},
          'onlyPending': {'type': 'boolean'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_wishlist',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.home,
      description:
          'Consulta desejos da wishlist do casal respeitando rigorosamente o sigilo das reservas secretas (nunca revela quem reservou um desejo do dono).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'ownerFilter': {
            'type': 'string',
            'enum': ['all', 'mine', 'partner', 'shared'],
          },
          'category': {'type': 'string'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'create_couple_list',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description:
          'Prepara prévia para criar uma nova lista compartilhada do casal.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string', 'maxLength': 100},
          'description': {'type': 'string', 'maxLength': 400},
          'category': {
            'type': 'string',
            'enum': [
              'compras',
              'mercado',
              'casa',
              'viagens',
              'tarefas',
              'personalizada',
            ],
          },
        },
        'required': ['title'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'add_couple_list_item',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description:
          'Prepara prévia para adicionar um item a uma lista compartilhada do casal.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'listId': {'type': 'string'},
          'listTitle': {'type': 'string'},
          'title': {'type': 'string', 'maxLength': 140},
          'quantity': {'type': 'string', 'maxLength': 40},
          'notes': {'type': 'string', 'maxLength': 300},
        },
        'required': ['title'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'toggle_couple_list_item',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description:
          'Prepara prévia para marcar ou desmarcar um item de lista compartilhada como concluído.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'listId': {'type': 'string'},
          'itemId': {'type': 'string'},
          'itemTitle': {'type': 'string'},
        },
        'required': ['listId'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'create_wishlist_item',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.home,
      requiresConfirmation: true,
      description:
          'Prepara prévia para adicionar um novo desejo à wishlist do casal.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string', 'maxLength': 120},
          'description': {'type': 'string', 'maxLength': 500},
          'category': {
            'type': 'string',
            'enum': [
              'tecnologia',
              'roupas',
              'acessorios',
              'experiencias',
              'viagens',
              'casa',
              'outros',
            ],
          },
          'priority': {
            'type': 'string',
            'enum': ['low', 'medium', 'high'],
          },
          'estimatedPrice': {'type': 'number', 'minimum': 0},
          'externalLink': {'type': 'string', 'maxLength': 500},
          'isSharedWish': {'type': 'boolean'},
        },
        'required': ['title'],
        'additionalProperties': false,
      },
    ),

    // =========================================================================
    // ETAPA 4 — MEMÓRIAS DO CASAL E LINHA DO TEMPO
    // =========================================================================
    const OurAiToolDefinition(
      name: 'read_couple_memories',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.memories,
      description:
          'Consulta e pesquisa memórias autorizadas do casal por palavra-chave, categoria, período (YYYY-MM) ou favoritas. Nunca envia fotos privadas.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'query': {'type': 'string'},
          'category': {'type': 'string'},
          'yearMonthKey': {'type': 'string'},
          'onlyFavorites': {'type': 'boolean'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_relationship_timeline',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.memories,
      description:
          'Consulta a linha do tempo cronológica autorizada do casal (início do namoro, datas especiais, memórias e conquistas).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'newestFirst': {'type': 'boolean'},
          'limit': {'type': 'integer', 'minimum': 1, 'maximum': 30},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'create_couple_memory',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.memories,
      requiresConfirmation: true,
      description:
          'Prepara prévia assinada para registrar uma nova memória do casal (exige confirmação explícita).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string', 'maxLength': 120},
          'description': {'type': 'string', 'maxLength': 1500},
          'eventDateIso': {'type': 'string'},
          'category': {
            'type': 'string',
            'enum': [
              'primeiro_encontro',
              'viagens',
              'passeios',
              'conquistas',
              'datas_especiais',
              'presentes',
              'momentos_engracados',
              'dia_a_dia',
              'outros',
            ],
          },
          'location': {'type': 'string', 'maxLength': 120},
          'isFavorite': {'type': 'boolean'},
          'linkedSpecialDateId': {'type': 'string'},
        },
        'required': ['title'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'delete_couple_memory',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.memories,
      requiresConfirmation: true,
      description:
          'Prepara prévia assinada para excluir uma memória do casal (ação destrutiva com confirmação em duas etapas).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'memoryId': {'type': 'string'},
        },
        'required': ['memoryId'],
        'additionalProperties': false,
      },
    ),

    // =========================================================================
    // ETAPA 5 — EXPERIÊNCIAS, ATIVIDADES E SUGESTÕES DE ENCONTROS
    // =========================================================================
    const OurAiToolDefinition(
      name: 'read_couple_activities',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.planning,
      description:
          'Consulta as atividades do casal (ideias, planejadas, em andamento e histórico de concluídas) com filtros por categoria, status ou busca. Nunca inventa atividades ou realizações.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'category': {'type': 'string'},
          'status': {'type': 'string'},
          'query': {'type': 'string'},
          'onlyCompleted': {'type': 'boolean'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_date_suggestions',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.planning,
      description:
          'Consulta a biblioteca de ideias genéricas de encontros do OUR SPACE, com filtros por categoria, ambiente, faixa de custo ou favoritas do usuário.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'category': {'type': 'string'},
          'environment': {'type': 'string'},
          'costTier': {'type': 'string'},
          'onlyFavorites': {'type': 'boolean'},
        },
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'create_couple_activity',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description:
          'Prepara prévia assinada para criar uma nova atividade do casal (exige confirmação explícita).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string', 'maxLength': 120},
          'description': {'type': 'string', 'maxLength': 800},
          'category': {
            'type': 'string',
            'enum': [
              'encontros_romanticos',
              'gastronomia',
              'passeios',
              'viagens',
              'filmes_e_series',
              'jogos',
              'atividades_em_casa',
              'aventura',
              'outros',
            ],
          },
          'estimatedDurationMinutes': {'type': 'integer', 'minimum': 5},
          'estimatedCost': {'type': 'number', 'minimum': 0},
          'location': {'type': 'string', 'maxLength': 140},
          'priority': {'type': 'string', 'enum': ['low', 'medium', 'high']},
          'status': {
            'type': 'string',
            'enum': ['ideia', 'planejada', 'em_andamento', 'concluida'],
          },
        },
        'required': ['title'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'update_couple_activity_status',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description:
          'Prepara prévia assinada para atualizar o status de uma atividade do casal (exige confirmação explícita).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'activityId': {'type': 'string'},
          'status': {
            'type': 'string',
            'enum': ['ideia', 'planejada', 'em_andamento', 'concluida'],
          },
        },
        'required': ['activityId', 'status'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'toggle_favorite_date_suggestion',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description:
          'Prepara prévia assinada para favoritar ou desfavoritar uma sugestão de encontro na conta do usuário.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'suggestionId': {'type': 'string'},
        },
        'required': ['suggestionId'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'plan_couple_activity_on_date',
      kind: OurAiToolKind.write,
      module: OurAiToolModule.planning,
      requiresConfirmation: true,
      description:
          'Prepara prévia assinada para agendar uma atividade existente do casal em uma data escolhida, integrando-a ao Planejamento sem duplicar eventos.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'activityId': {'type': 'string'},
          'dateIso': {'type': 'string'},
          'startHour': {'type': 'integer', 'minimum': 0, 'maximum': 23},
        },
        'required': ['activityId', 'dateIso'],
        'additionalProperties': false,
      },
    ),
    const OurAiToolDefinition(
      name: 'read_daily_question_status',
      kind: OurAiToolKind.read,
      module: OurAiToolModule.home,
      description:
          'Consulta a Pergunta Diária do Casal (Daily Question) e o status de resposta dos integrantes, preservando estritamente o sigilo mútuo antes de ambos responderem.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'dateKey': {'type': 'string'},
        },
        'additionalProperties': false,
      },
    ),
  ]);

  static final Map<String, OurAiToolDefinition> _byName = {
    for (final tool in allTools) tool.name: tool,
  };

  static OurAiToolDefinition? findByName(String name) => _byName[name.trim()];

  static List<OurAiToolDefinition> toolsForThread(OurAiThreadKind threadKind) {
    final isShared = threadKind == OurAiThreadKind.shared;
    return allTools.where((t) => t.isAllowedInThread(isShared)).toList();
  }

  static List<Map<String, dynamic>> toGatewayToolSpecs(
    OurAiThreadKind threadKind,
  ) {
    return toolsForThread(threadKind).map((t) => t.toGatewayJson()).toList();
  }
}
