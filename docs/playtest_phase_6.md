# Como testar a Fase 6: o escritório vivo

Tempo: uns 20 minutos. Anote o número do passo quando algo sair diferente do esperado.

**Teclas:** `WASD` anda, `E` interage, `B` abre e fecha a construção, `R` gira o móvel, `Tab` abre o celular, `F1` abre o menu de testes (ele só existe ao rodar pelo editor), `Esc` fecha ou pausa.

## A. Escritórios prontos para visitar

1. No menu inicial, carregue **Playtest: running group**.
   **Esperado:** você aparece no **Fine House**, Floor 1, com 8 pessoas. Há uma sala de vidro para desenvolvimento, um estúdio de criação fechado, testes, marketing e uma área de descanso.
2. Use o terminal ao lado do elevador com `E` e abra a página **Offices**.
   **Esperado:** nenhuma área com problema. Cada pessoa mostra o que está fazendo e suas necessidades.
3. Aperte `F1` e, em **Go to**, escolha **VoltVault Industrial Facility**. No saguão, use o elevador com `E` e vá ao **Floor 1**.
   **Esperado:** a sala de servidores é fechada por paredes de tijolo, e uma das 5 pessoas cuida dela.

## B. Paredes, portas e móveis

Com `F1`, vá ao **Silicon Tower**, **Floor 1**. Este andar só tem 5 mesas, e montar o resto é com você. O terminal avisa que falta a área de descanso, com 14 dias de prazo.

4. Aperte `B`. Em **Walls**, escolha **Drywall** e arraste na diagonal para cercar um espaço vazio.
   **Esperado:** aparece uma prévia com o preço e, ao soltar, uma sala inteira.
5. Olhe o texto amarelo no alto da barra.
   **Esperado:** se houver mesas dentro da sala, ele avisa que não há como entrar.
6. Em **Doors**, escolha **Wooden Door** e clique em uma das paredes.
   **Esperado:** a parede vira porta e o aviso some.
7. Tente construir uma parede na frente do elevador.
   **Esperado:** o jogo recusa e explica o motivo.
8. Clique em **Move**, clique em um móvel e depois em outro lugar. Com o botão direito, venda uma parede.
   **Esperado:** mover é grátis e a venda devolve metade do preço.
9. Cerque o próprio personagem com paredes e saia com `B`.
   **Esperado:** o personagem volta para o elevador, sem ficar preso.

## C. Áreas com função

10. Com `B` aberto, vá em **Areas**, escolha **Development** e arraste sobre as mesas. Dentro de uma sala fechada, basta um clique.
    **Esperado:** o chão ganha a cor da área, com nome e situação.
11. Marque **Testing** em outro canto, sem colocar nada lá.
    **Esperado:** a área aparece como incompleta e diz o que falta. Ela se completa com um **Testing Desk** (aba **Desks**).
12. No terminal, em **Offices**, escolha a área de uma pessoa na lista ao lado do nome dela.
    **Esperado:** ela passa a trabalhar na área escolhida. Se não houver lugar, a página avisa.
13. Aperte `Tab` e abra **Offices** no celular.
    **Esperado:** mostra o mesmo, mas sem deixar mudar nada.

## D. Pausas e descanso

14. Com `B` aberto, em **Areas**, clique em **Set up a break area**.
    **Esperado:** surge um canto de descanso completo onde houver espaço.
15. Saia da construção. Com o relógio entre 9h e 16h, aperte `F1` e clique em **Make staff tired** (linha **Office**). Feche e espere alguns segundos.
    **Esperado:** algumas pessoas se levantam, andam pela porta, descansam com um ícone sobre a cabeça e voltam para a mesa. Nem todas saem ao mesmo tempo.
16. Chegue perto de uma pessoa.
    **Esperado:** aparecem o nome, a atividade e, se for o caso, o que ela quer.
17. Espere dar 17h.
    **Esperado:** todos vão embora pelo elevador e voltam às 9h do dia seguinte.

## E. O que acontece sem descanso

18. Com `F1`, vá ao **Byte Incubator Annex**, **Floor 1**. Ele também não tem área de descanso. Abra o terminal, para que esta passe a ser a empresa controlada, e feche.
19. Aperte `F1`, clique em **End adaptation time** e depois em **+7 days**.
    **Esperado:** há um alerta de que as pessoas não têm onde descansar. Em **Offices**, o desgaste (**Strain**) subiu para perto de 30%.
20. Pule mais **+30 days**.
    **Esperado:** o desgaste chega perto de 100% e o moral cai bastante, para perto de 20. Abaixo disso, pessoas podem se demitir.
21. Construa a área de descanso e pule **+7 days**, depois **+30 days**.
    **Esperado:** o desgaste começa a cair na primeira semana e some em cerca de um mês. O moral volta.

## F. Escritório cheio e salvar

22. Carregue **Playtest: big tech** e vá ao **Apex Monolith Skyscraper**, **Floor 1**.
    **Esperado:** 36 pessoas no andar, sem travadas, em salas e áreas de desenvolvimento, criação, testes, marketing e descanso. No **Floor 2** há só mesas e o descanso que o CEO automático montou sozinho. O **Floor 3** está vazio.
23. Salve, volte ao menu e carregue.
    **Esperado:** paredes, portas, áreas e vínculos continuam iguais.

## Atalhos do `F1` (linha **Office**, sempre na empresa controlada)

| Botão | O que faz |
|---|---|
| Break areas everywhere | Cria o descanso nos andares em que ele falta |
| Make staff tired | Todos querem uma pausa |
| Wear staff out | Desgaste alto de uma vez |
| Refresh staff | Necessidades cheias e desgaste zero |
| End adaptation time | Acaba o prazo sem punição |

Os saves de teste já estão no formato novo. A abertura de saves antigos, com 14 dias de prazo, é conferida pelos testes automáticos.
