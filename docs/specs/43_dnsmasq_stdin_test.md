# Especificação Técnica: Validação Sintática do dnsmasq via stdin no Teste de CI

**Ticket Associado:** #43  
**Branch:** `fix/43-dnsmasq-stdin-test`  
**Norma:** GOST 1.4.0

## 1. Objetivo
Evitar falha de montagem de volume Docker (`not a directory` por discrepância de caminho entre o container do runner do Forgejo e o daemon Docker do host) no script `tests/dns/test_obione_dns.sh`.

## 2. Requisitos Técnicos
1. No arquivo `tests/dns/test_obione_dns.sh`, alterar a validação sintática do `dnsmasq`:
   Substituir:
   ```bash
   if docker run --rm -v "$DNS_CONF:/etc/dnsmasq.conf:ro" strm/dnsmasq:latest --test 2>&1 | grep -q 'syntax check OK'; then
   ```
   Por:
   ```bash
   if cat "$DNS_CONF" | docker run --rm -i strm/dnsmasq:latest --test -C /dev/stdin 2>&1 | grep -q 'syntax check OK'; then
   ```
2. Garantir execução idêntica em ambientes locais e conteinerizados (act / Forgejo Actions).

## 3. Critérios de Aceitação
- Execução de `tests/dns/test_obione_dns.sh` com resultado GREEN.
