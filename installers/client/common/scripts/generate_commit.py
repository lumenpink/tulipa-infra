#!/usr/bin/env python3
import os
import sys
import subprocess
import urllib.request
import json

def get_git_diff():
    try:
        # Run git diff --staged
        res = subprocess.run(["git", "diff", "--staged"], capture_output=True, text=True, check=True)
        return res.stdout.strip()
    except subprocess.CalledProcessError as e:
        print(f"Erro ao executar git diff: {e}", file=sys.stderr)
        sys.exit(1)

def get_commit_language():
    try:
        res = subprocess.run(["git", "config", "--get", "commit.language"], capture_output=True, text=True)
        lang = res.stdout.strip().lower()
        if lang in ["pt", "portuguese", "br"]:
            return "pt"
        return "en"
    except Exception:
        return "en"

def get_max_diff_size():
    try:
        res = subprocess.run(["git", "config", "--get", "commit.maxdiff"], capture_output=True, text=True)
        val = res.stdout.strip()
        if val:
            return int(val)
        return 20000
    except Exception:
        return 20000

def load_gemini_key():
    env_path = os.path.expanduser("~/.env")
    if not os.path.exists(env_path):
        print(f"Erro: Arquivo ~/.env nao encontrado.", file=sys.stderr)
        print("Por favor, crie o arquivo ~/.env contendo a linha: GEMINI_API_KEY=sua_chave", file=sys.stderr)
        sys.exit(1)
    
    with open(env_path, "r") as f:
        for line in f:
            line = line.strip()
            if line.startswith("GEMINI_API_KEY="):
                return line.split("=", 1)[1].strip().strip('"').strip("'")
                
    print("Erro: GEMINI_API_KEY nao configurada no seu ~/.env", file=sys.stderr)
    sys.exit(1)

def main():
    diff = get_git_diff()
    if not diff:
        print("Erro: Nenhuma alteracao em staged (staged changes) encontrada.", file=sys.stderr)
        print("Use 'git add' para adicionar arquivos antes de gerar o commit.", file=sys.stderr)
        sys.exit(1)
    
    max_diff = get_max_diff_size()
    original_len = len(diff)
    lang = get_commit_language()
    
    if original_len > max_diff:
        diff = diff[:max_diff]
        if lang == "en":
            diff += f"\n\n[Diff truncated to save tokens: {original_len} characters reduced to {max_diff}]"
        else:
            diff += f"\n\n[Diff truncado para economizar tokens: {original_len} caracteres reduzidos para {max_diff}]"

    api_key = load_gemini_key()
    
    if lang == "en":
        prompt = (
            "You are an automatic commit message generator following the Conventional Commits standard.\n"
            "Analyze the following staged changes (git diff --staged) and generate a suitable commit message.\n"
            "Rules:\n"
            "1. Use the format: <type>(<scope>): <short description in English>\n"
            "   Followed by a more detailed description if necessary, separated by a blank line.\n"
            "2. The type must be one of: feat, fix, docs, style, refactor, perf, test, build, ci, chore, revert.\n"
            "3. Do not include markdown code blocks (e.g. ```), HTML tags, or any other formatting characters.\n"
            "4. Return ONLY the raw commit message text and absolutely nothing else (no explanations, no introductions).\n"
            "5. Write the message in English.\n\n"
            f"Staged changes:\n{diff}"
        )
    else:
        prompt = (
            "Voce eh um gerador automatico de mensagens de commit seguindo o padrao Conventional Commits.\n"
            "Analise a seguinte alteracao staged (git diff --staged) e gere uma mensagem de commit adequada.\n"
            "Regras:\n"
            "1. Use o formato: <tipo>(<escopo>): <descricao curta em portugues>\n"
            "   Seguido por uma descricao mais detalhada se necessario, separada por uma linha em branco.\n"
            "2. O tipo deve ser um de: feat, fix, docs, style, refactor, perf, test, build, ci, chore, revert.\n"
            "3. Nao inclua blocos de codigo markdown (como ```), tags HTML ou outros caracteres de formatacao.\n"
            "4. Retorne APENAS o texto da mensagem de commit, sem qualquer outro texto de introducao ou explicacao.\n"
            "5. Escreva a mensagem em portugues.\n\n"
            f"Alteracoes staged:\n{diff}"
        )

    # Call Gemini API
    url = f"https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-lite-latest:generateContent?key={api_key}"
    payload = {
        "contents": [{
            "parts": [{
                "text": prompt
            }]
        }]
    }
    
    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST"
    )
    
    try:
        with urllib.request.urlopen(req) as response:
            res_data = json.loads(response.read().decode("utf-8"))
            commit_msg = res_data['candidates'][0]['content']['parts'][0]['text'].strip()
            
            # Clean up potential markdown formatting (sometimes LLMs wrap in ```commit or similar anyway)
            if commit_msg.startswith("```"):
                lines = commit_msg.splitlines()
                if lines[0].startswith("```"):
                    lines = lines[1:]
                if lines and lines[-1].strip() == "```":
                    lines = lines[:-1]
                commit_msg = "\n".join(lines).strip()
                
            print(commit_msg)
    except Exception as e:
        print(f"Erro ao chamar API do Gemini: {e}", file=sys.stderr)
        sys.exit(1)

if __name__ == "__main__":
    main()
