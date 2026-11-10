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

## 3. Gateway de IA Unificado (Rotas Predefinidas via Caddy) e Remoção da UI

A interface gráfica web (`baquara_ui` / Open WebUI) foi descontinuada e removida da stack de IA. Em um processador Intel Core i5 modesto, a interface gráfica apenas consumia memória e processamento sem agregar valor ao fluxo de trabalho programático. Toda a operação de IA do Baquara é agora 100% headless e orientada a APIs padronizadas.

O domínio `ai.{$DOMAIN:lohn.in}` atua como **Gateway de IA Local e Independente com Rotas Predefinidas** através do proxy reverso Caddy:

```caddy
# Gateway de IA Local e Independente (Rotas Predefinidas para LLM, VLM, TTS, STT e Biometria)
ai.{$DOMAIN:lohn.in} {
	import vpn_only

	# 1. Rotas de Texto e Modelos (Ollama na GPU GTX 1050)
	handle /v1/chat/completions* {
		reverse_proxy ollama:11434
	}
	handle /v1/models* {
		reverse_proxy ollama:11434
	}
	handle /api/* {
		reverse_proxy ollama:11434
	}

	# 2. Rota de Transcrição de Áudio (STT via Faster-Whisper / Wyoming)
	handle /v1/audio/transcriptions* {
		reverse_proxy aendub:9000
	}

	# 3. Rota de Síntese de Voz (TTS via Piper / Wyoming)
	handle /v1/audio/speech* {
		reverse_proxy nheengatu:10200
	}

	# 4. Rota de Biometria Vocal (Identificação de Locutor)
	handle /v1/audio/identify-speaker* {
		reverse_proxy voiceprint:8000
	}

	# 5. Rota de Reconhecimento Facial de Pessoas (CompreFace)
	handle /v1/faces/* {
		reverse_proxy compreface:8000
	}

	# Fallback padrão para API nativa do Ollama
	handle {
		reverse_proxy ollama:11434
	}
}
```

---

## 4. Matriz de Modelos e Cargas Multimodais (GTX 1050 - 4 GB VRAM)

O Baquara AI adota uma estratégia de alternância dinâmica de modelos na VRAM com `OLLAMA_KEEP_ALIVE=5m`. Como as chamadas são sob demanda, o sistema carrega o modelo necessário na GPU e descarrega após a inatividade.

| Modelo / Serviço | Tipo | Hardware / Destino | Perfil de Uso |
| :--- | :--- | :--- | :--- |
| **`llama3.2:3b`** | LLM | GPU (GTX 1050 ~2.5 GB) | Geração de texto, raciocínio e redação em PT-BR. |
| **`moondream:1.8b`** | VLM | GPU (GTX 1050 ~1.8 GB) | Descrição visual, legendagem e análise de imagem sob demanda. |
| **`piper` (`nheengatu`)** | TTS | CPU (i5 / Wyoming) | Síntese de voz pt-BR (`faber-medium`) integrada ao Home Assistant. |
| **`faster-whisper` (`aendub`)** | STT | CPU (i5 / Wyoming) | Transcrição e reconhecimento de fala pt integrada ao Home Assistant. |
| **`voiceprint`** | Biometria | CPU (i5 / ECAPA-TDNN) | Identificação do locutor (quem está falando com o assistente). |
| **`compreface`** | Visão | CPU (i5) | Reconhecimento facial de pessoas via câmeras do Home Assistant. |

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
