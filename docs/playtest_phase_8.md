# Como testar a Fase 8: conversas e o Uncle Sam

Tempo: uns 20 minutos. Anote o número do passo quando algo sair diferente do esperado.

**Teclas:** `WASD` anda, `E` interage, `Tab` abre o celular, `B` abre a construção, `F1` abre o menu de testes (só ao rodar pelo editor), `Esc` volta ou pausa.

Os textos são provisórios. Aqui interessa se as mensagens chegam, cabem na tela e ajudam.

## A. Primeiro contato

1. Comece um jogo novo.
   **Esperado:** em segundos, um aviso do **Uncle Sam** à esquerda, um número vermelho no celular e, no alto à direita, o cartão **Find paid work** com o próximo passo.
2. Clique no aviso ou no cartão.
   **Esperado:** o celular abre na conversa, na mensagem mais nova. O cartão da missão aparece ao lado do celular.
3. Responda **Please do.**
   **Esperado:** sua resposta e a dele aparecem na hora.
4. Aperte `Esc` três vezes.
   **Esperado:** lista de contatos, tela inicial do celular e, por fim, o celular guardado. O número vermelho sumiu.

## B. Trabalhar e descansar

5. Vá ao **Byte & Brew**.
   **Esperado:** o cartão passa para o passo seguinte ao entrar.
6. Na mesa de coworking, aperte `E`, escolha **Use the computer** e aceite um contrato.
   **Esperado:** embaixo do monitor há uma faixa com a missão. Ao aceitar, ela muda para **Work, then rest** na hora. Ao levantar, chega o aviso, e sua carteira ganhou $40.
7. Trabalhe 2 horas e descanse 1 hora em casa.
   **Esperado:** cada parte é marcada quando termina, e a missão acaba.

## C. Computador e empresa

8. Com `F1`, clique em **Finish contract** e depois em **+$10,000** na linha **Your cash**. Compre um computador na **Techware**.
   **Esperado:** a entrega termina uma missão e a compra termina outra, cada uma com a recompensa na sua carteira.
9. Leia as mensagens sobre dinheiro e funde uma empresa em um computador.
   **Esperado:** fica claro que o dinheiro usado saiu da sua carteira e agora é da empresa. A mensagem seguinte mostra os dois valores, iguais aos da tela.

## D. Produto, escritório e equipe

10. Inicie um projeto pequeno e trabalhe nele até ter 10 pontos de algum tipo. Use `F1` em **Finish development** para adiantar e lance o produto.
    **Esperado:** a missão **Start a product** termina com os pontos, e **Launch it** termina no lançamento.
11. Com `F1`, dê dinheiro à empresa (**Company cash**). Alugue um andar, coloque uma mesa e contrate alguém.
    **Esperado:** cada passo é marcado na hora, até com a construção aberta.
12. Feche uma sala com paredes, sem porta.
    **Esperado:** o passo da sala **não** é marcado. Coloque uma porta e ele é.
13. Pinte uma área de trabalho, depois use **Set up a break area** e, no terminal, em **Offices**, troque **Any seat** por uma área para uma pessoa.
    **Esperado:** as últimas missões terminam, o cartão some da tela e, em até uma hora do jogo, ele se despede.

## E. Dispensar a ajuda

14. Comece outro jogo novo e responda **I have done this before.**
    **Esperado:** o cartão some e ele não escreve mais.
15. Aceite um contrato. Depois abra a conversa, clique em **Write a message** e em **I could use your help again.**
    **Esperado:** ele volta já na missão seguinte, porque o contrato contou.
16. Clique em **Write a message** e em **Skip this mission.**
    **Esperado:** a missão fica como **Skipped**, sem recompensa, e a próxima começa.

## F. Outros contatos

17. Fale com a **Bea** no Byte & Brew.
    **Esperado:** um aviso de contato novo, e ela aparece em **Messages**.
18. Com `F1`, avance um dia de cada vez, até três vezes.
    **Esperado:** chega uma mensagem dela, entre 9h e 20h. Responda e veja que mais ninguém escreve nos três dias seguintes.

## G. Saves

19. Salve com uma conversa sem resposta, volte ao menu e carregue.
    **Esperado:** mesmas mensagens, mesma pergunta aberta e mesma missão, sem avisos repetidos.
20. Carregue **Playtest: running group**.
    **Esperado:** uma mensagem curta do Uncle Sam e nenhuma missão na tela. Carregue também um save seu, de antes desta versão.

## H. Para olhar com atenção

Nada disto foi visto em uma tela, só medido por testes:

21. Balões, cartões de missão e botões de resposta: texto cortado, encostado na borda ou fora do balão.
22. Número vermelho no celular da tela do mundo: no lugar certo, sem cobrir texto.
23. Cartão da missão: não atrapalha a lista de empresas nem a construção.
24. Faixa embaixo do monitor: legível e alinhada.
25. Avisos: se chegam demais ou passam rápido demais, diga qual.
