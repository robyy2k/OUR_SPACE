/// Categoria operacional da ferramenta da OUR AI.
enum OurAiToolKind {
  read('read'),
  write('write');

  const OurAiToolKind(this.code);
  final String code;
}

/// Módulo de domínio associado a uma ferramenta da OUR AI.
enum OurAiToolModule {
  home('home', 'Início'),
  finance('finance', 'Finanças'),
  goals('goals', 'Metas'),
  planning('planning', 'Planejamento'),
  memories('memories', 'Memórias');

  const OurAiToolModule(this.code, this.label);
  final String code;
  final String label;

  static OurAiToolModule fromCode(String? code) {
    for (final m in OurAiToolModule.values) {
      if (m.code == code) return m;
    }
    return OurAiToolModule.home;
  }
}

/// Definição formal de ferramenta estruturada da OUR AI, compatível com
/// Function Calling da OpenAI Responses API no Gateway Cloudflare Workers.
class OurAiToolDefinition {
  const OurAiToolDefinition({
    required this.name,
    required this.kind,
    required this.module,
    required this.description,
    required this.parametersSchema,
    this.requiresConfirmation = false,
    this.isDestructive = false,
    this.allowedInSharedThread = true,
    this.allowedInIndividualThread = true,
  });

  final String name;
  final OurAiToolKind kind;
  final OurAiToolModule module;
  final String description;
  final Map<String, dynamic> parametersSchema;

  /// Toda operação de escrita exige obrigatoriamente prévia + confirmação explícita.
  final bool requiresConfirmation;

  /// Exclusões recebem destaque visual e aviso explícito do registro afetado.
  final bool isDestructive;

  /// Algumas ferramentas (ex.: memória privada) não podem rodar em chat compartilhado.
  final bool allowedInSharedThread;
  final bool allowedInIndividualThread;

  bool isAllowedInThread(bool isSharedThread) =>
      isSharedThread ? allowedInSharedThread : allowedInIndividualThread;

  Map<String, dynamic> toGatewayJson() => {
        'name': name,
        'description': description,
        'parameters': parametersSchema,
      };
}
