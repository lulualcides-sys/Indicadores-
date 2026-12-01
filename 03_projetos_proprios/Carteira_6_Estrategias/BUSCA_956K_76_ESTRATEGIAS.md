# Busca 956.088 combinações (76 gatilhos de mercado) + 956.088 controle — 2026-12-01
Gatilhos: Bollinger/3TF, BOS, CHoCH, reteste, FVG, vetores/clímax, EMA, RSI, MACD, Estocástico, CCI, Williams, DMI/ADX, Supertrend, Ichimoku, Keltner, TTM squeeze, Parabolic SAR, VWAP, Heikin Ashi, engolfo, pin bar, pivôs, Fibo 61,8, sweep de liquidez, order block, Turtle 55, ORB NY, topo/fundo duplo, EMA200, ribbon, Donchian, swing, inside bar, Ásia, máx/mín dia anterior, momentum Londres.
Passaram treino+validação: REAL 19.270 (75% positivas no intocado) vs CONTROLE 13.001 (58%).

Mais robustas novas: Ichimoku TK acima/abaixo da nuvem (96% positivas no intocado), pivô S1/R1 invertido (89%), CCI volta do extremo invertido (89%), Supertrend invertido (91%), estocástico invertido (85%), sweep Ásia invertido (85%). Falhou: BB squeeze (6%), CHoCH k10 (26%).

## Carteira 9 (escolhida só por 2020–23; 0,01 cada; ~49 op/mês)
| Estratégia | 2020–23 | intocado 24–26 |
|---|---|---|
| Ichimoku TK nuvem / sessão+vol baixa / SL1500 TP2200 móvel800 | +747 | +367 |
| BOS k10 / vol alta+RSI / SL1500 TP6000 móvel1500 | +1001 | +548 |
| CHoCH k10 / H4+H1 / SL2000 TP700 móvel800 | +721 | +107 |
| EMA20×50 invertido / sessão+vetor / SL500 TP1100 móvel1500 | +564 | -110 |
| Fibo 61,8 dia anterior invertido / vol alta / SL3000 TP6000 móvel800 | +1055 | +233 |
| Pin bar invertido / vol baixa+NY / SL3000 TP700 móvel1500 | +438 | +758 |
| Reteste k3 / vol baixa+NY / SL3000 TP1100 móvel1100 | +764 | +282 |
| CHoCH k3 / H1+NY / SL3000 TP1600 fixo | +644 | +266 |
| Sweep Ásia invertido / H1+corpo / SL3000 TP700 fixo | +359 | -136 |
2020–23: +131 USD/mês, 83% meses +, queda 291. **Intocado 24–26: +66 USD/mês, 69% meses +, pior mês -417, queda 822.**

## Conflito entre estratégias (conflito.py)
Rodando as 9 independentes: posicionado 85% do tempo; **compra e venda abertas juntas em 40% desse tempo**; até 8 posições simultâneas.
| Regra | intocado 24–26 média/mês | meses + | pior mês | queda |
|---|---|---|---|---|
| 9 independentes (hedge) | 66 | 69% | -417 | 822 |
| Uma operação por vez (1º sinal ganha) | **33** | 63% | -208 | 605 |
| Várias, nunca compra+venda juntas | **45** | 63% | -490 | 910 |
Conclusão: os +66/mês dependiam de posições opostas simultâneas. Com regra realista: 33–45 USD/mês por 0,01.
