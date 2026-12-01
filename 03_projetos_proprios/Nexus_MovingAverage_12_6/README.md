# Nexus Moving Average 12/6
- `original/`: v1.12 enviada pelo usuário, sem alteração.
- `Nexus_MovingAverage_12_6_v1_20_PainelPadrao.mq5`: mesma regra (cruzamento MA12 shift 6, saída por cruzamento ou TP/SL virtual); visual padrão Nexus (painel HULL21 à direita, Segoe UI, setas coladas, "+X/-X pts", trajeto pontilhado, linhas da operação aberta, "aberto", tooltips). Não compilado neste ambiente.
- `Nexus_MovingAverage_12_6_PLUS_v1_30.mq5`: versão melhorada (filtro H4 + vela forte na entrada, saída só em sinal contrário válido, stop 1500). Backtest M15 2020–26: ~10 op/mês, PF 1,01 / 1,09 / 1,47, +2683 (vs original 157 op/mês, -2699).
