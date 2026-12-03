# NG1 Rompimento 3TF Robo v1.00 — Testador MT5 (FBS-Real), XAUUSD M15, 01/01–14/11/2026, ticks reais 100%
- Deposito 3.000 USD, lote 0,01. Lucro liquido **+989,30**; PF **1,34**; 489 operacoes; acerto 45,8%.
- Ganho medio 17,58 / perda media -11,13; maior ganho 98,71 / maior perda -40,97; max. 7 perdas seguidas (-77,35).
- Rebaixamento maximo: saldo 145,23 (3,79%), capital liquido **160,45 (4,17%)**. Fator de recuperacao 6,17.
- Otimizacao por simbolo: so XAUUSD claramente positivo (AMD +63 em 50 op; forex ~0 ou negativo).
- Comparacao, mesmo periodo: Hull21 Robo v1.00 (M20) +781, PF 1,11, rebaixamento 983 (8,5% de 10k).

## v1.10 — teste de saidas (backtest_saidas_ng1.py, 2020–2026, custo 0,40)
Atual SL1100/alvo1 1600/movel 1100: PF 1,18/1,20/1,35, +2260, queda 169. **Novo padrao SL1100/alvo1 2200/movel 1100: PF 1,18/1,27/1,47, +2894, queda 151, 7/7 anos.** Vizinhos (2200/800, 2200/1500) tambem bons. Saida estilo Hull21 (trava 40% + trailing ATR) ficou pior em todas as variacoes.
