//+------------------------------------------------------------------+
//| NG1_Rompimento_3TF_Robo.mq5  v1.00                               |
//| Robo (EA) que OPERA as regras do indicador Nexus Gold 1           |
//| Rompimento 3TF, grafico XAUUSD M15.                               |
//| Sinal (vela M15 FECHADA): a vela chega a <=10% da banda superior  |
//| (inferior) de Bollinger 20/2 do M15, M30 e H1, fecha DENTRO da    |
//| banda do M15, media do H1 subindo (caindo) vs 4h antes e H4 com   |
//| EMA50 > EMA200 (<) -> COMPRA (VENDA) a favor do rompimento.       |
//| Saida: SL fixo; ao atingir o alvo 1 o stop vai p/ a entrada e     |
//| segue o preco a X pontos; fecha apos N velas.                     |
//| Backtest Python 2020-2026 c/ custo: PF ~1,2-1,3 nos 3 periodos.   |
//| Teste em conta DEMO antes. Lucro passado nao garante futuro.      |
//+------------------------------------------------------------------+
#property copyright "Nexus - robo NG1"
#property version   "1.10"
#include <Trade/Trade.mqh>

input group "=== Lote ==="
input double InpLote      = 0.01;  // Lote
input long   InpMagic     = 31031; // Numero magico
input group "=== Saida (pontos: 100 = 1,00 no preco) ==="
input int    InpSLPts     = 1100;  // Stop loss
input int    InpAlvo1Pts  = 2200;  // Alvo 1: ao atingir, stop vai para a entrada (v1.10: 2200 testou melhor que 1600)
input int    InpMovelPts  = 1100;  // Depois do alvo 1: stop movel a X pontos do topo/fundo
input int    InpMaxVelas  = 192;   // Fecha apos N velas M15
input group "=== Sinal ==="
input double InpTolPct    = 10.0;  // Toque: ate X% da largura da banda
input bool   InpFiltroH4  = true;  // So a favor do H4 (EMA50 x EMA200)
input group "=== Avisos ==="
input bool   InpPush            = false; // Push para o app MT5
input bool   InpArquivoTelegram = true;  // Gravar avisos para a ponte Telegram (nexus_sinais.txt)

CTrade trade;
int hB15, hB30, hB60, hE50, hE200;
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
   if(_Period != PERIOD_M15) Print("Aviso: NG1 foi testado em M15. Grafico atual: ", EnumToString(_Period));
   trade.SetExpertMagicNumber(InpMagic); trade.SetDeviationInPoints(50);
   hB15 = iBands(_Symbol, PERIOD_M15, 20, 0, 2.0, PRICE_CLOSE);
   hB30 = iBands(_Symbol, PERIOD_M30, 20, 0, 2.0, PRICE_CLOSE);
   hB60 = iBands(_Symbol, PERIOD_H1, 20, 0, 2.0, PRICE_CLOSE);
   hE50 = iMA(_Symbol, PERIOD_H4, 50, 0, MODE_EMA, PRICE_CLOSE);
   hE200 = iMA(_Symbol, PERIOD_H4, 200, 0, MODE_EMA, PRICE_CLOSE);
   if(hB15 == INVALID_HANDLE || hB30 == INVALID_HANDLE || hB60 == INVALID_HANDLE || hE50 == INVALID_HANDLE || hE200 == INVALID_HANDLE) return INIT_FAILED;
   gLastBar = iTime(_Symbol, _Period, 0);
   Aviso("NG1 ROBO ligado em " + _Symbol + " " + StringSubstr(EnumToString(_Period), 7) + " | lote " + DoubleToString(InpLote, 2));
   return INIT_SUCCEEDED;
}
void OnDeinit(const int r) { IndicatorRelease(hB15); IndicatorRelease(hB30); IndicatorRelease(hB60); IndicatorRelease(hE50); IndicatorRelease(hE200); }

// gestao: alvo 1 -> stop na entrada -> stop movel; tempo maximo
void Gerenciar(ulong tk)
{
   if(!PositionSelectByTicket(tk)) return;
   int side = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1);
   double en = PositionGetDouble(POSITION_PRICE_OPEN), sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
   datetime t0 = (datetime)PositionGetInteger(POSITION_TIME);
   if(TimeCurrent() - t0 >= (long)InpMaxVelas * PeriodSeconds(PERIOD_M15)) { trade.PositionClose(tk); Aviso("NG1 robo: saida por TEMPO"); return; }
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
      if(trade.PositionModify(tk, ns, tp)) Aviso("NG1 robo: stop movido para " + DoubleToString(ns, _Digits) + " (" + IntegerToString((int)MathRound(side * (ns - en) / _Point)) + " pts)");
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

void OnTick()
{
   ulong tk = 0;
   if(TemPosicao(tk)) Gerenciar(tk);          // gestao a cada tick (stop movel)
   datetime t0 = iTime(_Symbol, PERIOD_M15, 0);
   if(t0 == 0 || t0 == gLastBar) return;
   gLastBar = t0;
   if(TemPosicao(tk)) return;                 // 1 posicao por vez
   // vela M15 que acabou de fechar
   double hi = iHigh(_Symbol, PERIOD_M15, 1), lo = iLow(_Symbol, PERIOD_M15, 1), cl = iClose(_Symbol, PERIOD_M15, 1);
   int s = Sinal(t0, hi, lo, cl);
   if(s == 0) return;
   double en = (s > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));
   double sl = NormalizeDouble(en - s * InpSLPts * _Point, _Digits);
   bool ok = (s > 0 ? trade.Buy(InpLote, _Symbol, 0, sl, 0, "NG1 3TF") : trade.Sell(InpLote, _Symbol, 0, sl, 0, "NG1 3TF"));
   if(ok) Aviso("NG1 robo: " + (s > 0 ? "COMPRA " : "VENDA ") + _Symbol + " " + DoubleToString(InpLote, 2) + " lote | entrada " + DoubleToString(en, _Digits) +
               " | SL " + DoubleToString(sl, _Digits) + " | alvo 1 " + DoubleToString(en + s * InpAlvo1Pts * _Point, _Digits) + " -> stop movel");
   else Print("NG1 robo: ordem recusada ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
}
