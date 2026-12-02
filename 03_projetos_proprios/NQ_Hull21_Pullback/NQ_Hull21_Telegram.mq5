//+------------------------------------------------------------------+
//| NQ_Hull21_Telegram.mq5                                           |
//| EA que NAO OPERA: so le as setas do indicador NQ Hull21          |
//| (Pullback_M20_hull) e envia o sinal para o Telegram.             |
//| Motivo de ser EA: o MT5 nao permite WebRequest em indicadores.   |
//+------------------------------------------------------------------+
#property copyright "Nexus - ponte Telegram (sem ordens)"
#property version   "1.11"
#property description "Envia os sinais do NQ Hull21 para o Telegram. Nao abre, fecha ou altera ordens."

input group "=== Telegram ==="
input string InpToken   = "";   // Token do bot (do @BotFather) - nao compartilhe
input string InpChatId  = "";   // Seu chat id (do @userinfobot)
input bool   InpTeste   = true; // Enviar mensagem de teste ao ligar
input bool   InpSemSSL  = false;// Teste: enviar por http (sem SSL). Libere tambem http://api.telegram.org no WebRequest
input group "=== Indicador ==="
input string InpIndicador = "Principal\\Pullback_M20_hull"; // Caminho do indicador dentro de MQL5\Indicators (pasta\nome, sem .mq5)
input bool   InpPushMT5   = false; // Tambem enviar push para o app MT5 do celular

int      hInd = INVALID_HANDLE;
datetime gLastBar = 0;

string UrlEncode(const string s)
{
   uchar b[]; StringToCharArray(s, b, 0, WHOLE_ARRAY, CP_UTF8);
   string out = "";
   for(int i = 0; i < ArraySize(b) - 1; i++)
   {
      uchar c = b[i];
      if((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.' || c == '~')
         out += CharToString(c);
      else out += StringFormat("%%%02X", c);
   }
   return out;
}

bool SendTelegram(const string text)
{
   if(InpToken == "" || InpChatId == "") { Print("Telegram: preencha Token e Chat id."); return false; }
   string tok = InpToken, cid = InpChatId;
   StringTrimLeft(tok); StringTrimRight(tok); StringTrimLeft(cid); StringTrimRight(cid);   // remove espacos colados sem querer
   // GET simples (sem corpo): funciona na maioria das instalacoes do MT5
   string url = (InpSemSSL ? "http" : "https") + "://api.telegram.org/bot" + tok + "/sendMessage?chat_id=" + UrlEncode(cid) + "&text=" + UrlEncode(text);
   char data[], result[]; string headers;
   ArrayResize(data, 0);
   ResetLastError();
   int code = WebRequest("GET", url, "", 10000, data, result, headers);
   if(code == -1)
   {
      int e = GetLastError();
      Print("Telegram: WebRequest falhou, erro ", e,
            (e == 4014 ? " - URL nao liberada: Ferramentas > Opcoes > Expert Advisors > Permitir WebRequest > https://api.telegram.org" : ""));
      return false;
   }
   string resp = CharArrayToString(result, 0, WHOLE_ARRAY, CP_UTF8);
   if(code != 200)
   {
      string dica = "";
      if(code == 401 || code == 404) dica = " - token errado ou revogado (copie o token novo do @BotFather)";
      else if(code == 400) dica = " - chat id errado, ou voce ainda nao apertou INICIAR no seu bot";
      else if(code == 403) dica = " - o bot foi bloqueado: abra o bot no Telegram e aperte INICIAR";
      else if(code >= 1000) dica = " - erro de conexao do MT5 (internet/antivirus/firewall bloqueando o terminal)";
      Print("Telegram: resposta ", code, dica, " | ", resp);
      return false;
   }
   Print("Telegram: mensagem enviada.");
   return true;
}

int OnInit()
{
   hInd = iCustom(_Symbol, _Period, InpIndicador);
   if(hInd == INVALID_HANDLE) { Print("Nao achei o indicador '", InpIndicador, "' na pasta Indicators."); return INIT_FAILED; }
   gLastBar = iTime(_Symbol, _Period, 0);     // nao reenvia sinais antigos
   if(InpTeste)
      SendTelegram("Nexus Hull21 conectado: " + _Symbol + " " + StringSubstr(EnumToString(_Period), 7) + ". Voce recebera os sinais aqui.");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) { if(hInd != INVALID_HANDLE) IndicatorRelease(hInd); }

void OnTick()
{
   datetime t0 = iTime(_Symbol, _Period, 0);
   if(t0 == gLastBar) return;                 // so uma vez por candle novo
   if(BarsCalculated(hInd) < Bars(_Symbol, _Period)) return;   // espera o indicador terminar o candle novo
   gLastBar = t0;
   // buffers do indicador: 0 Hull, 3 seta compra, 4 seta venda, 5 ATR. Vela 1 = ultima fechada.
   double buy[1], sell[1], hull[1], atr[1];
   if(CopyBuffer(hInd, 3, 1, 1, buy) != 1 || CopyBuffer(hInd, 4, 1, 1, sell) != 1) return;
   int side = 0;
   if(buy[0]  != EMPTY_VALUE && buy[0]  != 0) side = 1;
   if(sell[0] != EMPTY_VALUE && sell[0] != 0) side = -1;
   if(side == 0) return;
   double entry = iOpen(_Symbol, _Period, 0);
   string sl = "-";
   if(CopyBuffer(hInd, 0, 1, 1, hull) == 1 && CopyBuffer(hInd, 5, 1, 1, atr) == 1)
   {
      double s = (side > 0) ? MathMin(iLow(_Symbol, _Period, 1), hull[0]) - 0.12 * atr[0]
                            : MathMax(iHigh(_Symbol, _Period, 1), hull[0]) + 0.12 * atr[0];
      sl = DoubleToString(s, _Digits) + " (" + IntegerToString((int)MathRound(MathAbs(entry - s) / _Point)) + " pts)";
   }
   string msg = (side > 0 ? "COMPRA " : "VENDA ") + _Symbol + " " + StringSubstr(EnumToString(_Period), 7) +
                "\nNQ Hull21 Pullback" +
                "\nEntrada ~" + DoubleToString(entry, _Digits) +
                "\nStop " + sl +
                "\nHora " + TimeToString(t0, TIME_DATE | TIME_MINUTES);
   SendTelegram(msg);
   if(InpPushMT5) SendNotification(msg);
}
