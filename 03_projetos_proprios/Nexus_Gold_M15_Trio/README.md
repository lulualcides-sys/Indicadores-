# Nexus Gold M15 Trio — 3 indicadores separados (XAUUSD M15)

> **APROVADO PELO USUÁRIO em 01/12/2026** — versão v1.00 rev2 (arquivos em `v1.00/`). Não alterar estes arquivos; mudanças futuras vão em `v1.10/`. Pendente: compilar no MetaEditor e validar em conta demo.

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

## v1.00 rev2 — mais operações (mais.py, port3.py)
- 1: afrouxar o toque (20–40%) aumenta operações mas **não** o lucro → mantido 10% (~16 op/mês).
- 2: toque até 20% da banda + corpo ≥ 0,5: 7,2 → **12,3 op/mês**, +1458 → **+1661**, PF 1,20/1,24, queda 254, 6/7 anos.
- 3: checagem em todas as velas HH:45 de 08 a 16 UTC: 1,7 → **7,0 op/mês**, +612 → **+1585**, PF 1,25/1,50, queda 159, 6/7 anos.
- Carteira 1+2+3: ~35 op/mês, **+5497**, queda 444, 55% meses +, pior mês -214, 2021 = -137 (único ano negativo).
- 1+3 apenas: +3836, queda 287.

## Busca em massa (mass.py / mport.py) — 14.080 combinações + 14.080 de controle aleatório
Treino 2020–22, validação 2023, teste intocado 2024–26.
- Passaram treino+validação: REAL 90 (72% positivos no teste) vs CONTROLE aleatório 53 (55%). Vantagem real existe, mas é pequena.
- Carteira das 4 "melhores" escolhidas só por 2020–23: **+74 USD/mês em 2020–23 → -76 USD/mês em 2024–26** (queda 2771). Escolher "o melhor" de milhares = overfitting.
- Rompimento 3TF + H4 passa no protocolo rígido: PF 1,23 (20–22) / 1,28 (2023) / 1,29 (24–26). É o mais robusto.
- Momentum Londres (H4+corpo) tem validação 2023 fraca (PF 1,03): menos confiável que o 3TF.
- Os filtros do Trio foram escolhidos olhando 2024–26, então os números de "teste" do Trio são otimistas.

## Novos indicadores (pasta `novos_v1.00/`) — 01/12/2026, não compilados
| Indicador | Regra | Saída | Backtest (0,01 lote) |
|---|---|---|---|
| 4 Busca H1 (método do usuário) | M15+M30 tocam a banda, H1 ainda não e está a ≥1100 pts, H4 a favor | SL 1300, alvo = banda do H1 no sinal, sem móvel | ~7 op/mês, PF 1,07 (20–22) / 1,15 (2023) / 1,23 (24–26), ~+9 USD/mês |
| 5 BOS Estrutura | fecha acima do último topo confirmado (swing 10) com topos e fundos subindo; ATR acima da mediana; RSI > 50 (espelho p/ venda) | SL 1500, alvo1 6000 → móvel 1500 | ~6,7 op/mês; 2020–23 +1001, intocado 2024–26 +548 |
O gerador `gerar.py` passou a aceitar alvo por sinal e "móvel 0 = sai no alvo"; os arquivos aprovados em `v1.00/` não foram alterados.

## v1.10 — painel padrão e setas pequenas (todos os 5)
Painel no estilo do NQ HULL21 (canto superior esquerdo, fundo escuro): Tendência (H4 EMA50×200: ALTA/BAIXA/LATERAL <0,2%), Sinal (direção + hora), Entrada, Stop, Alvo, Agora (pts flutuantes), Pontos (total), PF / acerto, Candle fecha (contagem regressiva, atualiza a cada segundo).
Setas pequenas (largura 1, verde/vermelha), resultado "+X pts"/"-X pts" em cada seta, "aberto" na operação em curso, linhas COMPRA/VENDA, SL com pontos e ALVO com pontos.
Arquivos em UTF-8 com BOM (acentos corretos no MetaEditor). `v1.00/` e `novos_v1.00/` mantidos sem alteração.

## v1.10 — opção Proteger (stop na entrada ao ganhar X pts) e tooltip com entrada/saída
Backtest be.py (2020–26): NG2 proteger 2200 → +1444 (vs +1458 sem), 34% acerto, 7/7 anos — padrão do NG2 = 2200. NG1: proteger não melhora (padrão 0).
