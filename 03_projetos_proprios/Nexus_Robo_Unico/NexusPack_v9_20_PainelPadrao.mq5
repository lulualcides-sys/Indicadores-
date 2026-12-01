//+------------------------------------------------------------------+
//| NexusPack_v9.20 - XAUUSD (ROBO UNICO) - painel e setas padrao Nexus |
//| As estrategias candidatas S1-S3 + S5/S6 (+S4 opcional) num indicador so,      |
//| rodando ao mesmo tempo, cada uma no seu timeframe proprio        |
//| (M30 e H1), em qualquer grafico. CANDIDATO DE PESQUISA.          |
//| NAO compilado no MetaEditor por quem escreveu.                   |
//| Sinais so em barra FECHADA (sem repintura). Setas = objetos.     |
//+------------------------------------------------------------------+
#property copyright "Nexus Quant"
#property version   "9.20"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

input int  InpGmtOffset = 0;       // Fuso do servidor vs UTC em horas. AJUSTAR.
input bool InpS1 = true;           // S1 M30 Donchian36+ER>=0.40, 07-17 UTC (stop 2 ATR, alvo 3R)
input bool InpS2 = true;           // S2 H1 Pullback EMA21 a favor da EMA200 (stop 3 ATR, alvo 3R)
input bool InpS3 = true;           // S3 H1 RSI(2) extremo a favor da EMA200 (stop 3 ATR, alvo 1.5R)
input bool InpS4 = false;          // S4 H1 Rompimento da faixa asiatica (opcional; fraco com custo alto)
input bool InpS5 = true;           // S5 H1 Donchian100 + ER>=0.30, 07-17 UTC (stop 3 ATR, alvo 3R)
input bool InpS6 = true;           // S6 H1 Rompimento max/min do dia anterior + ER>=0.35, 07-17 UTC (stop 3 ATR, alvo 3R)
input bool InpS7 = true;           // S7 M30 ER20 Breakout (12 barras), 07-17 UTC (stop 4 ATR, alvo 3R)
input bool InpS8 = true;           // S8 M30 Asia Trend Break, 07-12 UTC (stop 4 ATR, alvo 3R)
input bool InpS9 = true;           // S9 M30 EMA21 pullback + RSI/MACD, 07-17 UTC (stop 4 ATR, alvo 2R)
enum ENUM_NX_PRESET
{
   NX_V9 = 0,     // v9: confluencia>=2, stop fixo, alvo 4R (menos entradas, mais qualidade)
   NX_V10 = 1,    // v10: confluencia>=1, stop fixo, alvo 3R (mais entradas)
   NX_MANUAL = 2  // Manual: usa InpMinConf e InpFixedRR abaixo
};
input ENUM_NX_PRESET InpPreset = NX_V9;   // Preset
input int    InpMinConf = 2;         // (Manual) Confluencia: minimo de OUTRAS estrategias na mesma direcao
input int    InpConfHours = 3;       // Janela da confluencia em horas
input int    InpMaxBars = 96;        // Saida por tempo em barras M30 (96 = 48h)
input double InpBank = 100.0;        // Banca (US$) para o lote sugerido
input double InpRiskPct = 2.0;       // Risco por operacao (%) para o lote sugerido
input double InpFixedStopUSD = 25.0; // 0 = stop em ATR. >0 = stop FIXO em US$ de preco (0.01 lote = 1 oz => perda = este valor). Perfil 'controlado': 20
input double InpFixedRR = 4.0;       // (Manual) Alvo em R com stop fixo
input double InpCostUSD = 1.20;       // Custo por oz (spread+comissao) em US$ de preco, descontado do total de pontos
input double InpTextATR = 0.7;       // Distancia do texto SL/TP em relacao a seta (em ATR). Ajuste se sobrepor
input int  InpHistory = 2000;      // Barras de historico por timeframe (2000 M30 ~ 2 meses). Mais = mais lento
input bool InpAlert = true;
input bool InpPanel = true;

#define NS 10   // indices 1..9 usados

double   g_stop[NS]   = {0, 2.0, 3.0, 3.0, 2.0, 3.0, 3.0, 4.0, 4.0, 4.0};
double   g_rr[NS]     = {0, 3.0, 3.0, 1.5, 3.0, 3.0, 3.0, 3.0, 3.0, 2.0};
int      g_maxb[NS]   = {0, 64, 48, 48, 48, 48, 48, 48, 48, 48};
int      g_tfsec[NS]  = {0, 1800, 3600, 3600, 3600, 3600, 3600, 1800, 1800, 1800};
color    g_col[NS]    = {0, clrDodgerBlue, clrLime, clrOrange, clrMagenta, clrAqua, clrYellow, clrWhite, clrRed, clrSpringGreen};
string   g_name[NS]   = {"", "S1 M30 Donchian", "S2 H1 EMA pullback", "S3 H1 RSI2", "S4 H1 Asia", "S5 H1 Donchian100", "S6 H1 Rompe dia anterior", "S7 M30 ER20 Brk", "S8 M30 Asia Trend", "S9 M30 EMA RSI MACD"};

datetime g_sigTime[NS];
int      g_sigDir[NS];
double   g_sigEntry[NS], g_sigSL[NS], g_sigTP[NS];
datetime g_lastBar30 = 0, g_lastBar60 = 0;
bool     g_started = false;
int      g_minConf = 2;
int      hE50 = INVALID_HANDLE, hE200 = INVALID_HANDLE;
double   g_sGp = 0, g_sGl = 0;           // ganhos/perdas liquidos (US$ preco) para PF
bool     g_open = false;                 // operacao virtual em aberto
double   g_rrFix = 4.0;

int OnInit()
{
   IndicatorSetString(INDICATOR_SHORTNAME, "Nexus Robo Unico v9");
   if(InpPreset == NX_V9)       { g_minConf = 2; g_rrFix = 4.0; }
   else if(InpPreset == NX_V10) { g_minConf = 1; g_rrFix = 3.0; }
   else                         { g_minConf = InpMinConf; g_rrFix = InpFixedRR; }
   for(int i = 0; i < NS; i++) { g_sigTime[i] = 0; g_sigDir[i] = 0; g_sigEntry[i] = 0; g_sigSL[i] = 0; g_sigTP[i] = 0; }
   g_started = false; g_alertT = 0;
   hE50  = iMA(_Symbol, PERIOD_H4, 50,  0, MODE_EMA, PRICE_CLOSE);
   hE200 = iMA(_Symbol, PERIOD_H4, 200, 0, MODE_EMA, PRICE_CLOSE);
   EventSetTimer(1);
   return(INIT_SUCCEEDED);
}

void PnxClear();
bool FullBuild();

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(hE50 != INVALID_HANDLE) IndicatorRelease(hE50);
   if(hE200 != INVALID_HANDLE) IndicatorRelease(hE200);
   ObjectsDeleteAll(0, "NXP");
   PnxClear();
   Comment("");
}

// ---------------- PAINEL GRAFICO (objetos PNX_*, nao apagados pelo Resolve) ----------------
#define PNX "PNX_"
int g_prow = 0;
int g_pmax = 0;

void PnxBegin()
{
   string bg = PNX + "BG";
   if(ObjectFind(0, bg) < 0)
   {
      ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, 8);
      ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'18,22,30');
      ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, bg, OBJPROP_COLOR, clrDimGray);
      ObjectSetInteger(0, bg, OBJPROP_BACK, false);
      ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
   }
   g_prow = 0;
   g_pmax = 0;
}

void PnxAdd(string text, color col)
{
   string nm = PNX + "R" + IntegerToString(g_prow);
   if(ObjectFind(0, nm) < 0)
   {
      ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 10);
   }
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, 30 + g_prow * 17);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, col);
   ObjectSetString(0, nm, OBJPROP_TEXT, text);
   if(StringLen(text) > g_pmax) g_pmax = StringLen(text);
   g_prow++;
}

// Painel no LADO DIREITO: x calculado pela largura do grafico (refeito em CHARTEVENT_CHART_CHANGE).
void PnxEnd()
{
   int w = g_pmax * 8 + 24;
   int cw = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int x = cw - w - 80;            // 80 px = folga da escala de preco
   if(x < 4) x = 4;
   for(int q = 0; q < g_prow; q++) ObjectSetInteger(0, PNX + "R" + IntegerToString(q), OBJPROP_XDISTANCE, x + 8);
   for(int q = g_prow; q < 40; q++) ObjectDelete(0, PNX + "R" + IntegerToString(q));
   string bg = PNX + "BG";
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, 14 + g_prow * 17);
   ChartRedraw(0);
}

string Pad(string s, int n) { while(StringLen(s) < n) s += " "; return s; }

void PnxClear()
{
   ObjectsDeleteAll(0, PNX);
}

void PnxLine(string nm, datetime t1, datetime t2, double p, color c, ENUM_LINE_STYLE st, int w)
{
   if(ObjectFind(0, nm) < 0)
   {
      ObjectCreate(0, nm, OBJ_TREND, 0, t1, p, t2, p);
      ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   }
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t1);
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 1, p);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, w);
}

void PnxText(string nm, datetime t, double p, string txt, color c)
{
   if(ObjectFind(0, nm) < 0)
   {
      ObjectCreate(0, nm, OBJ_TEXT, 0, t, p);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   }
   ObjectSetInteger(0, nm, OBJPROP_TIME, 0, t);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, 0, p);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
}

string Sgn(double v, int d) { return (v >= 0 ? "+" : "-") + DoubleToString(MathAbs(v), d); }
// ---------------------------------------------------------------------------------------

int UtcHour(datetime t)
{
   MqlDateTime d; TimeToStruct(t, d);
   int h = d.hour - InpGmtOffset;
   while(h < 0)  h += 24;
   while(h > 23) h -= 24;
   return h;
}

long UtcDay(datetime t) { return (long)((t - (datetime)(InpGmtOffset * 3600)) / 86400); }

double Tr(const MqlRates &r[], int k)
{
   double a = r[k].high - r[k].low;
   double b = MathAbs(r[k].high - r[k-1].close);
   double c = MathAbs(r[k].low  - r[k-1].close);
   return MathMax(a, MathMax(b, c));
}

struct NxEv
{
   int      id;
   datetime tBar;
   datetime tClose;
   int      dir;
   double   entry, sl, tp, px, atr;
   bool     live;
   bool     done;
};
NxEv g_ev[];
int  g_nev = 0;

void Mark(int id, const MqlRates &r[], int i, int got, int dir, double atr, bool live)
{
   for(int q = g_nev - 1; q >= 0; q--)
      if(g_ev[q].id == id && g_ev[q].tBar == r[i].time) return;
   double entry = (i + 1 < got) ? r[i+1].open : r[i].close;
   double risk  = (InpFixedStopUSD > 0.0) ? InpFixedStopUSD : g_stop[id] * atr;
   double rrUse = (InpFixedStopUSD > 0.0) ? g_rrFix : g_rr[id];
   ArrayResize(g_ev, g_nev + 1);
   g_ev[g_nev].id     = id;
   g_ev[g_nev].tBar   = r[i].time;
   g_ev[g_nev].tClose = r[i].time + g_tfsec[id];
   g_ev[g_nev].dir    = dir;
   g_ev[g_nev].entry  = entry;
   g_ev[g_nev].sl     = entry - dir * risk;
   g_ev[g_nev].tp     = entry + dir * rrUse * risk;
   g_ev[g_nev].px     = (dir > 0) ? r[i].low : r[i].high;   // seta colada no candle
   g_ev[g_nev].atr    = atr;
   g_ev[g_nev].live   = live;
   g_ev[g_nev].done   = false;
   g_nev++;
}

// ROBO UNICO: confluencia (>= InpMinConf OUTRAS estrategias, mesma direcao, ultimas InpConfHours horas)
// gera UMA entrada. Uma posicao por vez: enquanto a posicao virtual (stop fixo / alvo / tempo) estiver
// aberta, nenhum novo sinal e mostrado. Entrada = abertura da barra M30 seguinte ao fechamento do sinal.
struct NxTr
{
   datetime tEnt;
   datetime tEnd;
   int      dir;
   double   ent, sl, tp;
};
datetime g_alertT = 0;
datetime g_lastEnd = 0;
int      g_sN = 0, g_sW = 0, g_sTP = 0, g_sSL = 0, g_sTM = 0;
double   g_sGross = 0, g_sNet = 0;     // em US$ de preco por oz (1 oz = 0.01 lote)
datetime g_sFirst = 0;
int      g_lastCode = 0;       // 0 aberta, 1 TP, -1 SL, 2 tempo

int      g_lastDir = 0;
double   g_lastEntry = 0, g_lastSL = 0, g_lastTP = 0;
datetime g_lastTime = 0;
string   g_lastState = "";

bool Resolve()
{
   int n = g_nev;
   int strongIdx[];
   ArrayResize(strongIdx, 0);
   for(int a = 0; a < n; a++)
   {
      int mask = 0;
      for(int b = 0; b < n; b++)
      {
         if(g_ev[b].id == g_ev[a].id || g_ev[b].dir != g_ev[a].dir) continue;
         if(g_ev[b].tClose <= g_ev[a].tClose && g_ev[b].tClose > g_ev[a].tClose - (datetime)(InpConfHours * 3600))
            mask |= (1 << g_ev[b].id);
      }
      int conf = 0;
      for(int k = 1; k < NS; k++) if(((mask >> k) & 1) != 0) conf++;
      if(conf >= g_minConf)
      {
         int m = ArraySize(strongIdx);
         ArrayResize(strongIdx, m + 1);
         strongIdx[m] = a;
      }
   }
   int ns = ArraySize(strongIdx);
   for(int p = 1; p < ns; p++)
   {
      int key = strongIdx[p];
      int q = p - 1;
      while(q >= 0 && g_ev[strongIdx[q]].tClose > g_ev[key].tClose) { strongIdx[q+1] = strongIdx[q]; q--; }
      strongIdx[q+1] = key;
   }

   MqlRates rr[];
   ArraySetAsSeries(rr, false);
   int nb = CopyRates(_Symbol, PERIOD_M30, 0, InpHistory * 2 + 700, rr);
   if(nb < MathMin(InpHistory, 1500)) return(false);
   ObjectsDeleteAll(0, "NXP");

   double F = (InpFixedStopUSD > 0.0) ? InpFixedStopUSD : 25.0;
   int lastClosed = nb - 2;
   datetime busyEnd = 0;
   int ptr = 0;
   NxTr trd[];
   ArrayResize(trd, 0);
   int sN = 0, sW = 0, sTP = 0, sSL = 0, sTM = 0;
   double sGross = 0, sNet = 0, sGp = 0, sGl = 0;
   datetime sFirst = 0;
   g_open = false;
   for(int t = 0; t < ns; t++)
   {
      int a = strongIdx[t];
      datetime tc = g_ev[a].tClose;
      int dir = g_ev[a].dir;
      if(tc <= busyEnd) continue;
      while(ptr < nb && rr[ptr].time < tc) ptr++;
      if(ptr >= nb || rr[ptr].time != tc) continue;
      int e = ptr;
      double ent = rr[e].open;
      double stop = ent - dir * F;
      double tp   = ent + dir * g_rrFix * F;
      int end = -1, res = 0;
      int jmax = MathMin(e + InpMaxBars - 1, lastClosed);
      for(int j = e; j <= jmax; j++)
      {
         bool hs = (dir > 0) ? (rr[j].low <= stop) : (rr[j].high >= stop);
         if(hs) { end = j; res = -1; break; }
         bool ht = (dir > 0) ? (rr[j].high >= tp) : (rr[j].low <= tp);
         if(ht) { end = j; res = 1; break; }
      }
      if(end < 0 && e + InpMaxBars - 1 <= lastClosed) { end = e + InpMaxBars - 1; res = 0; }
      string st = (end < 0) ? "ABERTA" : (res > 0 ? "TP" : (res < 0 ? "SL" : "TEMPO"));
      busyEnd = (end >= 0) ? rr[end].time + 1800 : D'2999.01.01';
      if(end >= 0)
      {
         double plg = (res > 0) ? g_rrFix * F : ((res < 0) ? -F : (rr[end].close - ent) * dir);
         double pln = plg - InpCostUSD;
         sN++; if(pln > 0.0) sW++;
         if(res > 0) sTP++; else if(res < 0) sSL++; else sTM++;
         sGross += plg; sNet += pln;
         if(pln > 0.0) sGp += pln; else sGl -= pln;
         if(sFirst == 0) sFirst = tc;
      }

      string nm = "NXP_" + IntegerToString((long)tc) + "_" + IntegerToString(dir);
      double exitPx = (end < 0) ? 0.0 : ((res > 0) ? tp : ((res < 0) ? stop : rr[end].close));
      string tip = (dir > 0 ? "COMPRA " : "VENDA ") + DoubleToString(ent, _Digits) + "  SL " + DoubleToString(stop, _Digits) + "  TP " + DoubleToString(tp, _Digits)
                   + (end >= 0 ? "  -> saida " + DoubleToString(exitPx, _Digits) + " [" + st + "]" : "  [aberta]");
      // seta pequena colada no candle (verde compra / vermelha venda)
      ObjectCreate(0, nm, OBJ_ARROW, 0, g_ev[a].tBar, g_ev[a].px);
      ObjectSetInteger(0, nm, OBJPROP_ARROWCODE, dir > 0 ? 233 : 234);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, dir > 0 ? ANCHOR_TOP : ANCHOR_BOTTOM);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, dir > 0 ? clrLime : clrRed);
      ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetString(0, nm, OBJPROP_TOOLTIP, tip);
      // resultado (+X / -X pts) ou "aberto"
      {
         string tn = nm + "_T";
         double off = 0.9 * g_ev[a].atr;
         double tpx = (dir > 0) ? g_ev[a].px - off : g_ev[a].px + off;
         string txt = "aberto"; color cst = clrSilver;
         if(end >= 0)
         {
            double pln0 = ((res > 0) ? g_rrFix * F : ((res < 0) ? -F : (rr[end].close - ent) * dir)) - InpCostUSD;
            long pp = (long)MathRound(pln0 / _Point);
            txt = (pp > 0 ? "+" : "") + IntegerToString(pp) + " pts"; cst = (pp > 0 ? clrLime : clrRed);
         }
         ObjectCreate(0, tn, OBJ_TEXT, 0, g_ev[a].tBar, tpx);
         ObjectSetInteger(0, tn, OBJPROP_ANCHOR, ANCHOR_CENTER);
         ObjectSetString(0, tn, OBJPROP_FONT, "Segoe UI");
         ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(0, tn, OBJPROP_COLOR, cst);
         ObjectSetInteger(0, tn, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, tn, OBJPROP_HIDDEN, true);
         ObjectSetString(0, tn, OBJPROP_TEXT, txt);
         ObjectSetString(0, tn, OBJPROP_TOOLTIP, tip);
      }
      // trajeto pontilhado entrada -> saida com pontos nas pontas
      if(end >= 0)
      {
         color pc = ((((res > 0) ? g_rrFix * F : ((res < 0) ? -F : (rr[end].close - ent) * dir)) - InpCostUSD) > 0) ? clrLime : clrRed;
         string ln = nm + "_P";
         ObjectCreate(0, ln, OBJ_TREND, 0, tc, ent, rr[end].time, exitPx);
         ObjectSetInteger(0, ln, OBJPROP_COLOR, pc); ObjectSetInteger(0, ln, OBJPROP_STYLE, STYLE_DOT);
         ObjectSetInteger(0, ln, OBJPROP_RAY_RIGHT, false); ObjectSetInteger(0, ln, OBJPROP_BACK, true);
         ObjectSetInteger(0, ln, OBJPROP_SELECTABLE, false); ObjectSetInteger(0, ln, OBJPROP_HIDDEN, true);
         ObjectSetString(0, ln, OBJPROP_TOOLTIP, tip);
         for(int k2 = 0; k2 < 2; k2++)
         {
            string dn = nm + (k2 == 0 ? "_IN" : "_OUT");
            ObjectCreate(0, dn, OBJ_ARROW, 0, (k2 == 0 ? tc : rr[end].time), (k2 == 0 ? ent : exitPx));
            ObjectSetInteger(0, dn, OBJPROP_ARROWCODE, 159);
            ObjectSetInteger(0, dn, OBJPROP_COLOR, (k2 == 0 ? clrSilver : pc));
            ObjectSetInteger(0, dn, OBJPROP_ANCHOR, ANCHOR_CENTER);
            ObjectSetInteger(0, dn, OBJPROP_SELECTABLE, false); ObjectSetInteger(0, dn, OBJPROP_HIDDEN, true);
            ObjectSetString(0, dn, OBJPROP_TOOLTIP, tip);
         }
      }
      else g_open = true;
      int nt0 = ArraySize(trd);
      ArrayResize(trd, nt0 + 1);
      trd[nt0].tEnt = tc; trd[nt0].dir = dir; trd[nt0].ent = ent; trd[nt0].sl = stop; trd[nt0].tp = tp;
      trd[nt0].tEnd = (end >= 0) ? rr[end].time + 1800 : rr[nb - 1].time + 4 * 1800;
      g_lastEnd = trd[nt0].tEnd;
      g_lastCode = (end < 0) ? 0 : (res > 0 ? 1 : (res < 0 ? -1 : 2));
      g_lastDir = dir; g_lastEntry = ent; g_lastSL = stop; g_lastTP = tp; g_lastTime = tc; g_lastState = st;
      if(e == nb - 1 && g_alertT != tc && InpAlert)
      {
         g_alertT = tc;
         Alert("Nexus ", (dir > 0 ? "COMPRA " : "VENDA "), _Symbol, " entrada ", DoubleToString(ent, _Digits),
               " SL ", DoubleToString(stop, _Digits), " TP ", DoubleToString(tp, _Digits));
      }
   }
   g_sN = sN; g_sW = sW; g_sTP = sTP; g_sSL = sSL; g_sTM = sTM; g_sGross = sGross; g_sNet = sNet; g_sFirst = sFirst; g_sGp = sGp; g_sGl = sGl;
   int ntr = ArraySize(trd);
   if(ntr > 0 && g_open)
   {
      int q = ntr - 1; int d = trd[q].dir;
      datetime endT = rr[nb - 1].time + 6 * PeriodSeconds();
      string b = "NXP_L" + IntegerToString((long)trd[q].tEnt);
      long slp = (long)MathRound(d * (trd[q].sl - trd[q].ent) / _Point), tpp = (long)MathRound(d * (trd[q].tp - trd[q].ent) / _Point);
      PnxLine(b + "_E", trd[q].tEnt, endT, trd[q].ent, clrSilver, STYLE_DOT, 1);
      PnxLine(b + "_S", trd[q].tEnt, endT, trd[q].sl, clrRed, STYLE_SOLID, 1);
      PnxLine(b + "_T", trd[q].tEnt, endT, trd[q].tp, clrLime, STYLE_SOLID, 1);
      PnxText(b + "_ET", trd[q].tEnt, trd[q].ent, (d > 0 ? "COMPRA " : "VENDA ") + DoubleToString(trd[q].ent, _Digits), clrSilver);
      PnxText(b + "_ST", endT, trd[q].sl, "SL " + DoubleToString(trd[q].sl, _Digits) + "  " + IntegerToString(slp), clrRed);
      PnxText(b + "_TT", endT, trd[q].tp, "ALVO " + DoubleToString(trd[q].tp, _Digits) + "  +" + IntegerToString(tpp), clrLime);
   }
   return(true);
}

bool ScanTF(ENUM_TIMEFRAMES tf, bool full)
{
   MqlRates r[];
   ArraySetAsSeries(r, false);
   int got = CopyRates(_Symbol, tf, 0, InpHistory + 300, r);   // r[0] = mais antiga
   if(got < MathMin(InpHistory, 1500)) return(false);           // historico ainda carregando

   double e21[], e200[], aU[], aD[], e55[], atrE[], uW[], dW[], mH[];
   ArrayResize(e21, got); ArrayResize(e200, got); ArrayResize(aU, got); ArrayResize(aD, got); ArrayResize(e55, got); ArrayResize(atrE, got); ArrayResize(uW, got); ArrayResize(dW, got); ArrayResize(mH, got);
   double mf = r[0].close, ms = r[0].close, sgn = 0.0;
   const double a21 = 2.0 / 22.0, a200 = 2.0 / 201.0, aR = 0.5;
   e21[0] = r[0].close; e200[0] = r[0].close; aU[0] = 0.0; aD[0] = 0.0;
   e55[0] = r[0].close; atrE[0] = r[0].high - r[0].low; uW[0] = 0.0; dW[0] = 0.0; mH[0] = 0.0; sgn = 0.0;
   for(int i = 1; i < got; i++)
   {
      e21[i]  = a21  * r[i].close + (1.0 - a21)  * e21[i-1];
      e200[i] = a200 * r[i].close + (1.0 - a200) * e200[i-1];
      double d = r[i].close - r[i-1].close;
      aU[i] = aR * (d > 0 ? d : 0.0)  + (1.0 - aR) * aU[i-1];
      aD[i] = aR * (d < 0 ? -d : 0.0) + (1.0 - aR) * aD[i-1];
      e55[i]  = (2.0 / 56.0) * r[i].close + (1.0 - 2.0 / 56.0) * e55[i-1];
      atrE[i] = (1.0 / 14.0) * Tr(r, i) + (1.0 - 1.0 / 14.0) * atrE[i-1];
      uW[i] = (1.0 / 14.0) * (d > 0 ? d : 0.0)  + (1.0 - 1.0 / 14.0) * uW[i-1];
      dW[i] = (1.0 / 14.0) * (d < 0 ? -d : 0.0) + (1.0 - 1.0 / 14.0) * dW[i-1];
      mf = (2.0 / 13.0) * r[i].close + (1.0 - 2.0 / 13.0) * mf;
      ms = (2.0 / 27.0) * r[i].close + (1.0 - 2.0 / 27.0) * ms;
      double macd = mf - ms;
      sgn = (i == 1 ? macd : (2.0 / 10.0) * macd + (1.0 - 2.0 / 10.0) * sgn);
      mH[i] = macd - sgn;
   }

   int last  = got - 2;                    // ultima barra FECHADA
   int start = full ? 260 : last;
   for(int i = start; i <= last; i++)
   {
      double sumTr = 0.0;
      for(int k = i - 13; k <= i; k++) sumTr += Tr(r, k);
      double atr = sumTr / 14.0;
      double rng = r[i].high - r[i].low;
      if(atr <= 0.0 || rng <= 0.0) continue;
      double body = (r[i].close - r[i].open) / rng;
      int hr = UtcHour(r[i].time);
      bool live = (!full && i == last);

      if(tf == PERIOD_M30 && InpS1 && hr >= 7 && hr < 17)
      {
         double num = MathAbs(r[i].close - r[i-20].close), den = 0.0;
         for(int k = i - 19; k <= i; k++) den += MathAbs(r[k].close - r[k-1].close);
         if(den > 0.0 && num / den >= 0.40)
         {
            double hh = r[i-36].high, ll = r[i-36].low;
            for(int k = i - 35; k <= i - 1; k++) { if(r[k].high > hh) hh = r[k].high; if(r[k].low < ll) ll = r[k].low; }
            if(r[i].close > hh + 0.10 * atr && body >  0.30) Mark(1, r, i, got,  1, atr, live);
            else if(r[i].close < ll - 0.10 * atr && body < -0.30) Mark(1, r, i, got, -1, atr, live);
         }
      }

      if(tf == PERIOD_M30 && (InpS7 || InpS8 || InpS9) && hr >= 7 && hr < 17 && i >= 30)
      {
         double aE = atrE[i];
         double bodyE = (r[i].close - r[i].open) / MathMax(1.0e-8, r[i].high - r[i].low);
         if(aE > 0.0)
         {
            if(InpS7)
            {
               double pth = 0.0;
               for(int k = i - 19; k <= i; k++) pth += MathAbs(r[k].close - r[k-1].close);
               double erE = (pth > 0.0) ? MathAbs(r[i].close - r[i-20].close) / pth : 0.0;
               if(erE >= 0.38)
               {
                  double t12 = r[i-12].high, b12 = r[i-12].low;
                  for(int k = i - 11; k <= i - 1; k++) { if(r[k].high > t12) t12 = r[k].high; if(r[k].low < b12) b12 = r[k].low; }
                  if(r[i].close > t12 + 0.10 * aE && bodyE >  0.30) Mark(7, r, i, got,  1, aE, live);
                  else if(r[i].close < b12 - 0.10 * aE && bodyE < -0.30) Mark(7, r, i, got, -1, aE, live);
               }
            }
            if(InpS8 && hr < 13)
            {
               long dyA = UtcDay(r[i].time);
               double ahA = -1.0e18, alA = 1.0e18; bool gA = false;
               for(int k = i; k >= 0 && UtcDay(r[k].time) == dyA; k--)
                  if(UtcHour(r[k].time) < 7) { gA = true; if(r[k].high > ahA) ahA = r[k].high; if(r[k].low < alA) alA = r[k].low; }
               if(gA)
               {
                  if(r[i-1].close <= ahA && r[i].close > ahA + 0.10 * aE && e21[i] > e55[i] && bodyE >  0.25) Mark(8, r, i, got,  1, aE, live);
                  else if(r[i-1].close >= alA && r[i].close < alA - 0.10 * aE && e21[i] < e55[i] && bodyE < -0.25) Mark(8, r, i, got, -1, aE, live);
               }
            }
            if(InpS9)
            {
               double rsW = (dW[i] <= 0.0) ? ((uW[i] <= 0.0) ? 50.0 : 100.0) : ((uW[i] <= 0.0) ? 0.0 : 100.0 - 100.0 / (1.0 + uW[i] / dW[i]));
               if(e21[i] > e55[i] && r[i].low < e21[i] && r[i].close > e21[i] && bodyE > 0.17 && rsW > 52.0 && rsW < 78.0 && mH[i] > 0.0) Mark(9, r, i, got,  1, aE, live);
               else if(e21[i] < e55[i] && r[i].high > e21[i] && r[i].close < e21[i] && bodyE < -0.17 && rsW > 22.0 && rsW < 48.0 && mH[i] < 0.0) Mark(9, r, i, got, -1, aE, live);
            }
         }
      }

      if(tf == PERIOD_H1)
      {
         if(InpS2)
         {
            if(e21[i] > e200[i] && r[i].low <= e21[i] && r[i].close > e21[i] && r[i].close > r[i].open) Mark(2, r, i, got,  1, atr, live);
            else if(e21[i] < e200[i] && r[i].high >= e21[i] && r[i].close < e21[i] && r[i].close < r[i].open) Mark(2, r, i, got, -1, atr, live);
         }
         if(InpS3)
         {
            double rsi = 100.0 - 100.0 / (1.0 + aU[i] / (aD[i] + 1.0e-12));
            if(rsi < 10.0 && r[i].close > e200[i]) Mark(3, r, i, got,  1, atr, live);
            else if(rsi > 90.0 && r[i].close < e200[i]) Mark(3, r, i, got, -1, atr, live);
         }
         if(InpS4 && hr >= 7 && hr < 12)
         {
            long dy = UtcDay(r[i].time);
            double ah = -1.0e18, al = 1.0e18; bool gotA = false;
            for(int k = i; k >= 0 && UtcDay(r[k].time) == dy; k--)
               if(UtcHour(r[k].time) < 7) { gotA = true; if(r[k].high > ah) ah = r[k].high; if(r[k].low < al) al = r[k].low; }
            if(gotA)
            {
               if(r[i].close > ah && body >  0.30) Mark(4, r, i, got,  1, atr, live);
               else if(r[i].close < al && body < -0.30) Mark(4, r, i, got, -1, atr, live);
            }
         }
         if((InpS5 || InpS6) && hr >= 7 && hr < 17)
         {
            double numE = MathAbs(r[i].close - r[i-20].close), denE = 0.0;
            for(int k = i - 19; k <= i; k++) denE += MathAbs(r[k].close - r[k-1].close);
            double er = numE / (denE + 1.0e-12);
            if(InpS5 && er >= 0.30)
            {
               double h100 = r[i-100].high, l100 = r[i-100].low;
               for(int k = i - 99; k <= i - 1; k++) { if(r[k].high > h100) h100 = r[k].high; if(r[k].low < l100) l100 = r[k].low; }
               if(r[i].close > h100 + 0.10 * atr && body >  0.30) Mark(5, r, i, got,  1, atr, live);
               else if(r[i].close < l100 - 0.10 * atr && body < -0.30) Mark(5, r, i, got, -1, atr, live);
            }
            if(InpS6 && er >= 0.35)
            {
               long dy = UtcDay(r[i].time);
               int kk = i;
               while(kk >= 0 && UtcDay(r[kk].time) == dy) kk--;      // ultimo dia anterior COM dados
               if(kk >= 0)
               {
                  long pday = UtcDay(r[kk].time);
                  double pdh = -1.0e18, pdl = 1.0e18;
                  while(kk >= 0 && UtcDay(r[kk].time) == pday) { if(r[kk].high > pdh) pdh = r[kk].high; if(r[kk].low < pdl) pdl = r[kk].low; kk--; }
                  if(r[i].close > pdh + 0.10 * atr && body >  0.30) Mark(6, r, i, got,  1, atr, live);
                  else if(r[i].close < pdl - 0.10 * atr && body < -0.30) Mark(6, r, i, got, -1, atr, live);
               }
            }
         }
      }
   }
   return(true);
}

string Pts(double priceDist) { return IntegerToString((long)MathRound(priceDist / _Point)); }
string SPts(double priceDist) { long v = (long)MathRound(priceDist / _Point); return (v >= 0 ? "+" : "") + IntegerToString(v); }

//--- Painel padrao Nexus (estilo NQ HULL21): lado direito, fundo escuro, rotulo | valor
void PLabel(const string key, int x, int y, const string txt, color c, int size = 9, const string font = "Segoe UI", ENUM_ANCHOR_POINT anc = ANCHOR_LEFT_UPPER)
{
   string n = PNX + key;
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true); ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   }
   ObjectSetInteger(0, n, OBJPROP_ANCHOR, anc);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, n, OBJPROP_FONT, font); ObjectSetInteger(0, n, OBJPROP_FONTSIZE, size);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c); ObjectSetString(0, n, OBJPROP_TEXT, txt);
}
void PBox(const string key, int x, int y, int w, int h, color bg, color border)
{
   string n = PNX + key;
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER); ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true); ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w); ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg); ObjectSetInteger(0, n, OBJPROP_COLOR, border);
}
string SgnI(double v) { long r = (long)MathRound(v); return (r > 0 ? "+" : "") + IntegerToString(r); }

void UpdatePanel()
{
   if(!InpPanel) return;
   const int W = 250, RH = 19, Y = 24;
   int cw = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   const int X = MathMax(0, cw - W - 12), LX = X + 12, VX = X + 112;
   const color BG = C'22,24,30', LINE = C'55,60,70', LBL = C'150,155,165', TXT = clrWhite;
   PBox("BG", X, Y, W, 12 + RH * 11, BG, LINE);
   PLabel("T1", LX, Y + 8, "NEXUS ROBÔ ÚNICO", TXT, 10, "Segoe UI Semibold");
   PLabel("T2", X + W - 10, Y + 11, _Symbol + "  " + StringSubstr(EnumToString(_Period), 7), LBL, 8, "Segoe UI", ANCHOR_RIGHT_UPPER);
   PBox("SEP0", X + 8, Y + 8 + RH + 6, W - 16, 1, LINE, LINE);
   int y = Y + 12 + RH + 4;
   // tendencia H4 (EMA50 x EMA200; diferenca < 0,2% = lateral)
   double a[1], b[1]; string tt = "—"; color tc = LBL;
   if(CopyBuffer(hE50, 0, 1, 1, a) == 1 && CopyBuffer(hE200, 0, 1, 1, b) == 1 && b[0] > 0)
   { if(MathAbs(a[0] - b[0]) / b[0] < 0.002) { tt = "LATERAL"; tc = clrGold; } else if(a[0] > b[0]) { tt = "ALTA"; tc = clrLime; } else { tt = "BAIXA"; tc = clrRed; } }
   PLabel("L1", LX, y, "Tendência", LBL); PLabel("V1", VX, y, tt, tc); y += RH;
   string sg = "—"; color sc = LBL;
   if(g_lastDir != 0) { sg = (g_lastDir > 0 ? "COMPRA  " : "VENDA  ") + TimeToString(g_lastTime, TIME_MINUTES); sc = (g_lastDir > 0 ? clrLime : clrRed); }
   PLabel("L2", LX, y, "Sinal", LBL); PLabel("V2", VX, y, sg, sc); y += RH;
   bool op = (g_open && g_lastDir != 0);
   PLabel("L3", LX, y, "Entrada", LBL); PLabel("V3", VX, y, op ? DoubleToString(g_lastEntry, _Digits) : "—", TXT); y += RH;
   PLabel("L4", LX, y, "Stop", LBL);    PLabel("V4", VX, y, op ? DoubleToString(g_lastSL, _Digits) : "—", clrRed); y += RH;
   PLabel("L5", LX, y, "Alvo", LBL);    PLabel("V5", VX, y, op ? DoubleToString(g_lastTP, _Digits) : "—", clrLime); y += RH;
   string ag = "sem posição"; color ac = LBL;
   if(op)
   {
      double px = (g_lastDir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double p = g_lastDir * (px - g_lastEntry) / _Point; ag = SgnI(p) + " pts"; ac = (p >= 0 ? clrLime : clrRed);
   }
   PLabel("L6", LX, y, "Agora", LBL); PLabel("V6", VX, y, ag, ac); y += RH;
   PBox("SEP1", X + 8, y + 2, W - 16, 1, LINE, LINE); y += 8;
   double netPts = g_sNet / _Point;
   PLabel("L7", LX, y, "Pontos", LBL); PLabel("V7", VX, y, SgnI(netPts) + " pts", (netPts >= 0 ? clrLime : clrRed)); y += RH;
   string pf = (g_sGl > 0 ? DoubleToString(g_sGp / g_sGl, 2) : "—") + "  |  " + (g_sN > 0 ? IntegerToString((int)MathRound(100.0 * g_sW / g_sN)) + "%" : "—");
   PLabel("L8", LX, y, "PF / acerto", LBL); PLabel("V8", VX, y, pf, TXT); y += RH;
   int rem = (int)(iTime(_Symbol, _Period, 0) + PeriodSeconds() - TimeCurrent()); if(rem < 0) rem = 0;
   string cd = (rem >= 3600 ? StringFormat("%d:%02d:%02d", rem / 3600, (rem % 3600) / 60, rem % 60) : StringFormat("%02d:%02d", rem / 60, rem % 60));
   PLabel("L9", LX, y, "Candle fecha", LBL); PLabel("V9", VX, y, cd, TXT);
   ChartRedraw(0);
}
bool FullBuild()
{
   ObjectsDeleteAll(0, "NXP");
   g_nev = 0; ArrayResize(g_ev, 0);
   for(int z = 0; z < NS; z++) { g_sigTime[z] = 0; g_sigDir[z] = 0; }
   g_lastDir = 0; g_lastState = ""; g_lastCode = 0; g_lastEnd = 0; g_sN = 0; g_sW = 0; g_sNet = 0; g_sGross = 0; g_sGp = 0; g_sGl = 0; g_open = false;
   bool ok = true;
   if(InpS1 || InpS7 || InpS8 || InpS9) ok = ScanTF(PERIOD_M30, true) && ok;
   if(InpS2 || InpS3 || InpS4 || InpS5 || InpS6) ok = ScanTF(PERIOD_H1, true) && ok;
   if(ok) ok = Resolve();
   g_started = ok;
   return(ok);
}
void OnTimer()
{
   if(!g_started && iTime(_Symbol, PERIOD_M30, 0) > 0 && iTime(_Symbol, PERIOD_H1, 0) > 0)
   {  if(FullBuild()) { g_lastBar30 = iTime(_Symbol, PERIOD_M30, 0); g_lastBar60 = iTime(_Symbol, PERIOD_H1, 0); } }
   UpdatePanel();
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_CHART_CHANGE) UpdatePanel();
}

int OnCalculate(const int rates_total, const int prev_calculated,
                const datetime &time[], const double &open[], const double &high[],
                const double &low[], const double &close[], const long &tick_volume[],
                const long &volume[], const int &spread[])
{
   datetime t30 = iTime(_Symbol, PERIOD_M30, 0);
   datetime t60 = iTime(_Symbol, PERIOD_H1, 0);
   if(t30 == 0 || t60 == 0) return(0);

   if(!g_started || prev_calculated == 0)
   {
      if(!FullBuild()) return(0);          // historico M30/H1 ainda carregando: tenta de novo no proximo tick/segundo
      g_lastBar30 = t30; g_lastBar60 = t60;
      UpdatePanel();
      return(rates_total);
   }
   bool changed = false;   // so recalcula quando fecha barra M30/H1 (antes refazia tudo a cada tick e travava o MT5)
   if(t30 != g_lastBar30) { g_lastBar30 = t30; changed = true; if(InpS1 || InpS7 || InpS8 || InpS9) ScanTF(PERIOD_M30, false); }
   if(t60 != g_lastBar60) { g_lastBar60 = t60; changed = true; if(InpS2 || InpS3 || InpS4 || InpS5 || InpS6) ScanTF(PERIOD_H1, false); }
   if(changed) Resolve();
   return(rates_total);
}
