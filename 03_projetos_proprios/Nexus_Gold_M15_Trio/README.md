# Nexus Gold M15 Trio — 3 indicadores separados (XAUUSD M15)

Status: **código-fonte MT5 não compilado** (sem MetaEditor neste ambiente). Backtest em Python, não no MT5.
Backtest e scripts: `../BB_Confluencia_MTF/backtest/` (entries.py, combo.py, port2.py).
Dados: XAUUSD M1 02/01/2020–11/11/2026 (github.com/parshant65-lang), reamostrado em UTC. Custo 0,40 USD/op.

| Indicador | Entrada | Saída padrão | Backtest 0,01 lote | PF treino 20-23 / teste 24-26 | Pior queda | Anos + |
|---|---|---|---|---|---|---|
| 1 Rompimento 3TF | M15 chega a 10% da banda sup./inf. de M15+M30+H1, fecha dentro da banda M15, média H1 subindo/caindo vs 4h, H4 (EMA50×200) a favor | SL 1100, alvo1 1600 → stop na entrada → móvel 1100 | +2251 (1299 op, 46%) | 1,18 / 1,35 | 169 | 7/7 |
| 2 Correção na banda | H4 a favor, H1 fechou do lado certo da média, M15 toca a banda contrária e fecha dentro com corpo ≥ 50% | SL 1100, alvo1 3000 → móvel 1500 | +1458 (596 op, 36%) | 1,33 / 1,36 | 175 | 7/7 |
| 3 Momentum Londres→NY | vela das 12:45 UTC: movimento desde 07:00 UTC > 0,5×ATR×4, corpo ≥ 50%, H4 a favor | SL 1500, alvo1 2200 → móvel 1100 | +612 (145 op, 53%) | 1,51 / 1,76 | 86 | 7/7 |

Carteira 1+2+3 (versão anterior do 3, sem filtro H4): +4401, queda 391, todos os anos positivos.

## Instalação
1. MT5 → Arquivo → Abrir pasta de dados → MQL5 → Indicators → copiar os 3 `.mq5` de `v1.00/`.
2. MetaEditor → abrir cada um → F7. Gráfico **XAUUSD M15** (os indicadores recusam outro período).
3. Nexus Gold 3: ajustar **"Fuso do servidor da corretora (GMT+X)"**. Muitas corretoras usam GMT+2 no inverno e GMT+3 no horário de verão dos EUA. Com o fuso errado, o sinal sai na hora errada.

## Limitações
- Selecionado após >3.000 testes: espere PF ao vivo menor (≈1,1–1,2).
- Simulação do indicador usa velas M15 (stop antes do alvo na mesma vela); backtest usou o mesmo motor M15.
- Indicador 3 tem poucas operações (~2/mês): amostra pequena.
- `gerar.py` gera os 3 arquivos a partir do mesmo modelo (painel/saídas iguais).
