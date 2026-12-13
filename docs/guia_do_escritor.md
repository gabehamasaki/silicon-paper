# Guia do escritor: conversas e missões

Você muda a história editando arquivos de texto, sem programar. Os textos do jogo são em **inglês**. Tudo o que existe hoje é **provisório** e pode ser trocado à vontade.

## Onde fica cada coisa

| Arquivo | O que tem |
|---|---|
| `data/chat/config.json` | contatos (nome, papel, cor), ritmo das mensagens e frases gerais |
| `data/chat/conversations/uncle_sam.json` | tudo o que o Uncle Sam conversa |
| `data/chat/conversations/<contato>.json` | conversas dos outros contatos |
| `data/missions.json` | missões, passos e recompensas, na ordem em que aparecem |

Quando um texto estiver pronto, troque `"provisional": true` por `false` no alto do arquivo. É só um lembrete para a equipe; o jogo não muda.

## Exemplo: uma conversa nova

Uma conversa é feita de **partes** (`nodes`). Cada parte tem mensagens e, se quiser, respostas. Cada resposta leva a outra parte.

```json
{
  "conversation_id": "bea_rainy_day",
  "when": { "flag": "met_bea", "at_least": { "day": 10 } },
  "start": "rain",
  "nodes": {
    "rain": {
      "messages": ["It is raining, {founder}. The cafe smells like wet laptops."],
      "choices": [
        { "text": "I will bring a towel.", "next": "towel", "effects": { "trust": 2 } },
        { "text": "Close the windows.", "next": "windows" }
      ]
    },
    "towel": { "messages": ["Bring two.", { "sticker": "coffee" }] },
    "windows": { "messages": ["They are walls, not windows. But thank you."] }
  }
}
```

1. Abra `data/chat/conversations/bea_brewster.json`.
2. Cole o bloco dentro da lista `conversations`, com uma vírgula separando do anterior.
3. Rode a verificação (veja o fim deste guia).

Uma parte sem `choices` encerra a conversa. Sem `when`, a conversa só começa se algo no jogo chamar por ela. Cada conversa acontece uma vez por jogo.

## Exemplo: uma missão nova

```json
{
  "mission_id": "two_contracts",
  "title": "One more for the road",
  "messages": ["One contract is luck. Two are a habit."],
  "steps": [
    { "step_id": "deliver", "text": "Deliver two contracts in total.", "when": { "at_least": { "contracts_completed": 2 } } }
  ],
  "done_messages": ["A habit, then."],
  "reward": { "cash": 50 }
}
```

* `messages` aparece quando a missão começa; `done_messages`, quando termina.
* O texto do passo fica na tela o tempo todo: escreva **uma ou duas frases curtas**, dizendo o que fazer e onde.
* `"optional": true` em um passo quer dizer "ajuda, mas não é preciso". Pelo menos um passo tem que ser obrigatório.
* A recompensa em `cash` vai para o dinheiro **pessoal** do jogador.
* Para mudar a ordem, mude a posição na lista.

## Condições (`when`)

Tudo o que estiver em um `when` precisa ser verdade ao mesmo tempo.

| Escreva | Quer dizer |
|---|---|
| `"at_least": { "companies": 1 }` | pelo menos |
| `"at_most": { "personal_cash": 100 }` | no máximo |
| `"flag": "met_bea"` / `"not_flag"` | aconteceu / não aconteceu em um diálogo |
| `"at_location": "interior_byte_and_brew"` | o jogador está nesse lugar |
| `"trust": { "npc_bea_brewster": 30 }` | confiança mínima de um personagem |
| `"mission_done": "first_contract"` | a missão acabou ou foi pulada |
| `"conversation_done": "bea_quiet_desk"` | a conversa já terminou |
| `"help": true` | o jogador quer a ajuda do tutor |
| `"any": [ {...}, {...} ]` | basta uma delas |
| `"not": {...}` | o contrário |

**Números que você pode usar:** `day`, `hour`, `personal_cash`, `reputation`, `stress`, `energy`, `burned_out`, `computer`, `contracts_active`, `work_hours`, `rest_hours`, `companies`, `lowest_company_cash`, `offices`, `desks`, `employees`, `rooms`, `work_areas`, `break_areas`, `pinned_people`, `projects`, `product_points`, `stage_choices`, `products_finished`, `group`, `mission_active`.

**Contadores da carreira:** `contracts_completed`, `freelance_income`, `outstanding_contracts`, `hardware_bought`, `trips_taken`, `companies_founded`, `people_hired`, `products_launched`, `great_launches`, `awards_won`, `holdings_chartered`, `buildings_bought`, `autopilots_enabled`, `company_techs`, `patents_filed`, `funding_rounds`, `ipos_done`, `rivals_acquired`.

## Efeitos de uma resposta (`effects`)

`trust` (confiança, só para quem tem `npc_id`), `cash`, `reputation`, `stress`, `perk_points`, `xp` (por exemplo `{ "negotiation": 20 }`), `set_flag` (guarda que algo aconteceu) e `help` (`on`, `off` ou `skip_mission`). Conversas nunca decidem pela empresa.

Uma resposta também pode exigir algo: `"min_trust": 30`, ou `"skill": "negotiation", "min_skill": 15`. Ela aparece bloqueada até lá. Com `when`, ela some enquanto a condição não vale.

## Palavras que o jogo troca

`{founder}` nome do jogador, `{company}` empresa atual, `{cash}` dinheiro pessoal, `{company_cash}` dinheiro da empresa.

**Figurinhas:** `coffee`, `duck`, `fine`, `hug`, `ship`, `sleep`.

## Contato novo

Acrescente-o em `contacts`, no `config.json`, e crie um arquivo com o mesmo `contact_id` em `conversations`. Use `"pace": "friend"` para quem escreve de vez em quando. `known_when` diz quando ele entra na agenda. Sem `picture`, o jogo mostra as iniciais sobre a cor do contato. `menu_id` é opcional: é a conversa com as perguntas que o jogador pode fazer a qualquer hora, como a `sam_menu`.

## Cuidados

* Não troque um `conversation_id` ou `mission_id` já publicado: para quem tem save, ele conta como novo.
* Nada de marcas reais. Nomes inventados ficam em `data/parody_registry.json`.
* Aspas e vírgulas contam. Um arquivo com erro impede o jogo de ler aquela parte.

## Verificação

Na pasta do projeto, trocando `godot` pelo caminho do executável de console do Godot, se for preciso:

```powershell
godot --headless --path . --script res://tools/check_story.gd
```

A resposta é **The story files are fine.** ou uma lista dizendo o arquivo, o lugar e o erro. Depois, comece um jogo novo: missões e conversas novas aparecem também em saves existentes.
