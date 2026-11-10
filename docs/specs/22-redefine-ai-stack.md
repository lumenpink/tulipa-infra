# Especificação Técnica: Redefinição da Estrutura de IA (Baquara AI Gateway)

- **Ticket**: [#22](https://github.com/lumenpink/baquara/issues/22)
- **Status**: Especificado / Fase 3
- **Data**: 2026-10-15
- **Autor**: Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

A stack de Inteligência Artificial do nó `obizero` foi originalmente concebida com um container Ollama e uma interface gráfica Open WebUI (`baquara_ui`). Na prática operacional diária:
1. **Descarte da UI:** A interface web Open WebUI provou-se onerosa, lenta e desnecessária para o fluxo de trabalho dissidente, tendo sido desativada para poupar memória e simplificar o runtime.
2. **Restrições de Hardware Real:** O processador do `obizero` é um Intel Core i5 modesto (quad-core de geração anterior), e a placa de vídeo dedicada é uma NVIDIA GeForce GTX 1050 Mobile com 4.096 MiB de VRAM (arquitetura Pascal, driver estável 550.163.01).
3. **Novas Demandas do Ecossistema:**
   - **Geração de Texto:** Llama 3.2 (1B/3B) ou Qwen 2.5 (1.5B/3B).
   - **Descrição de Imagem (VLM):** Moondream2 (1.8B) ou Qwen2.5-VL (2B) para análise visual sob demanda.
   - **Áudio (TTS e STT):** Síntese de voz com Piper e transcrição com Faster-Whisper, com integração nativa com o Home Assistant (protocolo Wyoming).
   - **Biometria de Voz (Speaker Identification):** Identificação do locutor (quem está falando) para personalização e autorização de comandos no assistente residencial.
   - **Reconhecimento Facial:** Identificação de pessoas em câmeras integrada ao Home Assistant.
   - **Lauda & Busca Semântica:** O cliente e servidor Lauda rodam em CPU local, sem depender da VRAM do Baquara para embeddings de correio.
4. **Padrão de Execução:** Todas as chamadas ao Baquara AI são sob demanda, tolerando enfileiramento e pequenas esperas para alternância de modelos na memória de vídeo.

---

## 2. Topologia Arquitetural e Divisão de Papéis

### 2.1 Cargas em GPU (GeForce GTX 1050 — 4 GB VRAM)
- **Serviço:** `ollama` (imagem pinada `ollama/ollama:0.5.4` compatível com driver 550 e CUDA 12.4).
- **Estratégia de Memória:** `OLLAMA_NUM_PARALLEL=1`, `OLLAMA_KEEP_ALIVE=5m`, `OLLAMA_FLASH_ATTENTION=1`.
- **Alternância Dinâmica:** O Ollama carrega e descarrega sob demanda da VRAM o modelo de texto (`llama3.2:3b`) ou o modelo de visão (`moondream:1.8b`), permitindo uso multimodal pleno nos 4 GB de VRAM sem sobrecarregar a CPU.

### 2.2 Cargas em Áudio e Automação (Home Stack / i5)
- **TTS (Texto para Fala):** `nheengatu` (`rhasspy/wyoming-piper`), voz `pt_BR-faber-medium` na porta 10200 (protocolo Wyoming nativo para o Home Assistant Assist).
- **STT (Fala para Texto):** `aendub` (`faster-whisper`), modelo `small` e idioma `pt` (protocolo Wyoming nativo e API OpenAI).
- **Biometria Vocal (Speaker Recognition):** Microsserviço `voiceprint` (ECAPA-TDNN) extraindo embeddings de voz para identificação de perfil no Home Assistant.
- **Reconhecimento Facial de Pessoas:** `compreface` para detecção e identificação facial integrada aos sensores e câmeras do Home Assistant.

---

## 3. Contrato de Rotas Predefinidas do Gateway (`ai.{$DOMAIN:lohn.in}`)

No proxy reverso Caddy do `obizero` (`obizero/stacks/infra/static/caddy/Caddyfile`), o domínio `ai.{$DOMAIN:lohn.in}` deixa de apontar para a interface gráfica extinta (`baquara_ui`) e passa a atuar como **Gateway de IA com Rotas Predefinidas**:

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

	# 2. Rota de Transcrição de Áudio (STT via Faster-Whisper)
	handle /v1/audio/transcriptions* {
		reverse_proxy aendub:9000
	}

	# 3. Rota de Síntese de Voz (TTS via Piper)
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

## 4. Atualização das Stacks Docker Compose

1. **`obizero/stacks/ai/compose.yml`**:
   - Manter serviço `ollama` em `0.5.4` com GPU reservada e portas internas.
   - Declarar serviço `voiceprint` para identificação biométrica de voz.
   - Assegurar que `baquara_ui` permanece removido da composição.
2. **`obizero/stacks/home/compose.yml`**:
   - Manter serviços `nheengatu` (Wyoming-Piper) e `aendub` (Faster-Whisper) conectados à rede `public_net` para consumo do Gateway e do Home Assistant.
   - Integrar `compreface` na rede `internal_net` / `public_net` para reconhecimento facial.
3. **`obizero/stacks/ai/pull-models.sh`**:
   - Garantir download de `llama3.2:3b` (texto) e `moondream` (visão).

---

## 5. Critérios de Aceite e Verificação Automatizada (Testes)

1. **Validação de Sintaxe Compose:** `docker compose config` válido em `obizero/stacks/ai/compose.yml` e `obizero/stacks/home/compose.yml`.
2. **Remoção de Referências Obsoletas da UI:** Nenhuma menção a `baquara_ui` no Caddyfile ou compose ativo.
3. **Validação das Rotas do Gateway:** Script de teste confirmando o roteamento correto no Caddyfile para `/v1/chat/completions`, `/v1/audio/transcriptions`, `/v1/audio/speech`, `/v1/audio/identify-speaker` e `/v1/faces/*`.
4. **Resiliência de VRAM e CPU:** Configurações de `OLLAMA_NUM_PARALLEL=1` e `OLLAMA_KEEP_ALIVE=5m` preservadas contra OOM.
5. **Conformidade GOST:** Teste automatizado dedicado em `tests/infra/test_obizero_ai_gateway_stack.sh`.
