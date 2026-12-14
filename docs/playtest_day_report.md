# Como testar as vendas por hora e o relatório do dia

Tempo: uns 15 minutos. Anote o número do passo quando algo sair diferente do esperado.

## A. Gráfico por hora

1. Abra **Load Game** e carregue **Playtest: running group**.
   **Esperado:** os produtos que já vendiam mantêm o gráfico em semanas.
2. Lance o produto que espera lançamento, pelo terminal do escritório da empresa dele, e deixe passar uma hora.
   **Esperado:** aparece a primeira coluna e um valor terminado em **today**.
3. Deixe passar mais algumas horas.
   **Esperado:** uma coluna nova por hora. O dinheiro da empresa sobe junto.
4. Pare o mouse sobre o produto.
   **Esperado:** vendas, custos e lucro ou prejuízo de hoje e de ontem.
5. Passe do 3º dia depois do lançamento.
   **Esperado:** as colunas viram dias.

## B. Relatório

6. Espere a meia-noite.
   **Esperado:** o jogo pausa e abre o relatório, com lucro ou prejuízo no topo e cada empresa separada do seu bolso.
7. Use **Day before** e **Day after**, e feche com `Enter`.
   **Esperado:** o tempo volta a andar.
8. Vá dormir antes da meia-noite.
   **Esperado:** o relatório abre à meia-noite, e o sono continua depois que você fecha.
9. Comece uma rotina de 7 dias.
   **Esperado:** nada interrompe à meia-noite. No fim, um relatório só soma todos os dias.
10. Abra o celular com `Tab` e toque em **Reports**.
   **Esperado:** o dia até agora e a lista dos dias anteriores.
11. Desligue **Show at midnight** no relatório e espere outra meia-noite.
   **Esperado:** nada abre. Para religar, use Esc, **Settings**, **Day report at midnight**.

## C. Save

12. Salve no meio do dia, carregue e espere a meia-noite.
   **Esperado:** o relatório conta o dia inteiro.
