# GDD v3 — Silicon Paper (Título Provisório)

> **Gênero:** Tech Business RPG / Life-Sim Tycoon (Estilo *Big Ambitions* + *Software Inc.* + *Mad Games Tycoon 2*)  
> **Perspectiva:** 2.5D Isométrico Estilizado-Realista (Mundo 3D + Personagens 2D Rigados em Tempo Real via Billboard)  
> **Engine:** Godot 4.3+ (GDScript com Tipagem Estrita)  
> **Arquitetura Alvo:** Antigravity (Swarm Mode), Claude Code e Open Interpreter  

---

## 1. Regras Globais de Engenharia & Protocolo Antigravity Swarm

### 1.1 Invariantes de Código
* **Código 100% em Inglês:** Todos os arquivos, classes, variáveis, funções, sinais, chaves JSON e logs (`print`, `push_warning`, `push_error`) devem ser escritos em inglês.
* **Tipagem Estrita:** Todo código GDScript exige tipagem explícita (`var cash: float = 0.0`, `func get_net_worth() -> float:`).
* **Simulação 100% Headless:** Toda lógica de negócio vive em `src/core/` sem dependência de `Node3D`, `Sprite3D` ou `Control`.
* **Orientação a Dados:** Zero números mágicos no código. Economia, imóveis, andares, pesquisas, verticais, paródias, NPCs e diálogos ficam em `data/*.json`.
* **Política Estrita de Paródias:** É **proibido** usar marcas reais em qualquer lugar do projeto. Consultar `data/parody_registry.json` e validar com `tests/test_no_real_brands.gd`.
* **Rig Imutável:** Agentes nunca editam `src/world/rig/character_rig_2d.tscn` (montado pelo humano no Editor Godot).
* **Gate Obrigatório:** Toda fase exige saída `0` em:
  ```bash
  godot --headless --path . --script res://tests/run_headless_tests.gd
  ```

### 1.2 Lanes do Swarm Mode (Write Locks)
Consulte `swarm_manifest.yaml` para os caminhos exatos:
* **Lane A (`src/core/**`):** Modelos e motores de simulação pura (Holding, Empresas, Imóveis Multi-Andar, 3 Camadas de Pesquisa, C-Level Autopilot, Finanças/IPO/M&A, Games/Premiações, Rivais).
* **Lane B (`src/world/**`):** Mundo 2.5D, Câmera, Movimentação do Jogador, Elevadores/Andares, `BuildGrid3D`, Ponte `SubViewport -> Sprite3D`, Interiores.
* **Lane C (`src/ui/**`, `assets/themes/**`):** HUD de Exploração, Caixa de Diálogo RPG, Company OS Dark-Slate, Gerenciador de Holding & Prédios Multi-Andar, Premiação.
* **Lane D (`data/**`):** Todos os catálogos JSON, paródias, NPCs, rotinas e árvores de diálogo.
* **Lane E (`tests/**`):** Testes headless, auditoria anti-marcas reais e teste de estabilidade econômica de 10 anos.

---

## 2. Direção Visual 2.5D & Animação Esquelética em Tempo Real (`Skeleton2D`)

### 2.1 Estética & UI Dark-Slate
* **Mundo 2.5D:** Cenário 3D isométrico limpo e estilizado-realista (pisos de madeira/concreto, divisórias de vidro, salas de servidores com LEDs, rua do distrito com tráfego e calçadas).
* **UI (`Company OS`):** Dark-slate corporativo com `StyleBoxFlat` (`#0B1120`, `#111827`, `#1E293B`, borda `#334155`, acentos `#38BDF8` ciano, `#10B981` esmeralda, `#F59E0B` âmbar, `#F43F5E` coral).
* **HUD do mundo (`src/ui/hud`):** faixa fina no topo (retrato, vitais, lugar, dinheiro, relógio, velocidade), cartões à direita agrupados por empresa (progresso do que está em produção; gráfico de vendas e lucro do que está à venda, por hora no começo, ver seção 17), notícias à esquerda, aviso `[E]` sobre a cabeça do jogador e o celular (`[Tab]`) espiando no canto inferior direito. O visual de "computador" fica só para os computadores do jogo.
* **Celular (`src/ui/phone`):** `[Tab]` ergue o celular à direita, com o mundo visível ao lado. A tela inicial mostra o trabalho atual e um aplicativo por página (cadeado = só leitura). As páginas são as mesmas do `Company OS`; `NarrowLayout` as ajusta à tela estreita.
* **Computador (`src/ui/computer`):** sentar em qualquer mesa de trabalho (casa, café, escritório, sala da diretoria, banco) mostra um monitor com a área de trabalho: barra com vitais, dinheiro e relógio, um aplicativo por página daquele lugar e uma janela aberta por vez. Contratos são uma tabela com a ficha da oferta ao lado. `[Esc]` levanta da cadeira; o X fecha só a janela.
* **Modos da Câmera (`CameraController3D`):** `FOLLOW_PLAYER` (exploração), `BUILD_OVERVIEW` (tecla `B` no imóvel), `DIALOGUE_FOCUS` (enquadra jogador + NPC).

### 2.2 Por que Runtime `Skeleton2D` + `Polygon2D` (e NÃO Sprite-a-Sprite)
* Exportar sprite-a-sprite (PNG frame-a-frame) inviabiliza customização procedural de dezenas de funcionários e do avatar do jogador.
* Com **1 único rig `Skeleton2D` + malhas deformáveis `Polygon2D`** rodando em tempo real na Godot 4, todos os personagens (jogador, funcionários, CEOs rivais, investidores) compartilham as mesmas animações (`idle`, `walk`, `typing`, `coffee`, `talk`, `sleep`, `burnout`) enquanto o script `AppearanceApplier` troca texturas e cores nos slots (`HairSprite`, `GlassesSprite`, `TorsoPoly`, `PropHandRSlot`).
* **Ponte 2D -> 2.5D:** `BaseActor3D (CharacterBody3D)` renderiza `CharacterRig2D` dentro de um `SubViewport (transparent_bg=true)` e projeta a `ViewportTexture` em um `Sprite3D` com `BILLBOARD_FIXED_Y` e `shaded=true` para receber iluminação e projetar sombras no mundo 3D.

---

## 3. Estrutura Corporativa: Holding (Grupo) & Múltiplas Empresas (Decisão 1A)

Inspirado em *Big Ambitions* e grandes grupos globais de tecnologia, o modelo raiz da simulação é **`HoldingData -> Array[CompanyData]`** desde a Fase 0.

### 3.1 Como Funciona
* **Início (Solo / 1 Empresa):** O jogador funda sua primeira empresa independente (ex: estúdio de games ou software house).
* **Expansão Multi-Empresas:** Ao desbloquear os perks `perk_serial_entrepreneur` (até 3 empresas) e `perk_holding_charter` (Holding completa, até 12+ subsidiárias), o jogador funda seu **Grupo / Holding** (com nome, ticker e caixa próprio).
* **Independência Total por Subsidiária:**
  * Cada empresa possui **nome, logo, vertical principal, caixa próprio (`company.cash`), reputação, funcionários, imóveis/andares, produtos, dívidas, Cap Table e até IPO independentes**.
  * **Blindagem de Risco:** Se uma subsidiária experimental (ex: um laboratório de IA arriscado) falir, ela fecha ou é liquidada sem derrubar automaticamente as outras empresas lucrativas do Grupo.
  * **Fluxo de Capital da Holding:** O jogador pode puxar dividendos das subsidiárias para o caixa da Holding, injetar capital em novas startups do grupo, vender uma subsidiária madura para um rival ou abrir IPO apenas de uma empresa (ou da Holding inteira).

---

## 4. Sistema Imobiliário Multi-Andar Espalhado pela Cidade (Decisão 4A)

As empresas ocupam **imóveis físicos reais espalhados pelos distritos da cidade** (`data/real_estate.json`), e prédios possuem de **1 a 12 andares independentes**.

### 4.1 Modalidades de Posse por Prédio e por Andar
Dentro de qualquer prédio comercial do mapa (`BuildingData`), cada andar é um `FloorSlot` independente com 4 operações:
1. **Alugar Andar (`rent_floor`):** Custo mensal recorrente; baixo investimento inicial. Ideal no early/mid game.
2. **Comprar X Andares (`buy_floor`):** O jogador compra definitivamente andares individuais (ex: compra o 5º e o 6º andar da *Silicon Tower* enquanto aluga o 4º). Elimina aluguel e soma patrimônio líquido (*Net Assets*) ao valuation da empresa/Holding.
3. **Comprar o Prédio Inteiro (`buy_whole_building`):** Desconto de pacote sobre a soma dos andares, desbloqueia **Naming Rights** (o nome/logo da sua Holding aparece na fachada do prédio na rua 2.5D!), controle total do lobby e reforma de infraestrutura (energia/refrigeração).
4. **Sublocar Andares Ociosos (`sublease_floor`):** Qualquer andar comprado que não esteja ocupado por uma empresa sua pode ser alugado para empresas NPCs, gerando receita imobiliária passiva mensal.

### 4.2 Vínculo Andar <-> Empresa & Elevador 2.5D
* Cada andar ocupado é atribuído a uma empresa específica do Grupo (`NovaGame Studios` no 4º andar, `Zenith AI Lab` no 5º, `Holding HQ` no 6º) ou a um Data Center na Zona Industrial (`VoltVault`).
* Ao entrar em um prédio multi-andar com o personagem, interagir com o **Elevador** abre o seletor de andares (mostrando qual subsidiária ocupa cada andar ou andares vagos para compra/aluguel).
* Cada andar possui seu próprio `BuildGrid3D` persistido independentemente no save.

---

## 5. Sistema de Pesquisa em 3 Camadas Complementares (Decisão 2A)

Consulte `data/research_trees.json` para os nós iniciais.

### Camada 1 — Árvore do Jogador (RPG / Pessoal)
* **Moeda:** `founder_perk_points` (ganhos ao subir nível de skills do fundador e concluir marcos de carreira).
* **Permanência:** Pertence ao personagem do jogador mesmo se ele vender todas as empresas.
* **Escopo:** Resistência a burnout, poder de negociação com VCs, destravar abertura de múltiplas empresas, fundação da Holding, desconto na compra de prédios/andares e acesso a executivos Tier S.

### Camada 2 — Árvore da Empresa (Por Vertical)
* **Moeda:** `company_research_points` (gerados pelos pesquisadores e projetos daquela empresa).
* **Escopo:** Específica da vertical daquela subsidiária (`games`, `saas`, `cloud`, `data`, `ai`).
* **Patentes & Open Source:** Quem pesquisa primeiro uma tecnologia marcada como `patentable: true` pode registrar patente (cobrando royalties de rivais) ou abrir o código (`open_sourceable: true`, ganhando reputação e contratação mais barata).

### Camada 3 — P&D da Sede / Holding (Transversal)
* **Requisito:** Possuir pelo menos 1 andar configurado como **Holding HQ** com departamento de P&D corporativo.
* **Escopo:** Tecnologias guarda-chuva que aplicam bônus automáticos a **todas as subsidiárias do grupo** (ex: *Unified Ecosystem SSO*, *Group-Wide AI Copilot*, *Proprietary ASIC/AI Silicon*, *Global Regulatory Shield*).

---

## 6. Sede (HQ) & Piloto Automático via Executivos C-Level (Decisão 3A)

Gerenciar 5+ empresas manualmente ficaria exaustivo; por isso a **Holding HQ** desbloqueia a delegação executiva opcional:

* **CEO de Subsidiária (`SubsidiaryCEO`):** Atribuído individualmente a qualquer empresa do grupo com botão `C-LEVEL AUTOPILOT [ON/OFF]`.
* **Diretrizes Configuráveis pelo Jogador:**
  * `PROFIT_MAX`: Prioriza contratos/SaaS de margem alta e corta custos.
  * `HYPER_GROWTH`: Reinveste lucro em marketing, contratações e expansão de usuários.
  * `QUALITY_FIRST`: Aloca mais tempo em QA/polimento (ideal para estúdios de games buscando GOTY).
  * `ANNUAL_RELEASE`: Mantém pipeline contínuo de lançamentos anuais.
  * `MAINTENANCE_ONLY`: Mantém produtos no ar com equipe enxuta drenando lucro para a Holding.
* **Diretores da Sede (Beneficiam o Grupo Inteiro):** `Group CFO` (otimiza caixa/impostos e alertas de bolsa), `VP of HR` (contratação automática quando há mesas livres), `VP of Infrastructure` (expande racks/nuvem automaticamente quando carga > 85%) e `Chief Legal Officer` (defende processos antitruste e negocia patentes).
* **Presença Física Continua Valendo:** Mesmo com Autopilot ligado, ir pessoalmente ao andar da empresa fazer *Floor Walk* ou negociar presencialmente um M&A / Seed / contrato Enterprise concede bônus impossíveis no automático.

---

## 7. Modo Exploração RPG, Vitais, Skills & Diálogos

* **Controles:** `WASD` ou clique para caminhar na rua e interiores; `[E]` interagir; `[Tab]` abrir o **Celular** (lê tudo, decide só o pessoal); `[B]` abrir **Modo Construção** dentro de andares próprios/alugados.
* **Locais Públicos do Distrito:** Apartamento do Fundador (dormir/descansar), *Byte & Brew* (café, coworking, networking e talentos ocultos), *Techware* (loja física de hardware de paródia), Polo Universitário (cursos e PhDs), Torre Financeira (Bancos, VCs, IPO, M&A) e Auditório *The Pixel Awards*.
* **Presença Física (estilo *Big Ambitions*, `data/access_rules.json` + `AccessRules`):** decisões exigem estar no lugar certo. *Celular* (`[Tab]`): todas as páginas em modo leitura; só Skills, Perks e Releases funcionam. *Computador* (mesa de casa, exige comprar um computador na *Techware*; ou alugado por hora no *Byte & Brew*): freelas e a papelada de empresas ainda sem escritório. *Terminal do escritório* (parede ao lado do elevador de cada andar): Company, Projects, Staff e Research da empresa daquele andar. *Terminal da sala de reunião* (andar da sede): Group, Executives, P&D corporativo e Market. *Ledger Tower* (Torre Financeira, Silicon Row, 9h-18h): Finance e Group. **Delegar libera o celular:** CEO de subsidiária atende pelas páginas da empresa dele, Group CFO por Finance/Group e Chief Legal Officer por Market.
* **Vitais:** `energy`, `focus`, `stress` (atingir `100` gera `BURNOUT` por 3 dias).
* **Skills (`0`–`100`):** `engineering`, `architecture`, `product_ux`, `ai_data`, `negotiation`, `leadership`. Destravam opções exclusivas em diálogos (`DialogueEngine` com cheques de skill e barra de `Trust`).

---

## 8. Indústria de Games, Premiações & Rivais Ativos

### 8.1 Profundidade de Games
* **Criação:** Gênero + Tema + Escopo (`Indie`, `AA`, `AAA`, `AAAA`) + Sliders (`Gameplay`, `Art/Graphics`, `Engine/Tech`, `Narrative`, `Audio/Polish`) + Plataformas (compra de DevKits de *PlaySphere 5*, *Nintoad Swich 2*, *G-Box Series Z* ou publicação na *Vapor Store*).
* **Sub-negócios:** Criar **Game Engine própria** (royalties), atuar como **Publisher** de estúdios indies, lançar **Loja Digital PC** (competindo com a taxa de 30% da *Vapor*) e fabricar **Console Próprio**.
* **Marketing, Hype & Reviews:** Estande na *E-Expo*, risco de *Review Bomb* em caso de Overhype com bugs altos, notas da crítica (*IGNite*, *PixelSpot*, *MetaScore*, *HardcoreDev*), Day-1 Patch, DLCs e sistema de Franquias (IPs).

### 8.2 *The Pixel Awards & Global Tech Honors* (Todo Ano — Mês 12, Dia 15)
* Evento presencial jogável em `interior_awards_hall.tscn` (tapete vermelho + conversas com CEOs rivais + cerimônia no auditório).
* Categorias reais disputadas entre o jogador e os rivais (`GOTY`, `Best Indie`, `Best Tech & Graphics`, `Global Tech Breakthrough` e o satírico `Golden Bug Award`).
* Vencer concede boost massivo de vendas/ações e um **Troféu 3D físico** colocável no escritório/HQ.

### 8.3 Política Estrita de Paródias & Rivais Vivos
* **10 Rivais Autônomos (`data/rivals.json`):** *Macrohard*, *Pear Inc.*, *Goggle*, *Amazoon*, *OpenMind*, *Gvidia*, *Valvix*, *Rockstone*, *FromSteel*, *UbiHard*.
* **Release Calendar & Colisão de Janela:** Rivais anunciam e lançam produtos o ano todo; lançar no mesmo mês de um gigante rival aplica penalidade de audiência (`crowding_penalty`), incentivando planejamento estratégico de datas.
* **Hardware de Paródia na *Techware*:** Placas *Gvidia ForceX*, clusters *Gvidia TensorCore*, CPUs *AMX Ryzon* e *Intellix Kora*.

---

## 9. Finanças, Capital Aberto/Fechado (IPO) & M&A

* **Capital Fechado:** Bootstrapping ou rodadas `Angel`, `Seed`, `Series A–C` (por subsidiária ou Holding), com `Covenants` de metas e diluição de Cap Table.
* **Capital Aberto (IPO):** Qualquer empresa elegível (ou a Holding inteira) pode abrir capital na bolsa com ticker próprio.
* **Ações Corporativas:** `Issue Shares`, `Share Buyback`, `Dividends`, `Earnings Calls` trimestrais e defesa contra **Aquisição Hostil** (se controle cair abaixo de `50.1%`).
* **M&A:** Investir minoritariamente em rivais (`1%–49%`), negociar compra amigável ou executar Takeover Hostil — podendo incorporar o rival como **nova subsidiária independente da sua Holding**, absorver IPs/talentos ou encerrá-lo (gerando risco Antitruste).

---

## 10. Arquitetura Técnica Godot 4 & Contratos de Dados

### 10.1 Hierarquia de Modelos (`src/core/models/`)
```text
GameState (Autoload)
├── FounderData              # Nome, aparência, vitais, 6 skills, perk_points, unlocked_player_perks
├── HoldingData              # group_name, hq_building_id, hq_floor_index, cash, unlocked_hq_techs, c_suite_directors
│   └── companies: Array[CompanyData]
│       ├── company_id, name, vertical_id, cash, reputation, is_public, ticker, cap_table
│       ├── autopilot_enabled, autopilot_policy, assigned_ceo_id
│       ├── assigned_floors: Array[FloorAssignment]
│       ├── employees: Array[EmployeeData] + department_headcounts: Dictionary
│       ├── active_projects / launched_products: Array[ProjectData]
│       └── unlocked_company_techs: Array[String]
├── RealEstatePortfolio      # buildings: Dictionary[building_id -> BuildingState (floors: owner/renter/subleased/grid_items)]
├── StockMarketState         # tickers, price_history, player_investments
├── RivalState               # rivals + upcoming_launches + launched_rival_products
└── WorldClockState          # minute, hour, day, month, year, npc_trust, npc_schedules
```

### 10.2 Contrato de Sinais (`src/autoload/event_bus.gd`)
```gdscript
extends Node

# Time
signal minute_passed(total_minutes: int)
signal hour_passed(hour: int, day: int)
signal day_passed(day: int, month: int, year: int)
signal month_passed(month: int, year: int)
signal quarter_passed(quarter: int, year: int)
signal simulation_speed_changed(speed_multiplier: float)

# World & Real Estate
signal interaction_requested(interaction_type: String, payload_id: String, source_node: Node)
signal scene_transition_requested(target_scene_id: String, spawn_point_id: String)
signal floor_transition_requested(building_id: String, floor_index: int)
signal build_mode_toggled(is_active: bool)
signal real_estate_changed(building_id: String, floor_index: int, ownership_mode: String)

# Founder & RPG
signal founder_vitals_changed(energy: float, focus: float, stress: float)
signal founder_skill_leveled_up(skill_id: String, new_level: int)
signal npc_trust_changed(npc_id: String, new_trust: int)
signal dialogue_started(dialogue_id: String, npc_id: String)
signal dialogue_ended(dialogue_id: String)

# Holding, Companies & Research
signal company_founded(company_id: String, vertical_id: String)
signal holding_founded(holding_name: String)
signal autopilot_toggled(company_id: String, enabled: bool, policy: String)
signal cash_changed(entity_id: String, new_cash: float, delta: float, reason: String)
signal research_unlocked(layer: String, entity_id: String, tech_id: String, license_mode: String)

# Projects, Games, Awards & Market
signal project_started(company_id: String, project_id: String)
signal project_progress_updated(company_id: String, project_id: String, progress_pct: float, bugs: int)
signal project_launched(company_id: String, project_id: String, launch_score: float)
signal game_review_published(project_id: String, critic_score: float, review_quotes: Array[String])
signal rival_project_announced(rival_id: String, project_name: String, vertical: String, target_quarter: String, hype: float)
signal rival_project_launched(rival_id: String, project_name: String, vertical: String, score: float)
signal awards_nominees_announced(year: int, nominations: Dictionary)
signal awards_ceremony_completed(year: int, winners: Dictionary)
signal stock_price_updated(ticker: String, new_price: float, change_pct: float)
signal market_alert_posted(severity: String, title: String, description: String)
```

---

## 11. Roadmap de Execução em Fases (Antigravity Swarm / Claude Code)

* **Fase 0 — Fundação, Contratos & Prova Visual 2.5D:** `project.godot`, Autoloads (`EventBus`, `GameState` com `HoldingData -> CompanyData`, `DataLoader`, `SimulationClock`), `BaseActor3D` (`SubViewport -> Sprite3D`) com `placeholder_rig_2d.tscn`, `CameraController3D` e suite headless (`run_headless_tests.gd` + `test_no_real_brands.gd`).
* **Fase 1 — MVP Solo & Distrito Tech Jogável:** Criador do Fundador, vitais/skills, Camada 1 de Pesquisa (RPG), `DialogueEngine`, rua do distrito + apartamento + *Byte & Brew* + *Techware* (com hardware *Gvidia*/*AMX*/*Intellix*), freelas e ciclo de sono.
* **Fase 2 — Escritório Multi-Andar, Construção 2.5D, SaaS & Games:** Sistema imobiliário (`rent_floor`, `buy_floor`, elevador), `BuildGrid3D`, contratação de devs sobre o mesmo rig `Skeleton2D`, `ProjectEngine` (SaaS e Games), Press Reviews, Release Calendar e *The Pixel Awards*.
* **Fase 3 — Holding (Grupo), Múltiplas Empresas, Autopilot & 3 Camadas de P&D:** Fundação da Holding, abrir 2ª/3ª empresas independentes em andares/prédios diferentes, comprar prédio inteiro e sublocar andares, `AutopilotEngine` (C-Levels), Camadas 2 e 3 de P&D (Patentes vs. Open Source) e Cloud/Big Data/IA com Sinergia Inter-Empresas.
* **Fase 4 — Wall Street, IPO (Holding & Subsidiárias), Rivais & M&A:** `StockMarketEngine`, `RivalAIEngine` completo com lançamentos e colisão de janela, rodadas VC, IPO, Buybacks, Dividendos, M&A incorporando rivais como subsidiárias e Antitruste.
* **Fase 5 — Escala Big Tech, Fast Travel, Save/Load & Polimento:** Abstração de departamentos (>35 funcionários/andar), Fast Travel, `SaveManager` multi-slot versionado, teste de 10 anos sem falhas e polimento audiovisual.

* **Fase 6 — O Escritório Vivo:** paredes, portas e áreas em planta de tamanho fixo, vínculo das pessoas às áreas, necessidades, pausas e área de descanso obrigatória. Regras na seção 12.
* **Fase 7 — Pontos Visíveis:** bolinhas de pontos sobem de quem trabalha e representam os pontos reais da simulação (tipo e quantidade dependem da pessoa, da área, do projeto e da condição). Quem descansa não gera nada, erros também aparecem e o fundador sozinho também produz.
* **Fase 8 — Mensagens & Tutorial:** aplicativo de chat no celular para qualquer personagem, com histórico salvo, e o Tio Sam como tutor somente por chat, com missões que nunca bloqueiam o jogo.
* **Fase 9 — Equilíbrio, Mercado & Crises:** nova medição da economia, concorrência e crises que transformam o crescimento em uma aposta.

Cada fase termina com uma partida de teste do dono antes da próxima.

### 11.1 Regras Implementadas na Fase 5
* **Departamentos (`department_rules.json`):** quando mais de 35 pessoas trabalham no mesmo andar, a empresa passa a ter departamentos: a melhor pessoa de cada cargo vira chefe e mantém o nome, e o resto é simulado como uma pessoa média vezes o número de funcionários. Acima de 35 pessoas no total, o jogador também pode reorganizar antes, na página Staff. Contratações e demissões passam a ser em grupo. No andar, só 12 pessoas têm rosto próprio.
* **Fast Travel (`travel_rules.json`):** tecla M ou o celular. O metrô é barato, só vai às estações e fecha à noite. O táxi leva a qualquer porta aberta e aos andares do grupo. Toda viagem gasta tempo e dinheiro.
* **Saves:** o formato tem versão. `SaveMigrations` atualiza arquivos antigos passo a passo. Ao mudar o formato, suba `save_version` e acrescente um passo.
* **Som e preferências (`audio_config.json`, `settings_config.json`):** os arquivos de `assets/audio` são gerados por `tools/build_audio.gd`. Volumes, efeitos e tela cheia ficam no menu (Esc) e pertencem ao computador, não ao save.
* **Gate:** qualquer erro de script durante um teste reprova o teste, mesmo dentro de um sinal.

---

## 12. O Escritório Vivo (Fase 6)

### 12.1 Construção (`furniture.json`, lista `structures`)
* O tamanho do andar é fixo. Paredes e portas ficam nas **bordas** das células de 1 m, por isso não gastam espaço. Móveis não atravessam paredes e paredes não atravessam móveis.
* **Estruturas:** `wall_drywall`, `wall_brick`, `wall_glass`, `wall_divider` (baixa, não fecha a sala), `door_wood`, `door_glass`.
* As paredes internas são sempre desenhadas baixas (cerca de 1 m), para não esconder pessoas na câmera isométrica.
* A área de 3x3 em frente ao elevador e o terminal ao lado continuam livres: o jogo recusa a parede que os isolaria. Outras salas podem ficar sem acesso, mas o jogo avisa.
* Cada andar guarda móveis, paredes, portas e áreas no save.

### 12.2 Áreas (`areas.json`)
Uma área é um conjunto de células pintadas. Paredes não são obrigatórias, mas uma sala fechada rende um bônus pequeno. Mesas fora de qualquer área funcionam como antes.

| Área | `type_id` | Precisa de | Cargos que combinam | O que muda |
|---|---|---|---|---|
| Development | `development` | 1 mesa | Engineer, Architect, Data Scientist | Velocidade e qualidade técnica |
| Creative Studio | `creative` | 1 mesa, `drawing_board` ou `design_board` | Designer, Producer | Velocidade e qualidade de arte, texto, som e interface |
| Testing | `testing` | 1 mesa, `test_bench` ou `test_desk` | Engineer, Data Scientist, Designer | Remove bugs, inclusive durante o desenvolvimento |
| Research | `research` | 1 mesa, `research_bench` | Researcher, Data Scientist | Mais pontos de pesquisa |
| Marketing | `marketing` | 1 mesa, `campaign_board` ou `projector_screen` | Producer, Designer | Hype antes do lançamento e alcance de mercado depois |
| Server Room | `servers` | 1 rack | Architect, Engineer | Mais capacidade de computação |
| Break Area | `rest` | algo para cada necessidade | todos | Recupera as necessidades |

* **Situações:** sem acesso, incompleta, sem pessoas, lotada, atrasando o projeto, funcionando bem. Área incompleta vale como trabalho comum.
* **Vínculo:** automático por cargo. O jogador só fixa quem quiser: uma pessoa numa área, ou um departamento inteiro num tipo de área.
* **CEOs no piloto automático** montam a área de descanso sozinhos.

### 12.3 Necessidades (`staff_needs.json`)
* **`energy`, `food` e `fun`** caem durante o expediente. Abaixo do limite, a pessoa para, anda até um lugar livre na área de descanso do andar, se recupera e volta. Os horários são escalonados e só uma parte do time para ao mesmo tempo.
* Só os minutos trabalhados contam. Uma pessoa bem cuidada trabalha mais rápido, e isso compensa as pausas.
* **Desgaste (`strain`):** cresce quando uma necessidade fica crítica e cai quando tudo vai bem. Baixa o moral, faz o dia começar pior e pode levar a demissões. Sem descanso, passa de cerca de 30% em uma semana para quase 100% em três. Com descanso, leva perto de um mês para zerar.
* **Prazo de adaptação:** 5 dias para um escritório novo e 14 dias para saves antigos. Nesse período há avisos, mas nenhuma punição.
* **Departamentos** têm necessidades médias por andar. No mundo, pessoas visíveis se revezam nas pausas.

### 12.4 Móveis da Fase 6
* **Descanso (novos):** `beanbag`, `nap_pod`, `water_cooler`, `snack_machine`, `lunch_table`, `foosball_table`, `dart_board`, `fridge`, `snack_table`, `kitchen_counter`, `ping_pong_table`. Já existentes: `lounge_sofa`, `coffee_station`, `arcade_cabinet`.
* **Mesas (novas):** `test_desk`, `art_desk`, `sound_desk`, `support_desk`, `manager_desk`.
* **Equipamento (novos):** `design_board`, `projector_screen`, `office_printer`, `drawing_board`, `test_bench`, `research_bench`, `campaign_board`, `cooling_unit`.
* **Decoração (nova):** `floor_lamp`, `bookshelf`, `aquarium`, `neon_sign`, `big_cactus`, `archive_cabinet`, `recycling_bins`, `duck_statue`.
* **Arte:** todos os móveis, paredes e portas desta fase já têm modelo e imagem próprios. A folha das portas gira pelo nó `leaf`, e o ventilador de `cooling_unit` pelo movimento `spinz`.
* Um item novo com `"provisional": true` usa as formas simples de `parts`. Quando a arte chegar (`assets/models/<id>.glb` e `assets/art/furniture/<id>.png`), basta remover essa marca. Os testes listam os provisórios e continuam exigindo arte de todos os outros.

### 12.5 Onde o jogador vê tudo
* **No andar:** cada área mostra nome, situação e ícone de problema. Perto de uma pessoa aparecem o nome, a atividade e o que ela quer.
* **Página `Offices`:** andares, áreas, pessoas e departamentos. Decide no terminal do escritório e só mostra no celular.
* **Menu de testes (`F1`), linha `Office`:** cria descansos, cansa, desgasta e recupera a equipe, e encerra o prazo de adaptação.

---

## 13. Desenvolvimento com Bolinhas (Fase 7)

O produto nasce do trabalho das pessoas. Cada hora trabalhada vira **pontos** de um tipo, e cada bolinha na tela é uma parte desses pontos. Tudo é decidido em `src/core/`; a tela só mostra. Números em `data/project_points.json`.

### 13.1 Tipos de ponto
Cada prioridade do projeto produz um tipo. A bolinha usa `assets/art/orbs/orb_<tipo>.png`.

| Empresa | Prioridade → tipo |
|---|---|
| Games | Gameplay → `design`, Narrative → `story`, Engine → `engineering`, Art → `art`, Audio → `sound` |
| SaaS | UX → `design`, Backend → `engineering`, Frontend → `art`, AI & data → `data`, Security → `security` |
| Cloud | Virtualization → `architecture`, Networking → `engineering`, Security → `security`, Reliability → `reliability` |
| Data | Ingestion → `engineering`, Analytics → `data`, Compression → `architecture`, Privacy → `security` |
| AI | Model → `architecture`, Training data → `data`, Inference → `engineering`, Safety → `security` |

Em todas: `polish` (depois de pronto), `research` (pesquisadores), `marketing` (área de marketing) e `bug` (erros). `leadership` tem arte, mas não é usado nesta fase.

* **Arte:** se a imagem de um tipo não existir, o jogo desenha uma forma simples na cor dele.
* **Efeitos:** `orb_arrive` quando a bolinha chega ao projeto e `orb_bug_splat` quando um erro é corrigido. Bolinhas que juntam vários pontos são maiores.

### 13.2 De onde vêm os pontos
* Pontos da hora = horas produzidas × nível da pessoa para este projeto × `points_per_skill_hour`. Horas produzidas já contam necessidades, área, moral, escritório e tecnologia. Quem descansa não produz.
* Os pontos se dividem entre os tipos por: prioridade do projeto × momento do projeto × o que a pessoa sabe fazer. Um designer rende mais `design`; um engenheiro, mais `engineering`.
* **Bugs** surgem junto com o trabalho. Quanto menor o nível, mais bugs. A área de testes corrige durante o desenvolvimento, e o polimento corrige depois.
* O acerto é feito a cada 10 minutos do jogo nas empresas que o jogador dirige e que têm um produto em desenvolvimento ou atualização, de hora em hora nas demais (com CEO, sem produto ou só polindo), e por minuto no trabalho do fundador. Presença do jogador e velocidade do tempo não entram na conta.

### 13.3 Etapas e decisões
O prazo continua sendo `effort_hours`. Cada etapa puxa mais um grupo de tipos e oferece **uma decisão opcional**. Sem decisão, vale a primeira opção, que é neutra, e o trabalho segue. O começo de uma etapa avisa o jogador e interrompe só a atividade pessoal em andamento (como dormir ou trabalhar), igual aos outros avisos da empresa.

| Etapa | Parte | Opções |
|---|---|---|
| Concept | 0 a 25% | Follow the plan · Chase the bold idea · Borrow what works |
| Production | 25 a 75% | Keep a steady pace · Push the schedule · Review everything |
| Finishing | 75 a 100% | Finish as planned · Add one more feature · Cut what does not work |
| Polish | depois de pronto | Lançar ou continuar polindo |

* As opções mudam velocidade, pontos e bugs **dali em diante, só naquela etapa**. A escolha não pode ser desfeita.
* Decide-se na página `Projects`, no terminal do escritório ou no computador. O celular mostra, mas não decide. CEOs escolhem pela política da empresa (`stage_choices` em `executives.json`).

### 13.4 Qualidade
* **Nível do trabalho:** pontos ÷ horas feitas. Substitui a antiga média de habilidade, com o mesmo resultado quando as decisões são neutras.
* **Mistura:** a proporção real entre os tipos é comparada com a ideal do tipo de produto. Uma diferença pequena (`mix_tolerance`) é perdoada.
* **Polimento:** pontos de `polish` em relação ao tamanho do projeto, com o mesmo teto de antes.
* **Atualizações** também somam pontos. Pontos melhores rendem uma nota um pouco maior.

### 13.5 O que o jogador vê
* Bolinhas sobem de quem está trabalhando, no andar visitado, e voam até o projeto no painel. Quem trabalha fora da câmera mostra as suas na borda da tela. Ao carregar um save, elas mostram logo o último trabalho acertado. O fundador também solta as dele em casa, no café e no escritório.
* Cada bolinha vale um número inteiro de unidades. Com muita gente ou com o tempo acelerado, elas se juntam em bolinhas maiores. Há um limite de bolinhas visíveis e de bolinhas por segundo. O que não coube espera a próxima.
* O painel mostra etapa, pontos por tipo, bugs e prazo estimado. No painel, um ponto conta quando a bolinha dele chega; a página `Projects` mostra o total na hora. A barra de progresso cresce junto com as bolinhas. O painel acompanha o jogo em até um décimo de segundo, mesmo com o tempo parado. Quando o tempo é pulado, só o último acerto vira bolinhas. A página `Projects` mostra também o plano de cada tipo e a decisão da etapa.

### 13.6 Medição para a Fase 9
Comparação com a Fase 6, sem decisões de etapa, em 30 casos (cinco tipos de empresa, sozinho, com 8 e com 30 pessoas):

* **Prazos:** iguais em todos. **Bugs:** iguais nas equipes.
* **Nota de lançamento:** até cerca de 3 pontos de diferença, quase sempre para cima quando o fundador trabalha sozinho ou as prioridades não são as ideais.
* **Receita em 90 dias:** de −12% a +20%, por causa da nota.
* **Grupo grande após 4 anos:** caixa da maior empresa 5% acima.

## 14. Conversas e o Tutor (Fase 8)

O celular tem o aplicativo **Messages**. Nele ficam os contatos do jogador, e um deles é o **Uncle Sam**, o tutor. Regras em `src/core/`; textos, respostas, missões, condições e recompensas em `data/chat/` e `data/missions.json`. Guia de edição: `docs/guia_do_escritor.md`.

### 14.1 Contatos e mensagens
* Um personagem vira contato quando o jogador o conhece pessoalmente (`known_when`). Hoje conversam pelo celular: Bea, Otto, Priya, Max e Nia. Um aviso curto conta que há um contato novo.
* Cada contato tem histórico (até 120 mensagens), mensagens não lidas e, no máximo, uma conversa esperando resposta.
* As respostas usam o mesmo motor dos diálogos presenciais (`DialogueEngine`): confiança, habilidade mínima, marcações da história e efeitos valem igual nos dois lugares.
* Responder é pessoal, então funciona no celular. Uma mensagem pode dizer aonde ir, mas **nenhum efeito de conversa mexe na empresa**.

### 14.2 Ritmo
* Uma mensagem nova gera um aviso na tela, um som e um número no celular. Cada contato ocupa só um aviso; o mais novo substitui o anterior. Clicar no aviso abre a conversa.
* Amigos escrevem entre 9h e 20h, a partir do dia seguinte ao primeiro encontro, com pelo menos 3 dias entre uma conversa e outra, e só quando nenhuma conversa de amigo espera resposta.
* O tutor não segue essa espera, mas só escreve por causa de uma missão ou de algo que aconteceu: esgotamento, dívida pessoal ou empresa no vermelho.
* Com um computador do jogo aberto, o aviso espera o jogador levantar.

### 14.3 Uncle Sam
* Não tem corpo, não aparece no cenário e não está em `npcs.json`. Só existe na conversa.
* Escreve no primeiro minuto de um jogo novo e dá uma missão por vez. A ajuda pode ser dispensada e chamada de volta na própria conversa, quando o jogador quiser.
* **Textos provisórios:** todos os arquivos têm `"provisional": true`. Personalidade, passado e parentesco serão definidos pelo escritor.

### 14.4 Missões

| # | Missão | O que conta | Recompensa |
|---|---|---|---|
| 1 | Find paid work | aceitar um contrato | $40 |
| 2 | Work, then rest | 2 h de trabalho e 1 h de descanso | $40 |
| 3 | Deliver a contract | entregar um contrato | $60 |
| 4 | Get your own computer | ter um computador | $60 |
| 5 | Open a company | fundar uma empresa | $100 |
| 6 | Start a product | iniciar um produto e juntar 10 pontos; escolher como trabalhar na etapa é opcional | $100 |
| 7 | Launch it | lançar um produto | $150 |
| 8 | Get to know the city | conversar com alguém na rua e salvar o contato; ir a um encontro é opcional | $60 |
| 9 | An office and a first hire | andar, mesa e primeira contratação | $150 |
| 10 | Build a room | sala fechada com porta e uma área de trabalho | $150 |
| 11 | A place to rest | área de descanso completa | $150 |
| 12 | Give somebody a place | fixar uma pessoa em uma área | $150 |

* O produto vem antes do escritório porque o fundador consegue lançar o primeiro sozinho, e o aluguel depende de dinheiro da empresa.
* **Dinheiro pessoal:** toda recompensa vai para a carteira do jogador, e o texto diz isso. As missões 5, 7 e 9 explicam o que sai da carteira pessoal e o que sai da empresa.
* **Feito antes conta:** a condição olha o estado do jogo, não a ordem. Uma missão já cumprida termina na hora, com a recompensa.
* **Nada trava:** um passo cumprido fica cumprido, há passos opcionais, qualquer missão pode ser pulada (sem recompensa) e o jogo nunca espera uma missão.
* A missão atual e o próximo passo ficam na tela do mundo, ao lado do celular aberto e embaixo do monitor dos computadores do jogo.

### 14.5 Saves
* Formato 5. Guarda contatos, histórico, não lidas, conversa aberta, missões e passos. Avisos na tela não são guardados.
* **Save antigo no começo do jogo:** o tutor se apresenta e continua de onde o jogador está. O que já foi feito conta, sem pagar recompensa.
* **Save avançado** (produto lançado, escritório ou mais de uma empresa): uma mensagem curta, sem missão na tela. O jogador pode pedir a lista se quiser, e o começo já aparece como feito.
* Se o escritor apagar uma missão, um contato ou uma conversa, o save continua abrindo: o histórico fica e as referências quebradas somem.

## 15. A Cidade Aberta

As duas ruas retas deram lugar a uma cidade só, **Silicon Bay**, com cerca de 140 por 130 metros. Dá para ir a pé de qualquer ponto a qualquer outro sem tela de carregamento.

### 15.1 Regiões

| Região | O que tem |
|---|---|
| Silicon Row | apartamento, café, Techware, universidade e os primeiros escritórios |
| Old Town | praça do relógio, feira e casas |
| Kernel Park | parque central com lago, fonte e parquinho |
| Apex Financial Core | banco, Apex Monolith e a praça do coração |
| Pixel Quarter | fliperama, Pixel Hall, calçadão, praia e píer |
| PowerGrid Park | datacenter, galpões e porto |

### 15.2 Regras
* **Planta em dados:** ruas, prédios, portas, objetos, carros e pedestres ficam em `data/city_map.json`. `CityMap` (core) lê a planta e `CityLocation` monta a cena. Coordenadas: `[leste, sul, giro, escala]`.
* **Andar:** `Shift` corre na cidade. `Q` e `R` giram a câmera um quarto de volta, e a roda do mouse aproxima. Interiores mantêm a vista fixa e o passo normal.
* **Nada esconde o fundador:** o que fica entre ele e a câmera se torna transparente.
* **Carros** seguem circuitos, mantêm distância e freiam para quem está na rua. **Pedestres** andam em rotas fixas. A quantidade dos dois muda com a hora.
* **Viagem:** o metrô liga quatro estações; o táxi para em qualquer lugar conhecido. A página `Travel` mostra o mapa com a posição do jogador.
* **Regiões** têm nome na tela e contam para o preço da viagem, mas não são cenas separadas.

### 15.3 Saves
* Formato 6. Quem salvou em uma das ruas antigas aparece em um ponto livre da cidade. Quem salvou em um interior fica onde estava.

### 15.4 Testes
* `test_city.gd` confere a planta: nada se sobrepõe nem invade a rua, e toda porta, ponto de personagem e rota pode ser alcançada a pé. Rode depois de qualquer mudança em `city_map.json`.

## 16. Pessoas, Contatos e Comunidades

### 16.1 Gestos
* Os gestos ficam em `data/animations.json` e entram no rig em tempo de jogo (`RigAnimations`). A cena do rig não muda.
* Correr, acenar, rir, aplaudir, comemorar, usar o celular, olhar em volta, espreguiçar, pensar, ouvir, apresentar, dançar e sentar.
* `Z`, `X`, `C` e `V` fazem o fundador acenar, comemorar, dançar e rir. Quem está perto responde. Nos diálogos, quem fala gesticula e o outro lado escuta.

### 16.2 Moradores
* 36 moradores com nome, profissão, personalidade e comunidade andam pela cidade (`data/people.json`). A mesma pessoa tem sempre as mesmas habilidades.
* Um balão sobre a cabeça mostra quem é: desconhecido, conhecido, contato ou funcionário. Ao chegar perto, a pessoa para e olha para o fundador.
* As conversas são montadas por `PeopleTalk` a partir de `data/people_talk.json`. Cada assunto rende confiança uma vez por dia. Piada agrada só a algumas personalidades, e falar de trabalho pede habilidade.

### 16.3 Contatos
* Com 10 de confiança a pessoa dá o número. O app **Contacts** mostra habilidades, salário, comunidade e onde encontrá-la, e permite mandar um oi, marcar um encontro no parque e remover.
* O tamanho da rede dá nível e melhora os contratos.

### 16.4 Contratar na rua
* Quem confia o bastante (20 para júnior até 60 para principal) aceita uma proposta cara a cara ou na página **Staff** em um computador. Não há taxa de recrutamento, e quem negocia bem paga menos.
* Valem as regras de sempre: é preciso ter empresa e mesa livre. Demitir custa confiança.

### 16.5 Comunidades e encontros
* Seis comunidades se reúnem a cada nove dias, cada uma no seu lugar e horário (`data/community_events.json`). O palco é montado na cidade, e os membros vão até lá.
* No encontro o fundador escolhe atividades que gastam tempo e energia e rendem experiência, reputação, pessoas novas e reconhecimento. Quatro níveis: Newcomer, Regular, Insider e Pillar.
* O app **Events** mostra a agenda, o mapa do dia, lembretes e o metrô.

### 16.6 Saves e testes
* O formato continua 6. Saves anteriores abrem sem contatos e com as comunidades no começo.
* `test_people.gd` e `test_communities.gd`. `test_city.gd` confere se todo lugar de encontro está livre e se nenhuma rota atravessa objetos.

---

## 17. Vendas por Hora e Relatório do Dia

### 17.1 Vendas (`project_rules.json`, `sales_day` e `sales_chart`)

* **Por hora de verdade:** `ProjectEngine.sell_hour` vende a parte de cada hora e o dinheiro entra na empresa na mesma hora. `hour_weights` diz quanto do dia cabe em cada hora. A soma das 24 horas é igual à venda do dia inteiro.
* **Lançamento no meio do dia:** o dia inteiro de vendas cabe nas horas que restam.
* **Custos:** hospedagem e custos da equipe também entram por hora no projeto. O custo da equipe e a capacidade dos servidores são medidos uma vez por dia.
* **Gráfico (`SalesHistory`):** horas nos 3 primeiros dias, dias até o 28º, depois semanas. O vermelho na base da coluna é o custo do período; acima dele, âmbar ainda paga o projeto e verde é lucro. Produtos de saves antigos ficam em semanas, para não esconder o histórico.

### 17.2 Relatório (`DayReportEngine`, `day_report.json`)

* **Fechamento:** à meia-noite, depois de todo o dinheiro do dia. No último dia do mês, só depois das contas mensais.
* **Resultado x caixa:** o resultado cobra de cada dia 1/30 das contas mensais. O caixa mostra só o que entrou e saiu. Investimentos, dividendos e imóveis (`transfer_reasons`) mudam o caixa, mas não são lucro nem prejuízo.
* **Na tela:** abre à meia-noite e pausa o jogo, inclusive durante sono e trabalho. Uma rotina de vários dias não é interrompida: os dias aparecem somados no fim. Pode ser desligado no próprio relatório ou nas configurações.
* **Celular, página Reports:** o dia até agora e os últimos 30 dias.
* **Novo motivo de dinheiro:** conta como receita ou custo. Se for só transferência, acrescente-o a `transfer_reasons`.
