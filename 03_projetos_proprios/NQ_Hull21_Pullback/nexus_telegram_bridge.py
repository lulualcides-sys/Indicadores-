"""
Nexus - ponte MT5 -> Telegram (sem instalar nada alem do Python).
O robo NQ_Hull21_Telegram grava os sinais em:
  %APPDATA%\\MetaQuotes\\Terminal\\Common\\Files\\nexus_sinais.txt
Este script le as mensagens novas a cada 5 segundos e envia para o Telegram.

Como usar:
  1) Na mesma pasta deste script, crie o arquivo  telegram_config.txt  com 2 linhas:
        TOKEN=seu_token_do_BotFather
        CHAT_ID=seu_chat_id
  2) Rode:  python nexus_telegram_bridge.py   (deixe a janela aberta)
"""
import os, time, json, urllib.request, urllib.parse

BASE = os.path.dirname(os.path.abspath(__file__))
CFG = os.path.join(BASE, "telegram_config.txt")
POS = os.path.join(BASE, "nexus_sinais.pos")
SINAIS = os.path.join(os.environ.get("APPDATA", ""), "MetaQuotes", "Terminal", "Common", "Files", "nexus_sinais.txt")

def ler_config():
    cfg = {}
    caminho = CFG
    for alt in (CFG, CFG + ".txt", os.path.join(BASE, "telegram_config")):   # Windows costuma criar .txt.txt
        if os.path.exists(alt): caminho = alt; break
    else:
        raise SystemExit("Nao achei telegram_config.txt na pasta " + BASE + ". Crie o arquivo com TOKEN= e CHAT_ID=.")
    with open(caminho, encoding="utf-8-sig") as f:
        for linha in f:
            if "=" in linha:
                k, v = linha.split("=", 1)
                cfg[k.strip().upper()] = v.strip()
    return cfg["TOKEN"], cfg["CHAT_ID"]

def enviar(token, chat, texto):
    url = f"https://api.telegram.org/bot{token}/sendMessage"
    dados = urllib.parse.urlencode({"chat_id": chat, "text": texto}).encode()
    with urllib.request.urlopen(url, data=dados, timeout=15) as r:
        return json.load(r).get("ok", False)

def main():
    token, chat = ler_config()
    pos = int(open(POS).read()) if os.path.exists(POS) else (os.path.getsize(SINAIS) if os.path.exists(SINAIS) else 0)
    print("Ponte Nexus -> Telegram rodando. Lendo:", SINAIS)
    enviar(token, chat, "Ponte Nexus -> Telegram ligada no PC.")
    while True:
        try:
            if os.path.exists(SINAIS):
                tam = os.path.getsize(SINAIS)
                if tam < pos: pos = 0                      # arquivo foi apagado/recriado
                if tam > pos:
                    with open(SINAIS, encoding="latin-1") as f:
                        f.seek(pos); novo = f.read(); pos = f.tell()
                    for msg in [m.strip() for m in novo.split("\n---\n") if m.strip() and m.strip() != "---"]:
                        ok = enviar(token, chat, msg)
                        print(time.strftime("%H:%M:%S"), "enviado" if ok else "FALHOU", "|", msg.splitlines()[0])
                    open(POS, "w").write(str(pos))
        except Exception as e:
            print("erro:", e)
        time.sleep(5)

if __name__ == "__main__":
    main()
