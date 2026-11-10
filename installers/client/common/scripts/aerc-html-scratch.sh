#!/usr/bin/env bash

TMP_DIR="${TMPDIR:-/tmp}"
# Cria um arquivo temporário único para o HTML do e-mail
TEMP_HTML=$(mktemp "${TMP_DIR}/aerc_email_XXXXXX.html")

# Salva o stdin (o conteúdo do e-mail do aerc) em um arquivo temporário exclusivo.
RAW_MAIL=$(mktemp "${TMP_DIR}/aerc_raw_XXXXXX.eml")
cat > "$RAW_MAIL"

# Usa Python3 passando o arquivo de e-mail temporário como argumento
python3 - "$RAW_MAIL" << 'EOF' > "$TEMP_HTML"
import os
import sys
import email
import base64

try:
    raw_file = sys.argv[1]
    with open(raw_file, "rb") as f:
        content_bytes = f.read()
    
    if not content_bytes.strip():
        err_msg = "<html><body style='background:#1e1e2e;color:#cdd6f4;padding:24px;'>E-mail sem conteúdo.</body></html>"
        sys.stdout.buffer.write(err_msg.encode("utf-8"))
        sys.exit(0)

    # Tenta decodificar para string para busca de tags e cabeçalhos
    content = content_bytes.decode("utf-8", errors="replace")
    content_lower = content.lower()

    # Detecta se é um e-mail bruto completo (com cabeçalhos MIME comuns)
    # ou se é o payload já decodificado enviado pelo visualizador do Aerc
    is_raw_email = False
    if "mime-version:" in content_lower or ("subject:" in content_lower and "content-type:" in content_lower):
        is_raw_email = True

    html_content = ""
    text_content = ""
    cid_map = {}

    if is_raw_email:
        msg = email.message_from_bytes(content_bytes)
        
        def save_image(part):
            cid = part.get("Content-ID")
            if cid:
                cid_clean = cid.strip("<>")
                content_type = part.get_content_type()
                payload = part.get_payload(decode=True)
                if payload:
                    encoded = base64.b64encode(payload).decode("utf-8")
                    data_uri = f"data:{content_type};base64,{encoded}"
                    cid_map[cid_clean] = data_uri

        if msg.is_multipart():
            for part in msg.walk():
                content_type = part.get_content_type()
                if content_type.startswith("image/"):
                    save_image(part)
                elif content_type == "text/html":
                    payload = part.get_payload(decode=True)
                    charset = part.get_content_charset() or "utf-8"
                    try:
                        html_content = payload.decode(charset, errors="replace")
                    except Exception:
                        html_content = payload.decode("utf-8", errors="replace")
                elif content_type == "text/plain":
                    payload = part.get_payload(decode=True)
                    charset = part.get_content_charset() or "utf-8"
                    try:
                        text_content = payload.decode(charset, errors="replace")
                    except Exception:
                        text_content = payload.decode("utf-8", errors="replace")
        else:
            payload = msg.get_payload(decode=True)
            charset = msg.get_content_charset() or "utf-8"
            if msg.get_content_type() == "text/html":
                html_content = payload.decode(charset, errors="replace")
            else:
                text_content = payload.decode(charset, errors="replace")
    else:
        # Se NÃO for um e-mail bruto (o Aerc já decodificou e passou o payload cru do visualizador)
        if "<html" in content_lower or "<body" in content_lower or "<div" in content_lower or "<p>" in content_lower or "href=" in content_lower:
            html_content = content
        else:
            text_content = content

    # Saída do conteúdo formatado com codificação explícita UTF-8 nos bytes
    if html_content:
        # Substitui links inline cid: pelas imagens embutidas em Base64
        for cid_clean, data_uri in cid_map.items():
            html_content = html_content.replace(f"cid:{cid_clean}", data_uri)
        sys.stdout.buffer.write(html_content.encode("utf-8", errors="replace"))
    elif text_content:
        # Formata texto plano no Dark Theme do Catppuccin Mocha
        html_wrapper = f"""<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<style>
  body {{
    background-color: #1e1e2e;
    color: #cdd6f4;
    font-family: 'DejaVu Sans Mono', monospace;
    font-size: 14.5px;
    line-height: 1.6;
    padding: 28px;
    margin: 0;
  }}
  pre {{
    white-space: pre-wrap;
    word-wrap: break-word;
    margin: 0;
  }}
</style>
</head>
<body>
<pre>{text_content}</pre>
</body>
</html>"""
        sys.stdout.buffer.write(html_wrapper.encode("utf-8", errors="replace"))
    else:
        empty_msg = "<html><body style='background:#1e1e2e;color:#cdd6f4;padding:24px;'>Sem conteúdo para exibir.</body></html>"
        sys.stdout.buffer.write(empty_msg.encode("utf-8"))

except Exception as e:
    err_msg = f"<html><body style='background:#1e1e2e;color:#cdd6f4;padding:24px;'>Erro ao processar: {str(e)}</body></html>"
    sys.stdout.buffer.write(err_msg.encode("utf-8"))
EOF

# Apaga o arquivo temporário do email bruto após o processamento
rm -f "$RAW_MAIL"

# Detectar se está rodando no Termux (Android)
_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$_SCRIPT_DIR/env_detect.sh" ]; then
    source "$_SCRIPT_DIR/env_detect.sh"
elif [ -f ~/.config/i3/scripts/env_detect.sh ]; then
    source ~/.config/i3/scripts/env_detect.sh
fi

if [ "$IS_TERMUX" = true ]; then
    # Abre o e-mail no Google Chrome principal do Android usando termux-open
    termux-open "$TEMP_HTML" >/dev/null 2>&1
    # Ocultar o scratchpad do Aerc imediatamente
    i3-msg '[instance="aerc_scratch"] scratchpad show' >/dev/null 2>&1
else
    # Abre o e-mail renderizado no Google Chrome principal do PC usando setsid
    # Isso desvincula o Chrome do terminal do Aerc e garante que ele se comunique
    # com a instância principal para abrir em uma nova aba em vez de uma nova sessão/janela.
    setsid google-chrome-stable "file://$TEMP_HTML" >/dev/null 2>&1 &

    # Polling inteligente: aguarda até 2.5 segundos para a janela do Chrome surgir (apenas no PC).
    # Redirecionamos a saída do i3-msg para /dev/null para manter o script 100% silencioso.
    for i in {1..25}; do
        IF_CHROME_ACTIVE=$(i3-msg -t get_tree | grep -q '"instance":"google-chrome"' && echo "yes" || echo "no")
        
        if [ "$IF_CHROME_ACTIVE" = "yes" ]; then
            # Ocultar o scratchpad do Aerc que está aberto na tela (silencioso)
            i3-msg '[instance="aerc_scratch"] scratchpad show' >/dev/null 2>&1
            # Foca na janela principal do Chrome (com abas) no seu workspace correspondente (silencioso)
            i3-msg '[instance="google-chrome"] focus' >/dev/null 2>&1
            break
        fi
        sleep 0.1
    done
fi
