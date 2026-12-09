//+------------------------------------------------------------------+
//| NQ_Recuo_EMA55_Robo.mq5  v1.00                                    |
//| Robo PARCEIRO do NG1: compra no 1o recuo a EMA55 (M15) em alta    |
//| (vende no espelho), a favor do H4 (EMA50 x EMA200).               |
//| Saida igual ao NG1 testado: SL 1100, alvo1 1600 -> entrada, movel |
//| 1100. Magic diferente: roda JUNTO com o NG1 no mesmo grafico/conta.|
//| Backtest 2020-26 c/ custo 0,40: PF 1,13/1,23/1,19, +$1.264 (0,01) |
//| NG1 + este: +$3.523, queda max $327, correlacao diaria 0,32.      |
//| Lucro passado nao garante futuro. Teste em DEMO antes.            |
//+------------------------------------------------------------------+
#property version   "1.00"
#include <Trade/Trade.mqh>
input group "=== Lote ==="
input double InpLote      = 0.01;  // Lote
input long   InpMagic     = 55055; // Numero magico (diferente do NG1)
input group "=== Saida (pontos: 100 = 1,00 no preco) ==="
input int    InpSLPts     = 1100;  // Stop loss
input int    InpAlvo1Pts  = 1600;  // Alvo 1: stop vai para a entrada
input int    InpMovelPts  = 1100;  // Depois do alvo 1: stop movel
input int    InpMaxVelas  = 192;   // Fecha apos N velas M15
input group "=== Sinal ==="
input int    InpInclin    = 8;     // EMA55 subindo/descendo vs N velas atras
input double InpAfastATR  = 1.5;   // Preco se afastou da EMA55 >= X ATR nas ultimas 20 velas
input bool   InpFiltroH4  = true;  // So a favor do H4 (EMA50 x EMA200)
input group "=== Avisos ==="
input bool   InpPush            = false;
input bool   InpArquivoTelegram = true;  // grava em nexus_sinais.txt (ponte Telegram)

CTrade trade;
int hE55, hE50, hE200;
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
bool TemPosicao(ulong &tk)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(PositionSelectByTicket(t) && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic) { tk = t; return true; }
   }
   return false;
}

int OnInit()
{
   if(_Period != PERIOD_M15) Print("Aviso: EMA55 foi testado em M15. Grafico atual: ", EnumToString(_Period));
   trade.SetExpertMagicNumber(InpMagic); trade.SetDeviationInPoints(50);
   hE55 = iMA(_Symbol, PERIOD_M15, 55, 0, MODE_EMA, PRICE_CLOSE);
   hE50 = iMA(_Symbol, PERIOD_H4, 50, 0, MODE_EMA, PRICE_CLOSE);
   hE200 = iMA(_Symbol, PERIOD_H4, 200, 0, MODE_EMA, PRICE_CLOSE);
   if(hE55 == INVALID_HANDLE || hE50 == INVALID_HANDLE || hE200 == INVALID_HANDLE) return INIT_FAILED;
   gLastBar = iTime(_Symbol, _Period, 0);
   Aviso("EMA55 ROBO ligado em " + _Symbol + " " + StringSubstr(EnumToString(_Period), 7) + " | lote " + DoubleToString(InpLote, 2));
   return INIT_SUCCEEDED;
}
void OnDeinit(const int r) { IndicatorRelease(hE55); IndicatorRelease(hE50); IndicatorRelease(hE200); }

// gestao: alvo 1 -> stop na entrada -> stop movel; tempo maximo
void Gerenciar(ulong tk)
{
   if(!PositionSelectByTicket(tk)) return;
   int side = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1);
   double en = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
   datetime t0 = (datetime)PositionGetInteger(POSITION_TIME);
   if(TimeCurrent() - t0 >= (long)InpMaxVelas * PeriodSeconds(PERIOD_M15)) { trade.PositionClose(tk); Aviso("EMA55 robo: saida por TEMPO"); return; }
   // melhor preco desde a entrada
   int bars = iBarShift(_Symbol, PERIOD_M1, t0, false); if(bars < 0) bars = 0;
   double best = en;
   if(bars > 0)
   {
      int ih = (side > 0 ? iHighest(_Symbol, PERIOD_M1, MODE_HIGH, bars + 1, 0) : iLowest(_Symbol, PERIOD_M1, MODE_LOW, bars + 1, 0));
      if(ih >= 0) best = (side > 0 ? iHigh(_Symbol, PERIOD_M1, ih) : iLow(_Symbol, PERIOD_M1, ih));
   }
   double fav = side * (best - en);
   if(fav < InpAlvo1Pts * _Point) return;
   double ns = best - side * InpMovelPts * _Point;
   ns = (side > 0 ? MathMax(ns, en) : MathMin(ns, en));          // no minimo, a entrada
   ns = NormalizeDouble(ns, _Digits);
   double px = (side > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK));
   double minD = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(side > 0 && ns > px - minD) return;
   if(side < 0 && ns < px + minD) return;
   if(side > 0 ? ns > sl + _Point : ns < sl - _Point)
      if(trade.PositionModify(tk, ns, tp)) Aviso("EMA55 robo: stop movido para " + DoubleToString(ns, _Digits) + " (" + IntegerToString((int)MathRound(side * (ns - en) / _Point)) + " pts)");
}

int Sinal(datetime at)
{
   MqlRates r[]; ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, PERIOD_M15, 1, 400, r) < 400) return 0;      // r[0] = vela que fechou
   double e[]; ArraySetAsSeries(e, true);
   if(CopyBuffer(hE55, 0, 1, 40, e) < 40) return 0;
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
   bool compra = e[0] > e[InpInclin] && r[0].low <= e[0] && r[0].close > e[0] && r[1].low > e[1] && up > InpAfastATR * a;
   bool venda  = e[0] < e[InpInclin] && r[0].high >= e[0] && r[0].close < e[0] && r[1].high < e[1] && dn > InpAfastATR * a;
   if(compra && (!InpFiltroH4 || tr == 1)) return 1;
   if(venda  && (!InpFiltroH4 || tr == -1)) return -1;
   return 0;
}

void OnTick()
{
   ulong tk = 0;
   if(TemPosicao(tk)) Gerenciar(tk);          // gestao a cada tick (stop movel)
   datetime t0 = iTime(_Symbol, PERIOD_M15, 0);
   if(t0 == 0 || t0 == gLastBar) return;
   gLastBar = t0;
   if(TemPosicao(tk)) return;                 // 1 posicao por vez
   // vela M15 que acabou de fechar
   int s = Sinal(t0);
   if(s == 0) return;
   double en = (s > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));
   double sl = NormalizeDouble(en - s * InpSLPts * _Point, _Digits);
   bool ok = (s > 0 ? trade.Buy(InpLote, _Symbol, 0, sl, 0, "EMA55 recuo") : trade.Sell(InpLote, _Symbol, 0, sl, 0, "EMA55 recuo"));
   if(ok) Aviso("EMA55 robo: " + (s > 0 ? "COMPRA " : "VENDA ") + _Symbol + " " + DoubleToString(InpLote, 2) + " lote | entrada " + DoubleToString(en, _Digits) +
               " | SL " + DoubleToString(sl, _Digits) + " | alvo 1 " + DoubleToString(en + s * InpAlvo1Pts * _Point, _Digits) + " -> stop movel");
   else Print("EMA55 robo: ordem recusada ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
}
