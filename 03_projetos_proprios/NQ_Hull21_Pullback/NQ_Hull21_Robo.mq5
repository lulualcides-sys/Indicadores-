//+------------------------------------------------------------------+
//| NQ_Hull21_Robo.mq5  v1.00                                        |
//| Robo (EA) que OPERA com as mesmas regras do indicador            |
//| NQ Hull21 Pullback (Pullback_M20_hull), grafico XAUUSD M20.      |
//| Entrada: candle FECHADO, ordem a mercado na abertura do proximo.  |
//| Saida: trava 40% do lucro apos 1R + trailing 2 ATR apos 1.5R     |
//|        (ou TP unico 1.5R), saida por tempo 5760 min.             |
//| Igual ao indicador: 1 posicao por vez. Limites extras desligados. |
//| TESTE EM CONTA DEMO ANTES. Backtest com custo ~ empate.          |
//+------------------------------------------------------------------+
#property copyright "Nexus - robo Hull21"
#property version   "1.00"
#include <Trade/Trade.mqh>

enum ENUM_SAIDA { SAIDA_TRAIL=0, // Trava lucro + trailing (igual ao indicador)
                  SAIDA_TP=1 };  // TP unico em R

input group "=== Lote e limites opcionais (0/false = desligado) ==="
input double InpLote          = 0.01;  // Lote fixo
input double InpPerdaDiaUSD   = 0;     // Perda maxima no dia (US$). 0 = desligado
input int    InpMaxTradesDia  = 0;     // Maximo de operacoes por dia. 0 = sem limite
input int    InpMaxSpreadPts  = 0;     // Nao entra se o spread for maior (pontos). 0 = desligado
input long   InpMagic         = 21021; // Numero magico (identifica as ordens deste robo)
input group "=== Horario (hora do SERVIDOR da corretora) ==="
input bool   InpUsarHorario   = false; // Operar so dentro do horario
input int    InpHoraIni       = 9;     // Hora inicial (inclusive)
input int    InpHoraFim       = 21;    // Hora final (nao entra a partir desta hora)
input group "=== Saida ==="
input ENUM_SAIDA InpSaida     = SAIDA_TRAIL; // Modo de saida
input double InpTP_R          = 1.50;  // TP em R (modo TP unico)
input double InpBE_R          = 1.00;  // Trava lucro quando lucro >= X R
input double InpBELockR       = 0.30;  // Lucro minimo travado (R)
input double InpLockPct       = 40.0;  // Trava no minimo X% do maior lucro
input double InpTrailStartR   = 1.50;  // Trailing a partir de X R
input double InpTrailATR      = 2.00;  // Distancia do trailing em ATR
input group "=== Avisos ==="
input bool   InpPush          = false; // Push para o app MT5 do celular
input bool   InpArquivoTelegram = true;// Gravar avisos no arquivo da ponte Telegram (nexus_sinais.txt)

CTrade   trade;
datetime gLastBar = 0;
int      gDayKey = 0;
bool     gParadoHoje = false;

//--------------------------------------------------- utilidades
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
int DayKey(datetime t) { MqlDateTime d; TimeToStruct(t, d); return d.year * 10000 + d.mon * 100 + d.day; }
datetime DayStart(datetime t) { MqlDateTime d; TimeToStruct(t, d); d.hour = 0; d.min = 0; d.sec = 0; return StructToTime(d); }

bool TemPosicao(ulong &ticket)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(PositionSelectByTicket(t) && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic)
      { ticket = t; return true; }
   }
   return false;
}

// resultado do dia (fechadas deste robo) e numero de entradas no dia
void ResultadoDia(double &lucro, int &entradas)
{
   lucro = 0; entradas = 0;
   if(!HistorySelect(DayStart(TimeCurrent()), TimeCurrent() + 60)) return;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong d = HistoryDealGetTicket(i);
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol || HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
      lucro += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP) + HistoryDealGetDouble(d, DEAL_COMMISSION);
      if(HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN) entradas++;
   }
}

//--------------------------------------------------- calculo Hull21 (copia do indicador)
double WmaC(const MqlRates &r[], const int i, const int len)
{
   double t = 0, w = 0;
   for(int k = 0; k < len; k++) { double ww = (double)(len - k); t += r[i - k].close * ww; w += ww; }
   return t / w;
}
// preenche atr/hull/ema da serie e devolve n; r[0] = mais antiga, r[n-1] = vela em formacao
int Serie(MqlRates &r[], double &atr[], double &ema[], double &hull[])
{
   ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, _Period, 0, 600, r);
   if(n < 300) return 0;
   double diff[]; ArrayResize(atr, n); ArrayResize(ema, n); ArrayResize(diff, n); ArrayResize(hull, n);
   for(int i = 0; i < n; i++)
   {
      double tr = (i > 0 ? MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - r[i-1].close), MathAbs(r[i].low - r[i-1].close))) : r[i].high - r[i].low);
      if(i == 0) { atr[i] = tr; ema[i] = r[i].close; }
      else { atr[i] = (1.0/14.0) * tr + (1.0 - 1.0/14.0) * atr[i-1]; ema[i] = (2.0/56.0) * r[i].close + (1.0 - 2.0/56.0) * ema[i-1]; }
      diff[i] = (i >= 20 ? 2.0 * WmaC(r, i, 10) - WmaC(r, i, 21) : 0);
      if(i >= 24) { double t = 0; for(int k = 0; k < 5; k++) t += (5.0 - k) * diff[i - k]; hull[i] = t / 15.0; } else hull[i] = 0;
   }
   return n;
}

//--------------------------------------------------- gestao da posicao (no fechamento de cada vela)
void Gerenciar(const ulong ticket, const MqlRates &r[], const double &atr[], const int n)
{
   if(!PositionSelectByTicket(ticket)) return;
   long   type = PositionGetInteger(POSITION_TYPE);
   int    side = (type == POSITION_TYPE_BUY ? 1 : -1);
   double en   = PositionGetDouble(POSITION_PRICE_OPEN);
   double sl   = PositionGetDouble(POSITION_SL);
   double tp   = PositionGetDouble(POSITION_TP);
   datetime t0 = (datetime)PositionGetInteger(POSITION_TIME);
   string gv = "NQH21_R_" + IntegerToString((long)ticket);
   double dist = GlobalVariableCheck(gv) ? GlobalVariableGet(gv) : MathAbs(en - sl);
   if(dist <= 0) return;

   // saida por tempo (5760 minutos)
   if(TimeCurrent() - t0 >= 5760 * 60) { trade.PositionClose(ticket); Aviso("Hull21 robo: saida por TEMPO " + _Symbol); return; }
   if(InpSaida != SAIDA_TRAIL) return;

   // maior preco a favor desde a entrada (velas fechadas)
   int k = n - 2; double best = en;
   for(int i = k; i >= 0 && r[i].time + PeriodSeconds() > t0; i--)
      best = (side > 0 ? MathMax(best, r[i].high) : MathMin(best, r[i].low));
   double fav = side * (best - en), ns = sl;
   if(fav >= InpBE_R * dist)
   { double lk = MathMax(InpBELockR * dist, InpLockPct / 100.0 * fav); double be = en + side * lk; ns = (side > 0 ? MathMax(ns, be) : MathMin(ns, be)); }
   if(fav >= InpTrailStartR * dist)
   { double t = best - side * InpTrailATR * atr[k]; ns = (side > 0 ? MathMax(ns, t) : MathMin(ns, t)); }
   ns = NormalizeDouble(ns, _Digits);
   // respeita distancia minima da corretora
   double px = (side > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK));
   double minD = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(side > 0 && ns > px - minD) return;
   if(side < 0 && ns < px + minD) return;
   if(side > 0 ? ns > sl + _Point : ns < sl - _Point)
      if(trade.PositionModify(ticket, ns, tp))
         Aviso("Hull21 robo: stop movido para " + DoubleToString(ns, _Digits) + " (" + IntegerToString((int)MathRound(side * (ns - en) / _Point)) + " pts)");
}

//--------------------------------------------------- EA
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(50);
   if(_Period != PERIOD_M20) Print("Aviso: regras feitas para M20. Grafico atual: ", EnumToString(_Period));
   gLastBar = iTime(_Symbol, _Period, 0);   // nao entra em sinal antigo ao ligar
   Aviso("Hull21 ROBO ligado em " + _Symbol + " " + StringSubstr(EnumToString(_Period), 7) + " | lote " + DoubleToString(InpLote, 2));
   return INIT_SUCCEEDED;
}

void OnTick()
{
   // trava de perda diaria (fechadas + aberta)
   if(DayKey(TimeCurrent()) != gDayKey) { gDayKey = DayKey(TimeCurrent()); gParadoHoje = false; }
   double lucroDia; int entradasDia; ResultadoDia(lucroDia, entradasDia);
   ulong tk = 0; bool aberta = TemPosicao(tk);
   double flut = (aberta && PositionSelectByTicket(tk)) ? PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP) : 0;
   if(InpPerdaDiaUSD > 0 && !gParadoHoje && lucroDia + flut <= -InpPerdaDiaUSD)
   {
      if(aberta) trade.PositionClose(tk);
      gParadoHoje = true;
      Aviso("Hull21 robo: PERDA MAXIMA DO DIA atingida (" + DoubleToString(lucroDia + flut, 2) + " US$). Parado ate amanha.");
      return;
   }

   datetime t0 = iTime(_Symbol, _Period, 0);
   if(t0 == 0 || t0 == gLastBar) return;    // resto so uma vez por vela nova
   gLastBar = t0;

   MqlRates r[]; double atr[], ema[], hull[];
   int n = Serie(r, atr, ema, hull);
   if(n == 0) return;
   if(aberta) { Gerenciar(tk, r, atr, n); return; }   // 1 posicao por vez
   if(gParadoHoje || (InpMaxTradesDia > 0 && entradasDia >= InpMaxTradesDia)) return;

   if(InpUsarHorario)
   { MqlDateTime d; TimeToStruct(t0, d); if(d.hour < InpHoraIni || d.hour >= InpHoraFim) return; }
   if(InpMaxSpreadPts > 0 && SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpreadPts) return;

   // sinal na ultima vela FECHADA (k)
   int k = n - 2;
   double h = hull[k], o = hull[k-1], c = r[k].close, a = atr[k];
   if(a <= 0) return;
   double body = (c - r[k].open) / MathMax(1e-8, r[k].high - r[k].low);
   int s = 0;
   if(h > o && c > h && r[k].low < h && c > ema[k] && body > 0.15) s = 1;
   else if(h < o && c < h && r[k].high > h && c < ema[k] && body < -0.15) s = -1;
   if(s == 0) return;
   double sl = (s > 0 ? MathMin(r[k].low, h) - 0.12 * a : MathMax(r[k].high, h) + 0.12 * a);
   double en = (s > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));
   double risk = s * (en - sl);
   if(!(risk >= 0.12 * a && risk <= 3.0 * a)) return;
   sl = NormalizeDouble(sl, _Digits);
   double tp = (InpSaida == SAIDA_TP ? NormalizeDouble(en + s * InpTP_R * risk, _Digits) : 0);

   bool ok = (s > 0 ? trade.Buy(InpLote, _Symbol, 0, sl, tp, "NQ Hull21") : trade.Sell(InpLote, _Symbol, 0, sl, tp, "NQ Hull21"));
   if(ok && TemPosicao(tk))
   {
      GlobalVariableSet("NQH21_R_" + IntegerToString((long)tk), risk);   // risco inicial (R) para o trailing
      Aviso("Hull21 robo: " + (s > 0 ? "COMPRA " : "VENDA ") + _Symbol + " " + DoubleToString(InpLote, 2) +
            " lote | entrada " + DoubleToString(en, _Digits) + " | SL " + DoubleToString(sl, _Digits) +
            " (" + IntegerToString((int)MathRound(risk / _Point)) + " pts)" + (tp > 0 ? " | TP " + DoubleToString(tp, _Digits) : " | saida: trava + trailing"));
   }
   else if(!ok) Print("Hull21 robo: ordem recusada ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
}
