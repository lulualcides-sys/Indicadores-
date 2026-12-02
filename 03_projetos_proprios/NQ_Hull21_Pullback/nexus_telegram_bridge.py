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
import os, time, json, ssl, socket, urllib.request, urllib.parse
try:
    import truststore            # usa os certificados do Windows (os mesmos do navegador)
    truststore.inject_into_ssl()
    USANDO_WINDOWS_CERTS = True
except Exception:
    USANDO_WINDOWS_CERTS = False

def quem_intercepta():
    """Mostra quem assinou o certificado recebido para api.telegram.org (diagnostico, nao envia nada)."""
    try:
        ctx = ssl.create_default_context(); ctx.check_hostname = False; ctx.verify_mode = ssl.CERT_NONE
        with socket.create_connection(("api.telegram.org", 443), timeout=10) as sock:
            with ctx.wrap_socket(sock, server_hostname="api.telegram.org") as ss:
                der = ss.getpeercert(binary_form=True)
        import tempfile
        pem = ssl.DER_cert_to_PEM_cert(der)
        f = tempfile.NamedTemporaryFile("w", suffix=".pem", delete=False); f.write(pem); f.close()
        info = ssl._ssl._test_decode_cert(f.name); os.unlink(f.name)
        emissor = ", ".join("=".join(x) for t in info.get("issuer", ()) for x in t)
        return emissor
    except Exception as e:
        return "nao consegui ler (%s)" % e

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
    print("Certificados do Windows (truststore):", "SIM" if USANDO_WINDOWS_CERTS else "NAO - rode: python -m pip install truststore")
    pos = int(open(POS).read()) if os.path.exists(POS) else (os.path.getsize(SINAIS) if os.path.exists(SINAIS) else 0)
    print("Ponte Nexus -> Telegram rodando. Lendo:", SINAIS)
    try:
        enviar(token, chat, "Ponte Nexus -> Telegram ligada no PC.")
    except Exception as e:
        print("\nFALHOU ao conectar no Telegram:", e)
        print("Certificado recebido foi emitido por:", quem_intercepta())
        print("O Telegram usa emissor 'Go Daddy'. Se aparecer outro nome, e esse programa que esta interceptando o HTTPS.")
        input("\nAperte Enter para sair."); return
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
