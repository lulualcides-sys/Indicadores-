# BB Confluência MTF (M15 + M30 + H1)

Indicador MQL5 (MT5) com Bollinger 20/2 dos três tempos gráficos no mesmo gráfico (recomendado: M15 ou M5).

- **Linhas**: M15 (azul/laranja, finas), M30 (roxo/dourado, tracejadas), H1 (vermelho/amarelo, grossas).
- **Painel**: %B de cada TF (0 = banda inferior, 0,5 = média, 1 = banda superior) + estado de confluência.
- **Setas (modo Pullback, padrão)**: BUY quando %B de H1 e M30 > 0,5 e a vela M15 fechada toca a média e fecha acima dela. SELL é o oposto.
- **Modo Toque 3TF (padrão desde v1.00 rev2)**: a vela M15 fechada chega a até 10% (ajustável) da banda **superior** do M15, M30 e H1 ao mesmo tempo → SELL; da banda **inferior** das três → BUY.
- **Modo Reversão**: M15 fura a banda externa e volta para dentro, com M30/H1 esticados no mesmo lado.
- **Sem repintura**: cada TF usa a última vela já fechada; seta somente após o fechamento da vela M15.

Status: **não compilado nem testado no MetaEditor/MT5** (o ambiente não tem MT5). Nenhum backtest foi feito; as regras são hipóteses.

## v1.00 rev5 — modo padrão: ROMPIMENTO 3TF (único positivo no backtest)
- **BUY**: vela M15 fechada chega a 10% da banda **superior** do M15, M30 e H1; fecha **dentro** da banda superior do M15; média do H1 **subindo** vs 4h antes. **SELL** é o espelho.
- Saída: SL 1100 pts, TP 2200 pts fixos (sem stop móvel), máx. 96 velas M15.
- Backtest Python, XAUUSD 02/01/2020–11/11/2026 (M1→M15), custo 0,40/op, lote 0,01: **2743 op, 40% GREEN, +1741 USD, PF 1,10, pior queda 359 USD**. Treino 2020–23 +575; teste fora da amostra 2024–26 +1166. Anos negativos: 2021 (-44), 2022 (-37). Com custo 0,80: +644, PF 1,04.
- Margem pequena: spread maior ou execução pior zera o lucro. Pior queda (359 USD) > conta de 139 USD com lote 0,01.
- O modo "Toque 3TF" (contra a banda) perdeu em todos os anos (-4005 USD).

## rev6 — pesquisa de estratégias M15 (2020–2026)
- Testadas 13 estratégias clássicas × 9 combinações SL/TP (lab.py): rompimento da faixa asiática, pullback EMA20+tendência H1, squeeze de Bollinger, RSI2, Donchian20. **Nenhuma positiva no treino 2020–23.**
- Rompimento 3TF é positivo em todos os SL/TP vizinhos (rob.py): SL 800–2000, TP 1600–4000 → +739 a +2477 USD.
- Padrão alterado para **SL 1100 / TP 3300**: 2401 op, 36% GREEN, +2477 USD, PF 1,15, pior queda 376 USD, **7/7 anos positivos** (2021 +57, 2022 +96 são marginais). Escolher o melhor vizinho tem viés de seleção: espere menos ao vivo.

## rev7 — S/R, LTA/LTB, Fibonacci, pivôs e stop móvel
- lab2.py: 28 estratégias (máx/mín do dia anterior, pivôs S1/R1, rompimento de swing, LTA/LTB toque e rompimento, Fibo 50–61,8%) × 12 saídas (incl. stop móvel) = 336 combinações. **Nenhuma positiva no treino e no teste ao mesmo tempo.**
- Stop móvel no Rompimento 3TF (trail3.py): fixo 1100/3300 continua com maior lucro (+2477). "Ganhou 1500 → stop 1100 do topo, sem TP": +1836, queda 299, 7/7 anos. Disponível no indicador (InpTrail, desligado por padrão).

## rev8 — 10 estratégias diferentes (lab3.py, 180 combinações)
Correção BB a favor do H4, momentum Londres→NY, ORB abertura NY, 3TF com M15/H1/H4, inside bar H1, MACD H1, dia forte. Só 2/180 positivas no treino e no teste, ambas com PF de treino ≈1,00–1,04 (resultado compatível com acaso). Nenhuma aprovada como segunda estratégia.

## rev9 — grade SL/TP em pontos (lab4.py, 39 estratégias × 54 saídas = 2106 testes)
Robustez = % das 54 saídas positivas no treino E no teste. Aprovadas (>60%):
| Estratégia | % saídas OK | Config escolhida | Total 2020-26 (0,01) | Queda | Anos + |
|---|---|---|---|---|---|
| Rompimento 3TF (M15+M30+H1) | 74% | SL 1100 / TP 3300 | ~+2270 | ~380 | 7/7 |
| Correção na banda M15 a favor de H4 e H1 | 78% | SL 1100, sem TP, trail início 3000 dist 1500 | +1583 | 304 | 7/7 |
| Momentum Londres→NY (12:45 UTC) | 63% | SL 1500, sem TP, trail 2200/1100 | +1022 | 199 | 7/7 |
Correlação diária entre elas: 0,13–0,28. Carteira (0,01 cada): +4879, queda 505, 59% dos meses positivos.
Com stop em ATR, a "correção" perdia; em pontos fixos passa — sensível à forma de saída. Viés de seleção presente (2106 testes).

## rev10 — filtros de sessão/volatilidade/dia da semana (filt.py)
Nenhum filtro que melhorou o treino melhorou também o teste de forma consistente (ex.: correção 'sem segunda' PF treino 1,32 → teste 1,14 < sem filtro 1,19; momentum 'vol. baixa' 1,48 → 1,02). Filtros rejeitados: seriam overfitting.

## rev11 — stop móvel só depois do TP1 (tp1trail.py, 96 testes)
Resultado ≈ igual às saídas anteriores, não melhor. Realizar 1/2 no TP1 piorou em todas as estratégias.
- 3TF: TP1 1600 → trail 1100: +2122, queda 311, 7/7 anos (vs fixo 1100/3300 ~+2270, queda ~380).
- Correção H4: melhor +1277 (pior que trail 3000/1500 anterior: +1583).
- Momentum: TP1 2200 → trail 800: +1077, queda 292, 6/7 (vs trail 2200/1100: +1022, queda 199, 7/7).

## rev12 — melhoria de entradas (entries.py)
Aprovadas (PF melhora no treino E no teste):
- 3TF + só a favor da tendência H4 (EMA50>EMA200): PF treino 1,06→1,18, teste 1,19→1,35, queda 311→169, 7/7 anos, +2251.
- Correção H4 + candle forte (corpo >50% a favor): PF 1,21→1,33 / 1,11→1,36, queda 309→175, 7/7, +1458.
- Momentum + candle forte: PF 1,10→1,26 / 1,28→1,54, queda 285→143, 6/7, +692 (243 op).
Reprovadas: rompimento do candle do sinal, limite 300/500 (inconsistentes), RSI.
Carteira (0,01 cada): +4401, queda 391, todos os anos positivos, 59% meses +, pior mês -173. Correlação 0,09–0,28.
