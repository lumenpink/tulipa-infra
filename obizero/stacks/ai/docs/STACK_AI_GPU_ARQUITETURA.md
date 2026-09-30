# Arquitetura e Implementação da Stack de IA (Ollama + Open WebUI + GPU)

Este documento descreve a implementação, decisões de engenharia, isolamento de hardware e otimizações aplicadas para a stack de Inteligência Artificial do homelab Baquara no nó `obizero`.

---

## 1. Topologia de Hardware e Isolamento da GPU

### Hardware Disponível
* **GPU Dedicada:** NVIDIA GeForce GTX 1050 Mobile (4.096 MiB VRAM, Arquitetura Pascal, Compute Capability 6.1).
* **GPU Integrada:** Intel HD Graphics 630 (Nó `/dev/dri/renderD128`, com suporte a Intel QuickSync Video).
* **Sistema Operacional:** Debian GNU/Linux 13 (Trixie), Kernel 6.12.
* **Driver NVIDIA:** 550.163.01 (Branch de produção oficial do Debian com suporte a CUDA 12.4).

### Isolamento da GeForce para IA (Opção B)
Para evitar que transcodificações de vídeo concorrentes causassem falta de memória (*Out of Memory - OOM*) na GPU de 4 GB:
1. **Jellyfin e Unmanic:** Foram desvinculados do driver NVIDIA e migrados para o **Intel QuickSync** (`/dev/dri/renderD128`).
2. **Resultado:** 100% dos 4.096 MiB de VRAM da GeForce foram reservados exclusivamente para o container `ollama`.

---

## 2. Ajustes de Runtime e Compatibilidade CUDA no Ollama

### Diagnóstico de Versão
Versões recentes do Ollama (0.35+) introduziram a exigência do driver NVIDIA 570+ para arquiteturas Pascal (Compute 5.0 a 6.2). Como o Debian 13 empacota de forma estável o driver 550.163.01, a versão mais recente do Ollama desativava a GPU e caía para o modo CPU.

### Solução: Pinagem do Ollama 0.5.4
Fixamos a imagem em `ollama/ollama:0.5.4`, que suporta nativamente o driver 550 com CUDA 12.4:
* **Detecção:** `inference compute id=GPU-... library=cuda variant=v12 compute=6.1 driver=12.4 name="NVIDIA GeForce GTX 1050" total="3.9 GiB" available="3.9 GiB"`
* **Offload:** 100% das camadas são processadas diretamente nos núcleos CUDA da GPU.

### Parâmetros de Proteção de VRAM
No [`compose.yml`](file:///home/lumen/stacks/ai/compose.yml):
```yaml
services:
  ollama:
    container_name: ollama
    image: ollama/ollama:0.5.4
    restart: always
    environment:
      - OLLAMA_NUM_PARALLEL=1      # 1 contexto de inferência por vez (evita divisão da VRAM)
      - OLLAMA_KEEP_ALIVE=5m       # Desaloca o modelo da VRAM após 5 min de inatividade
      - OLLAMA_FLASH_ATTENTION=1   # Reduz overhead de memória de atenção
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: 1
              capabilities: [gpu]
    networks:
      - internal_net
      - public_net
    volumes:
      - ./data/ollama:/root/.ollama
```

---

## 3. Interface Web (Open WebUI) e SSO Authelia

O Open WebUI foi integrado diretamente ao ecossistema de autenticação única (**Authelia**) através do proxy reverso **Caddy**:

### Configuração no Caddyfile
```caddy
# Interface de IA (Open WebUI)
ai.{$DOMAIN:lohn.in} {
    import vpn_only
    import authelia_auth
    reverse_proxy baquara_ui:8080
}
```

### Cabeçalhos de Confiança no Open WebUI
No [`compose.yml`](file:///home/lumen/stacks/ai/compose.yml):
```yaml
  ui:
    container_name: baquara_ui
    image: ghcr.io/open-webui/open-webui:main
    restart: always
    environment:
      - OLLAMA_BASE_URL=http://ollama:11434
      - WEBUI_AUTH=True
      - WEBUI_AUTH_TRUSTED_EMAIL_HEADER=Remote-Email
      - WEBUI_AUTH_TRUSTED_NAME_HEADER=Remote-Name
      - ENABLE_HOME_ASSISTANT=False
    networks:
      - internal_net
      - public_net
    volumes:
      - ./data/openwebui:/app/backend/data
```
* **Fluxo:** O usuário conecta via VPN Tailscale em `https://ai.lohn.in`. O Caddy intercepta a requisição via Forward-Auth (`aaa:9091`). Uma vez autenticado no Authelia, os cabeçalhos `Remote-Email` e `Remote-Name` são injetados na requisição e o Open WebUI inicia a sessão automaticamente sem exigir cadastro manual de senha.

---

## 4. Matriz de Modelos Recomendados (GTX 1050 - 4 GB VRAM)

| Modelo | Tamanho VRAM | Perfil de Uso | Velocidade Estimada |
| :--- | :--- | :--- | :--- |
| **`llama3.2:1b`** | ~1.6 GB | Triagem rápida, resumos e chats leves. | ~35-45 tokens/s |
| **`llama3.2:3b`** | ~2.5 GB | Excelente raciocínio e inteligência balanceada. | ~20-25 tokens/s |
| **`qwen2.5:1.5b`** | ~1.3 GB | Código e comandos técnicos rápidos. | ~35-40 tokens/s |
| **`qwen2.5:3b`** | ~2.6 GB | Superior em programação e raciocínio lógico em PT-BR. | ~18-22 tokens/s |
| **`deepseek-r1:1.5b`** | ~1.4 GB | Modelo de raciocínio passo a passo (*chain-of-thought*). | ~30 tokens/s |

---

## 5. Validação em Produção

```text
$ docker exec ollama ollama ps

NAME           ID              SIZE      PROCESSOR    UNTIL              
llama3.2:1b    baf6a787fdff    2.2 GB    100% GPU     4 minutes from now    

$ nvidia-smi
+-----------------------------------------------------------------------------------------+
| NVIDIA-SMI 550.163.01             Driver Version: 550.163.01     CUDA Version: 12.4     |
|   0  NVIDIA GeForce GTX 1050        Off |   00000000:01:00.0 Off |                  N/A |
| N/A   49C    P0             N/A / ERR!  |    1623MiB /   4096MiB |      0%      Default |
+-----------------------------------------------------------------------------------------+
| Processes:                                                                              |
|    0   N/A  N/A   4064772      C   ...rs/cuda_v12_avx/ollama_llama_server       1620MiB |
+-----------------------------------------------------------------------------------------+
```
