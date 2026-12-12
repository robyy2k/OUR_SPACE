# OUR SPACE

Aplicativo multiplataforma (**Android** e **Linux Desktop**) desenvolvido em **Flutter** + **Firebase (plano Spark)** para casais organizarem a rotina, memórias, finanças, metas e momentos especiais em tempo real.

## Principais Recursos

- **Casa 2D Top-Down em Pixel Art (`v2.0.4`)**:
  - Planta arquitetônica em pixel art (`FilterQuality.none`) com quarto, hall superior, escada central, balaustrada e sala de estar.
  - **Bonequinhos Chibi Vivos e Personalizáveis**: escolha tom de pele, estilo/cor de cabelo, roupa e acessório em *Meu Bonequinho*; os personagens caminham pela casa via pathfinding BFS desviando dos móveis, sobem a escada e interagem com cama, mesa e quadros.
  - **Modo Mover Móveis & Entrega**: arraste móveis no grid com validação multi-tile, guarde itens no inventário e acompanhe a animação de entrega ao comprar novos móveis.
  - **Quadros com Fotos Reais**: exibe as fotos de perfil (`avatarBase64`) do casal diretamente nas molduras da parede.
- **Níveis de Sintonia & Economia Dual**:
  - Acumule pontos nos **Desafios Relâmpago (24h, máx. 3/dia, +10 pts)** e na **Pergunta Diária com Sigilo Mútuo (+25 pts)** — banco com mais de 2.500 perguntas (leves, românticas, profundas e íntimas/picantes com opt-in do casal) e rotação anti-repetição que percorre o banco inteiro antes de repetir para evoluir do Nível 1 ao 4 e comprar móveis na loja sem regredir de nível.
- **Toque Fantasma & Status de Rotina**:
  - Envie toques (*Batida de Coração*, *SOS Saudade*, *Beijo Triplo*) com padrão de vibração nativo no Android e notificação em tempo real, além de status rápido de disponibilidade (*Livre*, *No trabalho*, *Em deslocamento*, *Modo descanso*).
- **Trilha Sonora do Casal (Spotify + OUR AI)**:
  - Fixe músicas com link do Spotify, ouça prévia de 30s direto no app, abra no app do Spotify e veja a interpretação romântica gerada pela **OUR AI**.
- **OUR AI Concierge, Planejamento, Finanças, Metas & Cofre Privado**:
  - Chat individual e compartilhado com a OUR AI, planejador de roteiros com orçamento, Modo Noite Leve, cofre privado de ideias de presentes (`/users/{uid}/private_gift_vault`), memórias, diário e gestão financeira do casal.
- **Temas Visuais**: Claro, Escuro AMOLED (`#000000`), Natalino e Aurora Boreal (desbloqueável no Nível 4).

## Estrutura do Projeto

```text
lib/
  core/          # Temas, navegação, notificações, serviços REST Linux e estado do casal
  features/
    auth_and_profile/   # Autenticação Firebase, espaço do casal, cofre privado e avatares
    communication/      # Chat do casal e notificações
    couple_experience/  # Casa 2D, Níveis de Sintonia, Desafios, Pergunta Diária, Trilha Sonora, Memórias
    dashboard/          # Home modular personalizável
    finance/            # Finanças e orçamentos
    goals/              # Metas conjuntas e individuais
    our_ai/             # Gateway e assistente OUR AI
    planning/           # Planejamento de encontros e viagens
assets/
  room_sprites/         # Spritesheet DreamyPixelArt (Interior.png)
  sounds/               # Efeitos sonoros WAV da Casa 2D
firebase/
  firestore.rules       # Regras de segurança do Cloud Firestore
  firestore.indexes.json
backend/
  our_ai_gateway/       # Worker proxy para OUR AI (Gemini)
```

## Como Rodar Localmente

### Pré-requisitos
- Flutter SDK (`^3.13.7`)
- Projeto Firebase configurado (`google-services.json` em `android/app/` para Android)

### Comandos
```bash
# Instalar dependências
flutter pub get

# Análise estática e testes
flutter analyze --no-pub
flutter test --no-pub

# Executar no Linux Desktop
flutter run -d linux

# Compilar release Linux Desktop
flutter build linux --release --no-pub

# Compilar APKs Android release divididos por ABI
flutter build apk --release --split-per-abi --no-pub
```

> Para assinatura de release Android, copie `android/key.properties.example` para `android/key.properties` e preencha com seu keystore (ou defina `OURSPACE_KEYSTORE_PATH`, `OURSPACE_KEYSTORE_PASSWORD`, `OURSPACE_KEY_ALIAS` e `OURSPACE_KEY_PASSWORD`).
