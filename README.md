<p align="center">
  <img src="assets/art/branding/logo.png" alt="Logo do Silicon Paper" width="160">
</p>

<h1 align="center">Silicon Paper</h1>

<p align="center">Todo império começa com uma pessoa cansada e um laptop.</p>

Silicon Paper é um RPG de negócios e simulador de vida no mundo da tecnologia, feito em Godot 4. Você começa sozinho, fazendo freelas num café, e pode terminar no comando de um grupo com várias empresas, um arranha-céu e ações na bolsa. O cenário é 3D, e os personagens são 2D, animados em tempo real.

Os textos do jogo estão em inglês. O projeto está em desenvolvimento.

## O que dá para fazer

- **Viver como fundador:** cuide de energia, foco e estresse, evolua habilidades, converse com os moradores e aceite contratos.
- **Montar o escritório:** alugue ou compre andares, posicione os móveis e contrate a equipe.
- **Lançar produtos:** crie jogos, SaaS, nuvem, dados e IA, encare a crítica e dispute os prêmios do ano.
- **Construir um grupo:** tenha várias empresas, compre prédios inteiros e contrate CEOs que tocam o negócio por você.
- **Pesquisar:** desbloqueie tecnologias e escolha entre patente, código aberto e segredo.
- **Enfrentar o mercado:** capte investimento, abra o capital, compre rivais e lide com o antitruste.
- **Crescer sem limite:** andares lotados viram departamentos, e o metrô e o táxi encurtam o caminho.

Todas as marcas do jogo são paródias.

## Como jogar

Baixe a versão mais recente na página de [releases](https://github.com/gabehamasaki/silicon-paper/releases), extraia o arquivo e abra o `SiliconPaper`. Há versões para Windows e Linux de 64 bits.

O executável não tem assinatura digital, então o Windows pode mostrar um aviso na primeira vez que você abrir.

## Como rodar pelo código

Você precisa do [Godot 4.8](https://godotengine.org/download), a versão usada no desenvolvimento.

1. Clone o repositório:

   ```bash
   git clone https://github.com/gabehamasaki/silicon-paper.git
   ```

2. No Godot, clique em **Import** e escolha o arquivo `project.godot`.
3. Espere a importação dos recursos e aperte **F5**.

## Controles

| Tecla | Ação |
|---|---|
| WASD, setas ou clique | Andar |
| Shift | Correr na cidade |
| Q e R | Girar a câmera na cidade |
| Roda do mouse | Aproximar ou afastar na cidade |
| E | Interagir e conversar |
| Z, X, C e V | Acenar, comemorar, dançar e rir |
| Tab | Abrir o celular |
| B | Mobiliar o andar |
| M | Viajar de metrô ou táxi |
| Esc | Pausar, salvar e ajustar |
| F1 | Menu de debug, só em versões de desenvolvimento |

Para conhecer o jogo avançado sem jogar horas, abra **Load Game** e carregue um dos saves **Playtest**.

## Testes

Os testes rodam sem abrir janela e incluem dez anos simulados de um grupo grande. Troque `godot` pelo caminho do executável, se ele não estiver no PATH.

```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/run_headless_tests.gd
```

O comando termina com código `0` quando tudo passa. A importação só é necessária na primeira vez ou depois de criar scripts novos.

## Como lançar uma versão

1. Escreva as mudanças no [CHANGELOG.md](CHANGELOG.md), numa seção com o número da versão, como `## [1.0.0]`, e envie para a `main`.
2. Crie e envie a tag. Criar a release pelo site do GitHub, com uma tag nova, tem o mesmo efeito.

   ```bash
   git tag v1.0.0
   git push origin v1.0.0
   ```

O GitHub testa o jogo, gera os executáveis e publica a release com o texto do changelog. Se algum teste falhar, os executáveis não são publicados. Sem uma seção no changelog, a descrição lista os commits desde a versão anterior.

## Organização

| Pasta | Conteúdo |
|---|---|
| `src/core` | Regras do jogo, sem nada visual |
| `src/world` | Cenário, personagens, câmera e som |
| `src/ui` | Menus, painéis e interface |
| `data` | Economia, diálogos e catálogos em JSON |
| `assets` | Arte, áudio e tema |
| `tests` | Testes automatizados |
| `tools` | Geração de áudio e de saves de teste |
| `prepared_saves` | Saves prontos para testar o jogo |

O [GDD.md](GDD.md) descreve o design completo, e o [CLAUDE.md](CLAUDE.md) reúne as regras de código. As principais: código em inglês, tipagem estrita e nenhum número da economia fora de `data`.

## Créditos

Os ícones em `addons/at-icons` são do pacote AT Icons, de Valentin Fossati e colaboradores, sob a [licença MIT](addons/at-icons/LICENSE.txt).
