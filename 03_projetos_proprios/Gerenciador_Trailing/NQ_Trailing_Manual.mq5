//+------------------------------------------------------------------+
//| NQ_Trailing_Manual.mq5                                           |
//| Gerencia as operacoes MANUAIS (PC ou celular) do ativo do grafico|
//|  1) Se a ordem estiver sem stop, coloca o stop inicial           |
//|  2) Ao atingir o Alvo 1, protege e passa a seguir o preco        |
//|     (mesma saida do NG1: 1600 / 1100)                            |
//| Nao abre operacoes. Precisa do MT5 do PC (ou VPS) ligado.        |
//+------------------------------------------------------------------+
#property copyright "Nexus"
#property version   "1.00"
#include <Trade\Trade.mqh>

input int    InpStopInicialPts = 1100;  // Stop inicial se a ordem estiver sem SL (0 = nao coloca)
input int    InpAlvo1Pts       = 1600;  // Lucro (pts) para comecar a seguir o preco
input int    InpMovelPts       = 1100;  // Distancia (pts) do stop movel ate o melhor preco
input bool   InpSoManuais      = true;  // true = so ordens manuais (magic 0); false = todas do ativo
input bool   InpAvisar         = true;  // Mostrar alerta quando mover o stop

CTrade trade;

int OnInit()
{
   trade.SetDeviationInPoints(50);
   EventSetTimer(1);
   Comment("NQ Trailing ativo: stop ", InpStopInicialPts, " | alvo1 ", InpAlvo1Pts, " | movel ", InpMovelPts);
   return(INIT_SUCCEEDED);
}
void OnDeinit(const int r) { EventKillTimer(); Comment(""); }
void OnTick()  { Gerenciar(); }
void OnTimer() { Gerenciar(); }

double Ajusta(double p) { return NormalizeDouble(p, _Digits); }

void Gerenciar()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double minDist = (SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) + 5) * _Point;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(InpSoManuais && PositionGetInteger(POSITION_MAGIC) != 0) continue;

      long   tipo = PositionGetInteger(POSITION_TYPE);
      double en = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      bool   compra = (tipo == POSITION_TYPE_BUY);
      double atual = compra ? bid : ask;
      double novo = sl;

      // 1) stop inicial
      if(sl == 0 && InpStopInicialPts > 0)
         novo = compra ? en - InpStopInicialPts * _Point : en + InpStopInicialPts * _Point;

      // 2) stop movel apos o alvo 1 (melhor preco desde a entrada, em M1)
      datetime t0 = (datetime)PositionGetInteger(POSITION_TIME);
      int barras = iBarShift(_Symbol, PERIOD_M1, t0) + 1;
      double melhor = atual;
      if(barras > 0)
      {
         if(compra) { int k = iHighest(_Symbol, PERIOD_M1, MODE_HIGH, barras, 0); if(k >= 0) melhor = MathMax(atual, iHigh(_Symbol, PERIOD_M1, k)); }
         else       { int k = iLowest (_Symbol, PERIOD_M1, MODE_LOW,  barras, 0); if(k >= 0) melhor = MathMin(atual, iLow (_Symbol, PERIOD_M1, k)); }
      }
      double fav = compra ? melhor - en : en - melhor;
      if(fav >= InpAlvo1Pts * _Point)
      {
         double s = compra ? MathMax(melhor - InpMovelPts * _Point, en) : MathMin(melhor + InpMovelPts * _Point, en);
         if(novo == 0 || (compra && s > novo) || (!compra && s < novo)) novo = s;
      }

      novo = Ajusta(novo);
      if(novo == 0 || novo == Ajusta(sl)) continue;
      if(compra  && (novo > bid - minDist)) continue;   // muito perto do preco
      if(!compra && (novo < ask + minDist)) continue;
      if(sl != 0 && ((compra && novo <= sl) || (!compra && novo >= sl))) continue; // nunca piora o stop
      if(trade.PositionModify(tk, novo, tp))
      {
         if(InpAvisar) Print("NQ Trailing: #", tk, " stop -> ", DoubleToString(novo, _Digits));
      }
      else Print("NQ Trailing: erro ao mover #", tk, ": ", trade.ResultRetcodeDescription());
   }
}
