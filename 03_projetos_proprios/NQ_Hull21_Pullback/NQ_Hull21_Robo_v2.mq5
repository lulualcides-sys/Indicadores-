//+------------------------------------------------------------------+
//| NQ_Hull21_Robo_v2.mq5  v2.00                                     |
//| Robo Hull21 Pullback, grafico XAUUSD M20.                        |
//| Sinal (vela M20 FECHADA) - igual ao indicador Hull21:            |
//|   Hull subindo, vela fecha acima do Hull, minima toca o Hull,    |
//|   fecha acima da EMA55, corpo > 15%  -> COMPRA (venda: inverso)  |
//| Filtros novos (v2): ADX(14) >= 30 (sem lateralizacao) e          |
//|   H4 a favor (EMA50 x EMA200).                                   |
//| Saida igual ao NG1: SL fixo 1100; ao atingir +1600 o stop vai    |
//|   para a entrada e segue o preco 1100 atras.                     |
//| Backtest 2020-2026 c/ custo, lote 0,01: PF 1,22/1,31/1,34,       |
//|   +$1.215, pior queda $179, 6 de 7 anos no lucro.                |
//| Teste em conta DEMO antes. Lucro passado nao garante futuro.     |
//+------------------------------------------------------------------+
#property copyright "Nexus - robo Hull21 v2"
#property version   "2.00"
#include <Trade/Trade.mqh>

input group "=== Lote ==="
input double InpLote      = 0.01;  // Lote
input long   InpMagic     = 21021; // Numero magico
input group "=== Saida (pontos: 100 = 1,00 no preco) ==="
input int    InpSLPts     = 1100;  // Stop loss
input int    InpAlvo1Pts  = 1600;  // Alvo 1: ao atingir, stop vai para a entrada e passa a seguir
input int    InpMovelPts  = 1100;  // Stop movel a X pontos do topo/fundo
input int    InpMaxVelas  = 288;   // Fecha apos N velas M20 (4 dias)
input group "=== Filtros ==="
input int    InpADXMin    = 30;    // So entra com ADX(14) >= X (0 = desliga)
input bool   InpFiltroH4  = true;  // So a favor do H4 (EMA50 x EMA200)
input group "=== Avisos ==="
input bool   InpPush            = false; // Push para o app MT5
input bool   InpArquivoTelegram = true;  // Gravar avisos para a ponte Telegram (nexus_sinais.txt)

#define TF PERIOD_M20
#define NBARS 1500

CTrade trade;
int hE50, hE200;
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
int ClosedShift(ENUM_TIMEFRAMES tf, datetime at)
{
   int s = iBarShift(_Symbol, tf, at - 1, false); if(s < 0) return -1;
   if(iTime(_Symbol, tf, s) + PeriodSeconds(tf) > at) s++;
   return s;
}
double Buf(int h, int s) { double a[1]; if(s < 0 || CopyBuffer(h, 0, s, 1, a) != 1) return EMPTY_VALUE; return a[0]; }
bool TemPosicao(ulong &tk)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(PositionSelectByTicket(t) && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic) { tk = t; return true; }
   }
   return false;
}
double Wma(const MqlRates &r[], int i, int len)
{
   double t = 0, w = 0;
   for(int k = 0; k < len; k++) { double ww = len - k; t += r[i - k].close * ww; w += ww; }
   return t / w;
}
double Hull(const MqlRates &r[], int i)   // WMA5(2*WMA10 - WMA21)
{
   double t = 0;
   for(int k = 0; k < 5; k++) t += (5.0 - k) * (2.0 * Wma(r, i - k, 10) - Wma(r, i - k, 21));
   return t / 15.0;
}

int OnInit()
{
   if(_Period != TF) Print("Aviso: Hull21 v2 foi testado em M20. O robo usa M20 mesmo em outro grafico.");
   trade.SetExpertMagicNumber(InpMagic); trade.SetDeviationInPoints(50);
   hE50 = iMA(_Symbol, PERIOD_H4, 50, 0, MODE_EMA, PRICE_CLOSE);
   hE200 = iMA(_Symbol, PERIOD_H4, 200, 0, MODE_EMA, PRICE_CLOSE);
   if(hE50 == INVALID_HANDLE || hE200 == INVALID_HANDLE) return INIT_FAILED;
   gLastBar = iTime(_Symbol, TF, 0);
   Aviso("HULL21 v2 ROBO ligado em " + _Symbol + " | lote " + DoubleToString(InpLote, 2) + " | ADX>=" + IntegerToString(InpADXMin) + (InpFiltroH4 ? " | H4" : ""));
   return INIT_SUCCEEDED;
}
void OnDeinit(const int r) { IndicatorRelease(hE50); IndicatorRelease(hE200); }

void Gerenciar(ulong tk)
{
   if(!PositionSelectByTicket(tk)) return;
   int side = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1);
   double en = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
   datetime t0 = (datetime)PositionGetInteger(POSITION_TIME);
   if(TimeCurrent() - t0 >= (long)InpMaxVelas * PeriodSeconds(TF)) { trade.PositionClose(tk); Aviso("Hull21 v2: saida por TEMPO"); return; }
   int bars = iBarShift(_Symbol, PERIOD_M1, t0, false); if(bars < 0) bars = 0;
   double best = en;
   int ih = (side > 0 ? iHighest(_Symbol, PERIOD_M1, MODE_HIGH, bars + 1, 0) : iLowest(_Symbol, PERIOD_M1, MODE_LOW, bars + 1, 0));
   if(ih >= 0) best = (side > 0 ? MathMax(en, iHigh(_Symbol, PERIOD_M1, ih)) : MathMin(en, iLow(_Symbol, PERIOD_M1, ih)));
   double fav = side * (best - en);
   if(fav < InpAlvo1Pts * _Point) return;
   double ns = best - side * InpMovelPts * _Point;
   ns = (side > 0 ? MathMax(ns, en) : MathMin(ns, en));
   ns = NormalizeDouble(ns, _Digits);
   double px = (side > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK));
   double minD = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(side > 0 && ns > px - minD) return;
   if(side < 0 && ns < px + minD) return;
   if(side > 0 ? ns > sl + _Point : ns < sl - _Point)
      if(trade.PositionModify(tk, ns, tp)) Aviso("Hull21 v2: stop movido para " + DoubleToString(ns, _Digits) + " (" + IntegerToString((int)MathRound(side * (ns - en) / _Point)) + " pts)");
}

// sinal na ultima vela M20 FECHADA
int Sinal(datetime at, double &adxOut)
{
   MqlRates r[];
   ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, TF, 1, NBARS, r);      // termina na vela fechada
   if(n < 300) return 0;
   // EMA55, ATR(1/14) e ADX(14) Wilder - mesmas formulas do backtest
   double ema = r[0].close, atr = r[0].high - r[0].low, pdmS = 0, mdmS = 0, adx = 0;
   for(int i = 1; i < n; i++)
   {
      double pc = r[i - 1].close;
      double tr = MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - pc), MathAbs(r[i].low - pc)));
      atr = tr / 14.0 + atr * 13.0 / 14.0;
      ema = r[i].close * 2.0 / 56.0 + ema * (1.0 - 2.0 / 56.0);
      double up = r[i].high - r[i - 1].high, dn = r[i - 1].low - r[i].low;
      double pdm = (up > dn && up > 0 ? up : 0), mdm = (dn > up && dn > 0 ? dn : 0);
      pdmS = pdm / 14.0 + pdmS * 13.0 / 14.0; mdmS = mdm / 14.0 + mdmS * 13.0 / 14.0;
      double a = MathMax(atr, 1e-9), pdi = 100 * pdmS / a, mdi = 100 * mdmS / a;
      double dx = 100 * MathAbs(pdi - mdi) / MathMax(pdi + mdi, 1e-9);
      adx = dx / 14.0 + adx * 13.0 / 14.0;
   }
   adxOut = adx;
   int i = n - 1;
   double h = Hull(r, i), old = Hull(r, i - 1);
   double o = r[i].open, c = r[i].close, hi = r[i].high, lo = r[i].low;
   double body = (c - o) / MathMax(1e-8, hi - lo);
   int s = 0;
   if(h > old && c > h && lo < h && c > ema && body > 0.15) s = 1;
   else if(h < old && c < h && hi > h && c < ema && body < -0.15) s = -1;
   if(s == 0) return 0;
   if(InpADXMin > 0 && adx < InpADXMin) { Print("Hull21 v2: sinal ignorado - LATERAL (ADX ", DoubleToString(adx, 1), ")"); return 0; }
   if(InpFiltroH4)
   {
      int s4 = ClosedShift(PERIOD_H4, at); double a = Buf(hE50, s4), b = Buf(hE200, s4);
      if(a == EMPTY_VALUE || b == EMPTY_VALUE) return 0;
      int tr = (a > b ? 1 : (a < b ? -1 : 0));
      if(tr != s) { Print("Hull21 v2: sinal ignorado - contra o H4"); return 0; }
   }
   return s;
}

void OnTick()
{
   ulong tk = 0;
   if(TemPosicao(tk)) Gerenciar(tk);
   datetime t0 = iTime(_Symbol, TF, 0);
   if(t0 == 0 || t0 == gLastBar) return;
   gLastBar = t0;
   if(TemPosicao(tk)) return;                  // 1 posicao por vez
   double adx = 0;
   int s = Sinal(t0, adx);
   if(s == 0) return;
   double en = (s > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));
   double sl = NormalizeDouble(en - s * InpSLPts * _Point, _Digits);
   bool ok = (s > 0 ? trade.Buy(InpLote, _Symbol, 0, sl, 0, "Hull21 v2") : trade.Sell(InpLote, _Symbol, 0, sl, 0, "Hull21 v2"));
   if(ok) Aviso("Hull21 v2: " + (s > 0 ? "COMPRA " : "VENDA ") + _Symbol + " " + DoubleToString(InpLote, 2) + " lote | entrada " + DoubleToString(en, _Digits) +
               " | SL " + DoubleToString(sl, _Digits) + " | ADX " + DoubleToString(adx, 0) + " | alvo 1 " + DoubleToString(en + s * InpAlvo1Pts * _Point, _Digits) + " -> stop movel");
   else Print("Hull21 v2: ordem recusada ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
}
