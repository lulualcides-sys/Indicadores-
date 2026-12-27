//+------------------------------------------------------------------+
//| NG1_Duplo_Robo.mq5 v3.00 - TRES estrategias em UM EA (graf. M15) |
//|  C) Recuo na EMA55 em H1 (magic InpMagicH1), SL 2200/alvo 4400   |
//|  D) Recuo Fibonacci 38,2% da perna de 48 velas M15 (InpMagicFibo) |
//|  E) Rompimento Donchian 96 velas M15, SL 1500 (InpMagicDon)       |
//| Backtest 2020-26 (0,01): A+B+C +$5.607, queda max $496, 7/7 anos |
//|  A) NG1 rompimento 3TF (magic InpMagic)                           |
//|  B) Recuo na EMA55 M15 (magic InpMagic55)                         |
//| Cada estrategia tem no maximo 1 posicao; podem ficar abertas      |
//| ao mesmo tempo. Saida igual (SL/alvo1/movel) para as duas.        |
//| Backtest 2020-26 (0,01, custo 0,40): juntos +$3.523, queda $327.  |
//+------------------------------------------------------------------+
#property copyright "Nexus - robo NG1"
#property version   "3.40"
#include <Trade/Trade.mqh>

input group "=== Lote ==="
input double InpLote      = 0.01;  // Lote fixo (usado se o lote automatico estiver desligado)
input bool   InpLoteAuto  = true;  // Lote automatico: sobe e desce com o saldo
input double InpBancaPor001 = 600; // Lote automatico: 0,01 a cada X dolares de saldo (600 = queda maxima ~33%)
input double InpLoteMax   = 1.00;  // Lote automatico: limite maximo
input long   InpMagic     = 31031; // Numero magico
input group "=== Saida (pontos: 100 = 1,00 no preco) ==="
input int    InpSLPts     = 1100;  // Stop loss
input int    InpAlvo1Pts  = 2200;  // Alvo 1: ao atingir, stop vai para a entrada (v1.10: 2200 testou melhor que 1600)
input int    InpMovelPts  = 1100;  // Depois do alvo 1: stop movel a X pontos do topo/fundo
input int    InpMaxVelas  = 192;   // Fecha apos N velas M15
input bool   InpUsarNG1   = true;  // Liga estrategia A (NG1 3TF)
input bool   InpUsar55    = false; // Liga estrategia B (recuo EMA55)
input long   InpMagic55   = 55055; // Numero magico da estrategia B
input int    Inp55Inclin  = 8;     // B: EMA55 subindo/descendo vs N velas atras
input double Inp55AfastATR= 1.5;   // B: afastamento minimo da EMA55 (ATR) nas ultimas 20 velas
input bool   InpUsarH1    = false; // Liga estrategia C (recuo EMA55 em H1)
input long   InpMagicH1   = 55060; // Numero magico da estrategia C
input int    InpH1SLPts   = 2200;  // C: stop loss
input int    InpH1Alvo1Pts= 4400;  // C: alvo 1 -> stop na entrada
input int    InpH1MovelPts= 2200;  // C: stop movel
input int    InpH1MaxVelas= 192;   // C: fecha apos N velas H1
input bool   InpUsarFibo  = false; // Liga estrategia D (recuo Fibonacci 38,2%)
input long   InpMagicFibo = 38382; // Numero magico da estrategia D
input int    InpFiboVelas = 48;    // D: perna = max/min das ultimas N velas M15
input double InpFiboNivel = 0.382; // D: nivel de retracao
input double InpFiboPernaATR = 4.0;// D: perna minima em ATR
input bool   InpUsarDon   = false; // Liga estrategia E (rompimento Donchian 96 velas M15)
input long   InpMagicDon  = 96096; // Numero magico da estrategia E
input int    InpDonVelas  = 96;    // E: rompe max/min das ultimas N velas M15
input int    InpDonSLPts  = 1500;  // E: stop loss
input int    InpDonAlvo1Pts = 2200;// E: alvo 1 -> stop na entrada
input int    InpDonMovelPts = 1500;// E: stop movel
input group "=== Sinal ==="
input double InpTolPct    = 10.0;  // Toque: ate X% da largura da banda
input bool   InpFiltroH4  = true;  // So a favor do H4 (EMA50 x EMA200)
input bool   InpSincronizar = true; // Nunca abrir na direcao contraria de outra posicao aberta deste robo
input group "=== Avisos ==="
input bool   InpPush            = false; // Push para o app MT5
input bool   InpArquivoTelegram = true;  // Gravar avisos para a ponte Telegram (nexus_sinais.txt)

CTrade trade;
int hB15, hB30, hB60, hE50, hE200, hE55, hE55h1;
datetime gLastH1 = 0;
datetime gLastBar = 0;

void Aviso(const string msg)
{
   Print(msg);
   if(InpPush) SendNotification(msg);
   if(InpArquivoTelegram)
   {
      int h = FileOpen("nexus_sinais.txt", FILE_READ | FILE_WRITE | FILE_TXT | FILE_COMMON | FILE_SHARE_READ | FILE_ANSI);
      if(h != INVALID_HANDLE) { FileSeek(h, 0, SEEK_END); FileWriteString(h, msg + "\n---\n"); FileClose(h); }
   }
}
// ultima vela FECHADA de tf no instante 'at'
int ClosedShift(ENUM_TIMEFRAMES tf, datetime at)
{
   int s = iBarShift(_Symbol, tf, at - 1, false); if(s < 0) return -1;
   if(iTime(_Symbol, tf, s) + PeriodSeconds(tf) > at) s++;
   return s;
}
double Buf(int h, int b, int s) { double a[1]; if(s < 0 || CopyBuffer(h, b, s, 1, a) != 1) return EMPTY_VALUE; return a[0]; }
bool Bands(int h, ENUM_TIMEFRAMES tf, datetime at, double &up, double &mid, double &lo)
{
   int s = ClosedShift(tf, at); mid = Buf(h, 0, s); up = Buf(h, 1, s); lo = Buf(h, 2, s);
   return (mid != EMPTY_VALUE && up != EMPTY_VALUE && lo != EMPTY_VALUE && up > lo);
}
bool TemPosicao(ulong &tk, long mg)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(PositionSelectByTicket(t) && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == mg) { tk = t; return true; }
   }
   return false;
}

int OnInit()
{
   if(_Period != PERIOD_M15) Print("Aviso: NG1 foi testado em M15. Grafico atual: ", EnumToString(_Period));
   trade.SetExpertMagicNumber(InpMagic); trade.SetDeviationInPoints(50);
   hB15 = iBands(_Symbol, PERIOD_M15, 20, 0, 2.0, PRICE_CLOSE);
   hB30 = iBands(_Symbol, PERIOD_M30, 20, 0, 2.0, PRICE_CLOSE);
   hB60 = iBands(_Symbol, PERIOD_H1, 20, 0, 2.0, PRICE_CLOSE);
   hE55 = iMA(_Symbol, PERIOD_M15, 55, 0, MODE_EMA, PRICE_CLOSE);
   hE55h1 = iMA(_Symbol, PERIOD_H1, 55, 0, MODE_EMA, PRICE_CLOSE);
   hE50 = iMA(_Symbol, PERIOD_H4, 50, 0, MODE_EMA, PRICE_CLOSE);
   hE200 = iMA(_Symbol, PERIOD_H4, 200, 0, MODE_EMA, PRICE_CLOSE);
   if(hB15 == INVALID_HANDLE || hB30 == INVALID_HANDLE || hB60 == INVALID_HANDLE || hE50 == INVALID_HANDLE || hE55 == INVALID_HANDLE || hE55h1 == INVALID_HANDLE || hE200 == INVALID_HANDLE) return INIT_FAILED;
   gLastBar = iTime(_Symbol, _Period, 0);
   Aviso("NG1 DUPLO ligado em " + _Symbol + " " + StringSubstr(EnumToString(_Period), 7) + " | lote " + (InpLoteAuto ? "automatico (agora " + DoubleToString(Lote(), 2) + ")" : DoubleToString(InpLote, 2)));
   return INIT_SUCCEEDED;
}
void OnDeinit(const int r) { IndicatorRelease(hB15); IndicatorRelease(hB30); IndicatorRelease(hB60); IndicatorRelease(hE50); IndicatorRelease(hE55); IndicatorRelease(hE55h1); IndicatorRelease(hE200); }

// gestao: alvo 1 -> stop na entrada -> stop movel; tempo maximo
void Gerenciar(ulong tk, int alvo1, int movel, int maxSec)
{
   if(!PositionSelectByTicket(tk)) return;
   int side = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1);
   double en = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
   datetime t0 = (datetime)PositionGetInteger(POSITION_TIME);
   if(TimeCurrent() - t0 >= (long)maxSec) { trade.PositionClose(tk); Aviso("Robo: saida por TEMPO"); return; }
   // melhor preco desde a entrada
   int bars = iBarShift(_Symbol, PERIOD_M1, t0, false); if(bars < 0) bars = 0;
   double best = en;
   if(bars > 0)
   {
      int ih = (side > 0 ? iHighest(_Symbol, PERIOD_M1, MODE_HIGH, bars + 1, 0) : iLowest(_Symbol, PERIOD_M1, MODE_LOW, bars + 1, 0));
      if(ih >= 0) best = (side > 0 ? iHigh(_Symbol, PERIOD_M1, ih) : iLow(_Symbol, PERIOD_M1, ih));
   }
   double fav = side * (best - en);
   if(fav < alvo1 * _Point) return;
   double ns = best - side * movel * _Point;
   ns = (side > 0 ? MathMax(ns, en) : MathMin(ns, en));          // no minimo, a entrada
   ns = NormalizeDouble(ns, _Digits);
   double px = (side > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK));
   double minD = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(side > 0 && ns > px - minD) return;
   if(side < 0 && ns < px + minD) return;
   if(side > 0 ? ns > sl + _Point : ns < sl - _Point)
      if(trade.PositionModify(tk, ns, tp)) Aviso("Robo: stop movido para " + DoubleToString(ns, _Digits) + " (" + IntegerToString((int)MathRound(side * (ns - en) / _Point)) + " pts)");
}

int Sinal(datetime at, double hi, double lo, double cl)
{
   double u15, m15, l15, u30, m30, l30, u60, m60, l60, u4, m4, l4;
   if(!Bands(hB15, PERIOD_M15, at, u15, m15, l15) || !Bands(hB30, PERIOD_M30, at, u30, m30, l30) || !Bands(hB60, PERIOD_H1, at, u60, m60, l60)) return 0;
   if(!Bands(hB60, PERIOD_H1, at - 4 * 3600, u4, m4, l4)) return 0;
   double t15 = (u15 - l15) * InpTolPct / 100.0, t30 = (u30 - l30) * InpTolPct / 100.0, t60 = (u60 - l60) * InpTolPct / 100.0;
   bool nU = (hi >= u15 - t15 && hi >= u30 - t30 && hi >= u60 - t60);
   bool nL = (lo <= l15 + t15 && lo <= l30 + t30 && lo <= l60 + t60);
   int tr = 0;
   if(InpFiltroH4)
   { int s4 = ClosedShift(PERIOD_H4, at); double a = Buf(hE50, 0, s4), b = Buf(hE200, 0, s4); if(a == EMPTY_VALUE || b == EMPTY_VALUE) return 0; tr = (a > b ? 1 : (a < b ? -1 : 0)); }
   if(nU && !nL && cl < u15 && m60 > m4 && (!InpFiltroH4 || tr == 1)) return 1;
   if(nL && !nU && cl > l15 && m60 < m4 && (!InpFiltroH4 || tr == -1)) return -1;
   return 0;
}

int Sinal55(datetime at, ENUM_TIMEFRAMES tf, int hE)
{
   MqlRates r[]; ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, tf, 1, 400, r) < 400) return 0;      // r[0] = vela que fechou
   double e[]; ArraySetAsSeries(e, true);
   if(CopyBuffer(hE, 0, 1, 40, e) < 40) return 0;
   // ATR Wilder (1/14), igual ao backtest
   double a = r[399].high - r[399].low;
   for(int i = 398; i >= 0; i--)
   {
      double pc = r[i+1].close;
      a = MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - pc), MathAbs(r[i].low - pc))) / 14.0 + a * 13.0 / 14.0;
   }
   double up = 0, dn = 0;
   for(int i = 0; i < 20; i++) { up = MathMax(up, r[i].high - e[i]); dn = MathMax(dn, e[i] - r[i].low); }
   int tr = 0;
   if(InpFiltroH4)
   { int s4 = ClosedShift(PERIOD_H4, at); double x = Buf(hE50, 0, s4), y = Buf(hE200, 0, s4); if(x == EMPTY_VALUE || y == EMPTY_VALUE) return 0; tr = (x > y ? 1 : (x < y ? -1 : 0)); }
   bool compra = e[0] > e[Inp55Inclin] && r[0].low <= e[0] && r[0].close > e[0] && r[1].low > e[1] && up > Inp55AfastATR * a;
   bool venda  = e[0] < e[Inp55Inclin] && r[0].high >= e[0] && r[0].close < e[0] && r[1].high < e[1] && dn > Inp55AfastATR * a;
   if(compra && (!InpFiltroH4 || tr == 1)) return 1;
   if(venda  && (!InpFiltroH4 || tr == -1)) return -1;
   return 0;
}

bool TemContraria(int s)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i); if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      long m = PositionGetInteger(POSITION_MAGIC); if(m != InpMagic && m != InpMagic55 && m != InpMagicH1 && m != InpMagicFibo && m != InpMagicDon) continue;
      int d = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1);
      if(d != s) return true;
   }
   return false;
}

int SinalFibo(datetime at)
{
   int N = InpFiboVelas;
   MqlRates r[]; ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, PERIOD_M15, 1, 400, r) < 400 || N < 5 || N > 390) return 0;   // r[0] = vela que fechou
   double a = r[399].high - r[399].low;                       // ATR Wilder (1/14), igual ao backtest
   for(int i = 398; i >= 0; i--)
   { double pc = r[i+1].close; a = MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - pc), MathAbs(r[i].low - pc))) / 14.0 + a * 13.0 / 14.0; }
   double hh = -DBL_MAX, ll = DBL_MAX; int ih = 0, il = 0;
   for(int i = N; i >= 1; i--)                                // perna = N velas ANTES da vela de sinal
   { if(r[i].high > hh) { hh = r[i].high; ih = i; } if(r[i].low < ll) { ll = r[i].low; il = i; } }
   double leg = hh - ll; if(leg <= InpFiboPernaATR * a) return 0;
   bool alta = ih < il;                                       // topo mais recente que o fundo
   double lvb = hh - InpFiboNivel * leg, lvs = ll + InpFiboNivel * leg;
   int tr = 0;
   if(InpFiltroH4)
   { int s4 = ClosedShift(PERIOD_H4, at); double x = Buf(hE50, 0, s4), y = Buf(hE200, 0, s4); if(x == EMPTY_VALUE || y == EMPTY_VALUE) return 0; tr = (x > y ? 1 : (x < y ? -1 : 0)); }
   if(alta && r[0].low <= lvb && r[0].close > lvb && r[0].low > ll && (!InpFiltroH4 || tr == 1)) return 1;
   if(!alta && r[0].high >= lvs && r[0].close < lvs && r[0].high < hh && (!InpFiltroH4 || tr == -1)) return -1;
   return 0;
}

int SinalDon(datetime at)
{
   int N = InpDonVelas;
   MqlRates r[]; ArraySetAsSeries(r, true);
   if(N < 5 || CopyRates(_Symbol, PERIOD_M15, 1, N + 2, r) < N + 2) return 0;   // r[0] = vela que fechou
   double hh = -DBL_MAX, ll = DBL_MAX, hh2 = -DBL_MAX, ll2 = DBL_MAX;
   for(int i = 1; i <= N; i++) { hh = MathMax(hh, r[i].high); ll = MathMin(ll, r[i].low); }
   for(int i = 2; i <= N + 1; i++) { hh2 = MathMax(hh2, r[i].high); ll2 = MathMin(ll2, r[i].low); }
   int s = (r[0].close > hh ? 1 : (r[0].close < ll ? -1 : 0));
   int sp = (r[1].close > hh2 ? 1 : (r[1].close < ll2 ? -1 : 0));
   if(s == 0 || s == sp) return 0;                            // so a 1a vela do rompimento
   if(InpFiltroH4)
   { int s4 = ClosedShift(PERIOD_H4, at); double x = Buf(hE50, 0, s4), y = Buf(hE200, 0, s4); if(x == EMPTY_VALUE || y == EMPTY_VALUE) return 0; int tr = (x > y ? 1 : (x < y ? -1 : 0)); if(tr != s) return 0; }
   return s;
}

double Lote()
{
   double lot = InpLote;
   if(InpLoteAuto && InpBancaPor001 > 0)
      lot = MathFloor(AccountInfoDouble(ACCOUNT_BALANCE) / InpBancaPor001) * 0.01;
   if(InpLoteAuto) lot = MathMin(lot, InpLoteMax);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st > 0) lot = MathFloor(lot / st + 1e-9) * st;
   lot = MathMax(mn, MathMin(mx, lot));                        // nunca abaixo do lote minimo
   return NormalizeDouble(lot, 2);
}

void Abrir(int s, long mg, string nome, int slP, int a1P)
{
   if(InpSincronizar && TemContraria(s)) { Print(nome, ": sinal ignorado, ja existe posicao na direcao contraria"); return; }
   trade.SetExpertMagicNumber(mg);
   double en = (s > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));
   double sl = NormalizeDouble(en - s * slP * _Point, _Digits);
   double lt = Lote();
   bool ok = (s > 0 ? trade.Buy(lt, _Symbol, 0, sl, 0, nome) : trade.Sell(lt, _Symbol, 0, sl, 0, nome));
   if(ok) Aviso(nome + ": " + (s > 0 ? "COMPRA " : "VENDA ") + _Symbol + " " + DoubleToString(lt, 2) + " lote | entrada " + DoubleToString(en, _Digits) + " | SL " + DoubleToString(sl, _Digits) + " | alvo 1 " + DoubleToString(en + s * a1P * _Point, _Digits) + " -> stop movel");
   else Print(nome, ": ordem recusada ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
}

void OnTick()
{
   ulong tk = 0, tk2 = 0, tk3 = 0, tk4 = 0, tk5 = 0;
   bool p1 = TemPosicao(tk, InpMagic), p2 = TemPosicao(tk2, InpMagic55), p3 = TemPosicao(tk3, InpMagicH1), p4 = TemPosicao(tk4, InpMagicFibo), p5 = TemPosicao(tk5, InpMagicDon);
   int m15 = InpMaxVelas * PeriodSeconds(PERIOD_M15);
   if(p1) Gerenciar(tk, InpAlvo1Pts, InpMovelPts, m15);
   if(p2) Gerenciar(tk2, InpAlvo1Pts, InpMovelPts, m15);
   if(p5) Gerenciar(tk5, InpDonAlvo1Pts, InpDonMovelPts, m15);
   if(p4) Gerenciar(tk4, InpAlvo1Pts, InpMovelPts, m15);
   if(p3) Gerenciar(tk3, InpH1Alvo1Pts, InpH1MovelPts, InpH1MaxVelas * PeriodSeconds(PERIOD_H1));
   datetime h0 = iTime(_Symbol, PERIOD_H1, 0);
   if(h0 != 0 && h0 != gLastH1)
   {
      bool first = (gLastH1 == 0); gLastH1 = h0;
      if(!first && InpUsarH1 && !p3)
      { int s = Sinal55(h0, PERIOD_H1, hE55h1); if(s != 0) Abrir(s, InpMagicH1, "EMA55 H1", InpH1SLPts, InpH1Alvo1Pts); }
   }
   datetime t0 = iTime(_Symbol, PERIOD_M15, 0);
   if(t0 == 0 || t0 == gLastBar) return;
   gLastBar = t0;
   if(InpUsarNG1 && !p1)
   {
      double hi = iHigh(_Symbol, PERIOD_M15, 1), lo = iLow(_Symbol, PERIOD_M15, 1), cl = iClose(_Symbol, PERIOD_M15, 1);
      int s = Sinal(t0, hi, lo, cl);
      if(s != 0) Abrir(s, InpMagic, "NG1 3TF", InpSLPts, InpAlvo1Pts);
   }
   if(InpUsar55 && !p2)
   {
      int s = Sinal55(t0, PERIOD_M15, hE55);
      if(s != 0) Abrir(s, InpMagic55, "EMA55 recuo", InpSLPts, InpAlvo1Pts);
   }
   if(InpUsarFibo && !p4)
   {
      int s = SinalFibo(t0);
      if(s != 0) Abrir(s, InpMagicFibo, "Fibo 38", InpSLPts, InpAlvo1Pts);
   }
   if(InpUsarDon && !p5)
   {
      int s = SinalDon(t0);
      if(s != 0) Abrir(s, InpMagicDon, "Donchian 96", InpDonSLPts, InpDonAlvo1Pts);
   }
}
