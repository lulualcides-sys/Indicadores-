# Carteira de 6 estratégias XAUUSD M15 — busca de 567.168 combinações (+ 567.168 de controle aleatório)

Protocolo: treino 2020–22, validação 2023, **teste intocado 2024–26** (não usado em nenhuma escolha). Custo 0,40 USD/op. Scripts: `BB_Confluencia_MTF/backtest/mass2.py`, `mport2.py`.

Controle aleatório: 1,4% das combinações passam no treino+validação; 60% delas positivas no intocado. Reais: 11.267 passaram, 75% positivas no intocado.

| Estratégia (gatilho / filtro / saída) | op/mês | 2020–23 | **2024–26 intocado** |
|---|---|---|---|
| BOS swing 10 a favor / vol. alta + RSI / SL 1500, alvo1 6000, móvel 1500 | 6,7 | +1001 | **+548** |
| CHoCH swing 10 / H4+H1 a favor / SL 2000, alvo1 700, móvel 800 | 5,0 | +721 | **+107** |
| Cruzamento EMA20×50 invertido / sessão 07–17 UTC + vol. alta / SL 3000, alvo1 700, móvel 1500 | 6,8 | +871 | **+586** |
| Momentum Londres 0,5 / corpo + vol. baixa / SL 2000, alvo1 1600, móvel 1100 | 5,3 | +656 | **+137** |
| Reteste de quebra swing 3 / vol. baixa + NY 12–20 UTC / SL 2000, alvo1 1600, móvel 1100 | 5,4 | +680 | **+248** |
| CHoCH swing 3 / vol. alta + vela vetor / SL 3000, alvo1 700, móvel 1500 | 5,3 | +600 | **+35** |

Carteira (0,01 lote em cada, ~35 op/mês): 2020–23 **+94 USD/mês**, 73% meses +, queda 266. **Intocado 2024–26: +47 USD/mês, 66% meses +, pior mês -180, queda 368.**
Para média de 150–200 USD/mês: ~0,03–0,04 lote em cada → queda esperada ~1.100–1.500 USD → banca ≥ ~4.000 USD.
Status: só backtest Python. Nenhuma destas 6 está implementada em MQL5.
