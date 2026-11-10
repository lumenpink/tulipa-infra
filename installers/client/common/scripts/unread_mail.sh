#!/usr/bin/env bash

# 1. Buscar os caminhos (Path) locais configurados no mbsyncrc
MBSYNCRC="$HOME/.mbsyncrc"
if [ -f "$MBSYNCRC" ]; then
    # Extrair os caminhos que começam com "Path" (case-insensitive) e expandir o "~" para a home do usuário
    MAIL_DIRS=$(grep -i "^[[:space:]]*Path[[:space:]]" "$MBSYNCRC" | awk '{print $2}' | sed "s|^~|$HOME|")
fi

# Fallback para o diretório de email padrão caso o arquivo não exista ou não tenha Paths
if [ -z "$MAIL_DIRS" ]; then
    MAIL_DIRS="$HOME/.mail/"
fi

TOTAL_UNREAD=0

for dir in $MAIL_DIRS; do
    # Garantir que o diretório existe antes de rodar o find
    if [ -d "$dir" ]; then
        # Contar arquivos nas subpastas new/ (desconsiderando arquivos ocultos e pastas de lixeira/spam)
        NEW_COUNT=$(find "$dir" -path "*/new/*" -type f ! -name ".*" ! -path "*/Lixeira/*" ! -path "*/Trash/*" ! -path "*/Spam/*" ! -path "*/Junk/*" ! -path "*/Rascunhos/*" ! -path "*/Drafts/*" 2>/dev/null | wc -l || echo "0")
        # Contar arquivos nas subpastas cur/ sem a flag 'S' (não lidos, desconsiderando arquivos ocultos e lixeira/spam)
        CUR_COUNT=$(find "$dir" -path "*/cur/*" -type f ! -name ".*" ! -name "*:2,*S*" ! -path "*/Lixeira/*" ! -path "*/Trash/*" ! -path "*/Spam/*" ! -path "*/Junk/*" ! -path "*/Rascunhos/*" ! -path "*/Drafts/*" 2>/dev/null | wc -l || echo "0")
        
        TOTAL_UNREAD=$((TOTAL_UNREAD + NEW_COUNT + CUR_COUNT))
    fi
done

# 2. Contar arquivos pendentes na fila de saída (Outbox) do msmtpq
PENDING_OUTBOX=$(find ~/.msmtp.queue -name "*.mail" 2>/dev/null | wc -l || echo "0")

# 3. Formatar a saída da barra de status
OUTPUT=""

if [ "$TOTAL_UNREAD" -gt 0 ]; then
    OUTPUT="✉️ $TOTAL_UNREAD"
fi

if [ "$PENDING_OUTBOX" -gt 0 ]; then
    if [ -n "$OUTPUT" ]; then
        OUTPUT="$OUTPUT  📤 $PENDING_OUTBOX"
    else
        OUTPUT="📤 $PENDING_OUTBOX"
    fi
fi

# Retornar o resultado para a barra
echo "$OUTPUT"
