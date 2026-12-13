# Como testar a Fase 7: desenvolvimento com bolinhas

Tempo: uns 20 minutos. Anote o número do passo quando algo sair diferente do esperado.

**Teclas:** `WASD` anda, `E` interage, `Tab` abre o celular, `B` abre e fecha a construção, `F1` abre o menu de testes (ele só existe ao rodar pelo editor), `Esc` fecha ou pausa. A velocidade do tempo fica nos botões do alto da tela.

**Como ler as bolinhas:** cada cor e símbolo é um tipo de ponto. A bolinha sai de quem trabalhou e voa até o número dela no painel da direita. Uma bolinha maior vale mais pontos. Bolinha vermelha é um bug que entrou no produto.

## A. Sozinho, em casa

1. Comece um jogo novo. Em casa, aperte `F1`, clique em **Give computer** e, na linha **Your cash**, clique em **+$100,000**. Feche com `F1`.
2. Chegue à mesa, aperte `E` e escolha **Use the computer**. Na página **Company**, funde uma empresa de games.
3. Na página **Projects**, clique em **New Project**.
   **Esperado:** cada prioridade mostra a bolinha do tipo de ponto que ela produz.
4. Escolha um projeto pequeno e inicie. Feche, aperte `E` na mesa e, embaixo do nome do projeto, escolha o trabalho mais longo.
   **Esperado:** bolinhas sobem do seu personagem e voam até o painel. Lá aparecem a etapa (**Concept**), o prazo estimado e um número por tipo, que sobe quando a bolinha chega.
5. Pare de trabalhar e espere alguns segundos.
   **Esperado:** nenhuma bolinha nova.
6. Repita um trabalho no computador do **Byte & Brew** (com `F1`, linha **Go to**, ou a pé).
   **Esperado:** as bolinhas também sobem no café.

## B. Etapas e decisões

7. No computador de casa, abra **Projects**.
   **Esperado:** uma barra por tipo de ponto, comparada com o que o plano pede, e três formas de trabalhar na etapa, com o efeito de cada uma em velocidade, pontos e bugs.
8. Em **Chase the bold idea**, clique em **Choose**.
   **Esperado:** a escolha fica registrada e os botões somem.
9. Abra o celular com `Tab` e entre em **Projects**.
   **Esperado:** mostra os mesmos números, sem deixar decidir nada.
10. Com `F1`, linha **Project**, clique em **Next stage**.
    **Esperado:** um aviso de nova etapa (**Production**) e, no computador, três opções novas. Se você não escolher, o trabalho segue como planejado.
11. Clique em **Next stage** mais duas vezes.
    **Esperado:** o produto chega ao polimento. Trabalhar nele agora gera bolinhas douradas de **Polish** e corrige bugs.
12. Lance o produto.
    **Esperado:** dá para lançar o primeiro produto sem escritório nem funcionários.

## C. A equipe no escritório

13. No menu, carregue **Playtest: running group**. Você aparece no **Fine House**, Floor 1, às 10h, com 8 pessoas trabalhando em **Polite Corridor**.
    **Esperado:** em poucos segundos as bolinhas sobem das pessoas nas mesas. Tipos diferentes saem de pessoas diferentes. As de quem está fora da câmera surgem na borda da tela; ande até as mesas para ver as pessoas.
14. Aperte `F1`, na linha **Office**, clique em **Make staff tired** e feche.
    **Esperado:** quem levanta para descansar para de soltar bolinhas e volta a soltar quando senta de novo.
15. Passe de 1x para as velocidades maiores.
    **Esperado:** as bolinhas ficam maiores, em vez de virarem uma nuvem.
16. Espere dar 17h.
    **Esperado:** todos saem e as bolinhas param. O último trabalho do dia aparece na manhã seguinte.
17. Saia do prédio, espere algumas horas de expediente e volte.
    **Esperado:** o progresso continuou sem você.

## D. Outra empresa, com a decisão na sua mão

18. Com `F1`, vá ao **Byte Incubator Annex**, **Floor 1**, e use o terminal ao lado do elevador.
    **Esperado:** em **Projects**, o produto **Guess Who Clicked Twice** está em **Concept**, com tipos de ponto próprios de uma empresa de dados, e você pode decidir como trabalhar.
19. Com `F1`, na linha **Project**, clique em **Bugs +10**.
    **Esperado:** o número de bugs sobe no painel. Uma área de testes ou o polimento os corrige, com um pequeno estouro na tela.

## E. Andar cheio e salvar

20. Carregue **Playtest: big tech** e vá ao **Apex Monolith Skyscraper**, **Floor 1**. Experimente as velocidades maiores.
    **Esperado:** no máximo 40 bolinhas e efeitos ao mesmo tempo, sem travadas e sem esconder as pessoas.
21. Salve, volte ao menu e carregue.
    **Esperado:** pontos, etapa e decisões continuam iguais.
22. Se tiver um save seu de antes desta versão, carregue-o.
    **Esperado:** ele abre, e o projeto em andamento continua de onde estava, já com pontos.

## Para me contar

- O ritmo e o tamanho das bolinhas agradam? Elas cansam depois de alguns minutos?
- O som incomoda?
- Dá para entender cada tipo só pelo símbolo?
- As decisões de etapa parecem uma escolha de verdade?

## Atalhos do `F1` (linha **Project**, sempre na empresa controlada)

| Botão | O que faz |
|---|---|
| Next stage | Trabalha até a próxima etapa |
| Finish development | Termina o desenvolvimento de uma vez |
| Bugs +10 | Acrescenta bugs ao projeto |
| Fix all bugs | Remove todos os bugs |

O ritmo, o tamanho e o limite das bolinhas ficam em `data/project_points.json`, na parte `orbs`.
