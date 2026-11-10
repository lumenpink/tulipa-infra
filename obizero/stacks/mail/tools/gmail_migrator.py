#!/usr/bin/env python3
r"""
gmail_migrator.py - Migrador de mensagens do Gmail para o servidor de e-mail local (Lauda/Dovecot).

Funcionalidades:
- Conexão IMAP segura (SSL) ao Gmail (imap.gmail.com:993).
- Busca com corte temporal (padrão: BEFORE 15-Oct-2026) para evitar duplicações de mensagens recentes.
- Coleta não-destrutiva via IMAP BODY.PEEK[] preservando INTERNALDATE e FLAGS (lido/não-lido/favorito).
- Injeção IMAP direta via comando nativo RFC 3501 APPEND no Dovecot local (via doveadm exec imap).
- Preservação 100% fiel da data original (INTERNALDATE), status de leitura (\Seen) e headers MIME.
- Suporte a pasta de destino configurável (padrão: "All" / Arquivo morto, mantendo a INBOX limpa).
- Persistência de estado e checkpoint em JSON (.gmail_migration_state.json) para pausas e retomadas seguras.
- Suporte a --dry-run e --limit (ideal para migrar em lotes diários contornando limites do Gmail).
"""

import argparse
import codecs
import email
from email.header import decode_header
import email.utils
import getpass
import imaplib
import json
import os
import re
import socket
import ssl
import subprocess
import sys
import time
from typing import Any, Dict, List, Optional, Set, Tuple


def safe_decode_bytes(b: bytes, encoding: Optional[str]) -> str:
    """Decodifica bytes tratando aliases não-padronizados e encodings desconhecidos/descontinuados."""
    if not encoding:
        try:
            return b.decode("utf-8")
        except UnicodeDecodeError:
            return b.decode("latin-1", errors="replace")

    enc = encoding.strip().lower()
    aliases = {
        "utf8": "utf-8",
        "unknown-8bit": "utf-8",
        "x-unknown": "utf-8",
        "default": "utf-8",
        "binary": "utf-8",
        "none": "utf-8",
        "ansi_x3.4-1968": "ascii",
        "iso-8859-8-i": "iso-8859-8",
        "cp-850": "cp850",
        "windows-874": "cp874",
    }
    enc = aliases.get(enc, enc)

    try:
        codecs.lookup(enc)
    except LookupError:
        enc = "utf-8"

    try:
        return b.decode(enc)
    except (UnicodeDecodeError, LookupError):
        try:
            return b.decode("utf-8")
        except UnicodeDecodeError:
            return b.decode("latin-1", errors="replace")


def decode_mime_words(raw_header: Optional[str]) -> str:
    """Decodifica cabeçalhos MIME codificados (RFC 2047) com fallback robusto."""
    if not raw_header:
        return ""
    try:
        decoded_fragments = []
        for part, encoding in decode_header(raw_header):
            if isinstance(part, bytes):
                decoded_fragments.append(safe_decode_bytes(part, encoding))
            else:
                decoded_fragments.append(str(part))
        return "".join(decoded_fragments)
    except Exception:
        return str(raw_header)


class MigrationState:
    """Gerencia o checkpoint de migração em arquivo JSON atômico."""

    def __init__(self, state_file_path: str):
        self.path = os.path.expanduser(state_file_path)
        self.migrated_uids: Set[str] = set()
        self.migrated_msgids: Set[str] = set()
        self.failed_uids: Dict[str, str] = {}
        self.load()

    def load(self) -> None:
        if os.path.exists(self.path):
            try:
                with open(self.path, "r", encoding="utf-8") as f:
                    data = json.load(f)
                    self.migrated_uids = set(data.get("migrated_uids", []))
                    self.migrated_msgids = set(data.get("migrated_msgids", []))
                    self.failed_uids = data.get("failed_uids", {})
            except Exception as e:
                print(f"[Aviso] Falha ao ler estado existente ({e}), iniciando vazio.")

    def save(self) -> None:
        temp_path = f"{self.path}.tmp"
        data = {
            "migrated_uids": sorted(list(self.migrated_uids)),
            "migrated_msgids": sorted(list(self.migrated_msgids)),
            "failed_uids": self.failed_uids,
            "last_saved": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        }
        with open(temp_path, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2)
        os.replace(temp_path, self.path)

    def is_processed(self, uid: str, message_id: Optional[str]) -> bool:
        if uid in self.migrated_uids:
            return True
        if message_id and message_id in self.migrated_msgids:
            return True
        return False

    def mark_processed(self, uid: str, message_id: Optional[str]) -> None:
        self.migrated_uids.add(uid)
        if message_id:
            self.migrated_msgids.add(message_id)
        if uid in self.failed_uids:
            del self.failed_uids[uid]

    def mark_failed(self, uid: str, error: str) -> None:
        self.failed_uids[uid] = error


class LocalDovecotImap:
    """Gerencia uma sessão IMAP pre-autenticada diretamente no Dovecot via doveadm exec imap."""

    def __init__(self, user: str, container: str = "mailserver"):
        self.user = user
        self.container = container
        self.proc: Optional[subprocess.Popen] = None
        self.tag_counter = 0
        self.connect()

    def connect(self) -> None:
        if self.proc:
            try:
                self.proc.kill()
            except Exception:
                pass
        cmd = ["docker", "exec", "-i", self.container, "doveadm", "exec", "imap", "-u", self.user]
        self.proc = subprocess.Popen(
            cmd,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        assert self.proc.stdout is not None
        banner = self.proc.stdout.readline().decode("utf-8", errors="replace")
        if "PREAUTH" not in banner:
            raise RuntimeError(f"Dovecot IMAP banner inválido ou falha de sessão: {banner}")

    def append(self, mailbox: str, flags: str, internal_date: str, raw_bytes: bytes) -> bool:
        """Executa APPEND preservando data e flags."""
        if not self.proc or self.proc.poll() is not None:
            self.connect()

        assert self.proc is not None
        assert self.proc.stdin is not None
        assert self.proc.stdout is not None

        self.tag_counter += 1
        tag = f"A{self.tag_counter:05d}"
        flags_str = f"({flags})" if flags else "()"
        clean_mailbox = f'"{mailbox}"' if " " in mailbox else mailbox
        header_cmd = f'{tag} APPEND {clean_mailbox} {flags_str} "{internal_date}" {{{len(raw_bytes)}}}\r\n'

        try:
            self.proc.stdin.write(header_cmd.encode("utf-8"))
            self.proc.stdin.flush()

            # Aguarda continuação (+)
            cont = self.proc.stdout.readline().decode("utf-8", errors="replace")
            if not cont.startswith("+"):
                raise RuntimeError(f"Esperava continuação (+), recebeu: {cont.strip()}")

            self.proc.stdin.write(raw_bytes + b"\r\n")
            self.proc.stdin.flush()

            # Lê resposta até encontrar a tag de conclusão
            while True:
                resp = self.proc.stdout.readline().decode("utf-8", errors="replace")
                if not resp:
                    raise RuntimeError("Conexão IMAP fechada inesperadamente pelo Dovecot.")
                if resp.startswith(f"{tag} "):
                    if "OK" in resp:
                        return True
                    raise RuntimeError(f"Falha no comando APPEND: {resp.strip()}")

        except (BrokenPipeError, ConnectionResetError, IOError) as e:
            print(f"  [!] Pipe do Dovecot quebrado ({e}), reiniciando sessão...")
            self.connect()
            # Segunda tentativa
            return self.append(mailbox, flags, internal_date, raw_bytes)

    def close(self) -> None:
        if self.proc:
            try:
                assert self.proc.stdin is not None
                self.proc.stdin.write(b"Z1 LOGOUT\r\n")
                self.proc.stdin.flush()
                self.proc.wait(timeout=2)
            except Exception:
                pass
            finally:
                try:
                    self.proc.kill()
                except Exception:
                    pass
                self.proc = None


class GmailMigrator:
    def __init__(
        self,
        gmail_user: str,
        gmail_pass: str,
        dest_user: str = "hi@lumen.pink",
        source_folder: str = "[Gmail]/All Mail",
        dest_folder: str = "INBOX",
        before_date: str = "15-Oct-2026",
        container: str = "mailserver",
        state_file: str = "~/.gmail_migration_state.json",
        dry_run: bool = False,
        delay_seconds: float = 0.05,
        max_mb: float = 2000.0,
    ):
        self.gmail_user = gmail_user
        self.gmail_pass = gmail_pass
        self.dest_user = dest_user
        self.source_folder = source_folder
        self.dest_folder = dest_folder
        self.before_date = before_date
        self.container = container
        self.dry_run = dry_run
        self.delay_seconds = delay_seconds
        self.max_mb = max_mb
        self.downloaded_bytes = 0
        self.rate_limited = False
        self.state = MigrationState(state_file)
        self.imap_client: Optional[imaplib.IMAP4_SSL] = None
        self.dovecot_imap: Optional[LocalDovecotImap] = None

    def connect_imap(self) -> None:
        print(f"[*] Conectando ao Gmail IMAP (imap.gmail.com:993)...")
        self.imap_client = imaplib.IMAP4_SSL("imap.gmail.com", 993)
        self.imap_client.login(self.gmail_user, self.gmail_pass)
        print(f"[✓] Autenticado no Gmail como {self.gmail_user}")

        # Descobre pastas disponíveis no Gmail e detecta flag especial RFC 6154 (\All)
        status, folder_list = self.imap_client.list()
        all_mail_folder = None
        available_folders = []
        if status == "OK" and folder_list:
            for item in folder_list:
                if not item or not isinstance(item, (bytes, str)):
                    continue
                line = item.decode("utf-8", errors="replace") if isinstance(item, bytes) else item
                match = re.search(r'"([^"]+)"$| (\S+)$', line)
                if match:
                    fname = match.group(1) or match.group(2)
                    available_folders.append(fname)
                    line_lower = line.lower()
                    if "\\all" in line_lower or "\\archive" in line_lower:
                        all_mail_folder = fname
                    elif not all_mail_folder and ("todos os" in fname.lower() or "all mail" in fname.lower()):
                        all_mail_folder = fname

        candidate_folders = []
        user_specified = self.source_folder.strip('"') if self.source_folder else ""
        if user_specified and user_specified not in ("[Gmail]/All Mail", "INBOX"):
            candidate_folders.append(user_specified)

        if all_mail_folder:
            candidate_folders.append(all_mail_folder)

        candidate_folders.extend([
            "[Gmail]/All Mail",
            "[Gmail]/Todos os e-mails",
            "[Gmail]/Todos os emails",
            "INBOX",
        ])

        selected = False
        for f in candidate_folders:
            try:
                typ, _ = self.imap_client.select(f, readonly=True)
                if typ == "OK":
                    self.source_folder = f
                    selected = True
                    print(f"[✓] Pasta de origem no Gmail: {self.source_folder} (modo somente-leitura)")
                    break
            except imaplib.IMAP4.error:
                continue

        if not selected:
            folders_str = "\n  - ".join(available_folders) if available_folders else "Nenhuma pasta listada"
            raise RuntimeError(
                f"Não foi possível selecionar nenhuma pasta de origem no Gmail.\n"
                f"Pastas disponíveis:\n  - {folders_str}"
            )

    def is_rate_limit_error(self, err_msg: str) -> bool:
        """Detecta mensagens típicas de quota excedida ou bloqueio temporário do Gmail."""
        lower = str(err_msg).lower()
        patterns = [
            "bandwidth limit",
            "exceeded bandwidth",
            "too many simultaneous connections",
            "temporary system error",
            "rate limit",
            "quota exceeded",
            "user is over quota",
            "account exceeded",
            "server unavailable",
        ]
        return any(p in lower for p in patterns)

    def reconnect_imap(self, max_retries: int = 5, backoff: float = 3.0) -> bool:
        """Reconecta com resiliência ao IMAP do Gmail em caso de desconexão/timeout."""
        if self.imap_client:
            try:
                self.imap_client.close()
            except Exception:
                pass
            try:
                self.imap_client.logout()
            except Exception:
                pass
            self.imap_client = None

        for attempt in range(1, max_retries + 1):
            print(f"  [*] Tentando restabelecer conexão IMAP com o Gmail ({attempt}/{max_retries})...")
            try:
                self.connect_imap()
                return True
            except Exception as e:
                err_str = str(e)
                if self.is_rate_limit_error(err_str):
                    print(f"\n[!] ALERTA CRÍTICO: Bloqueio ou limite de cota do Gmail detectado: {err_str}")
                    self.rate_limited = True
                    return False
                wait_time = backoff * attempt
                print(f"  [!] Falha ao reconectar ao Gmail ({e}). Aguardando {wait_time:.1f}s...")
                time.sleep(wait_time)
        return False

    def fetch_from_gmail(self, uid: str, max_retries: int = 4) -> Optional[Tuple[str, List[Any]]]:
        """Busca os dados do email no Gmail com auto-reconexão e retentativas em caso de queda de conexão."""
        if self.rate_limited:
            return None

        for attempt in range(1, max_retries + 1):
            if not self.imap_client:
                print(f"  [*] Cliente IMAP desconectado. Iniciando conexão...")
                if not self.reconnect_imap():
                    print(f"  [!] Não foi possível restabelecer conexão com o Gmail.")
                    return None

            try:
                status, data = self.imap_client.uid("fetch", uid, "(INTERNALDATE FLAGS BODY.PEEK[])")
                if status == "OK" and data and data[0]:
                    return status, data
                print(f"  [!] Resposta incompleta do Gmail para UID {uid} (status: {status}). Tentativa {attempt}/{max_retries}...")
            except (imaplib.IMAP4.error, imaplib.IMAP4.abort, OSError, socket.error, ssl.SSLError, ConnectionResetError) as e:
                err_str = str(e)
                if self.is_rate_limit_error(err_str):
                    print(f"\n[!] ALERTA CRÍTICO: Limite de cota/largura de banda do Gmail detectado: {err_str}")
                    print(f"    Interrompendo imediatamente para proteger a conta.")
                    self.rate_limited = True
                    return None
                print(f"  [!] Conexão com o Gmail interrompida ao buscar UID {uid} ({e}). Tentativa {attempt}/{max_retries}...")
                print(f"  [*] Reconectando ao Gmail...")
                self.reconnect_imap()
                time.sleep(1.0)
            except Exception as e:
                err_str = str(e)
                if self.is_rate_limit_error(err_str):
                    print(f"\n[!] ALERTA CRÍTICO: Limite de cota/largura de banda do Gmail detectado: {err_str}")
                    self.rate_limited = True
                    return None
                print(f"  [!] Erro inesperado ao buscar UID {uid} do Gmail ({e}). Tentativa {attempt}/{max_retries}...")
                self.reconnect_imap()
                time.sleep(1.0)

        return None

    def connect_dovecot(self) -> None:
        if self.dry_run:
            print(f"[*] Modo --dry-run ativo: Injeção IMAP local suprimida.")
            return

        print(f"[*] Conectando à sessão IMAP local do Dovecot ({self.dest_user})...")
        self.dovecot_imap = LocalDovecotImap(user=self.dest_user, container=self.container)
        print(f"[✓] Sessão IMAP com o Dovecot estabelecida. Pasta destino: '{self.dest_folder}'")

    def search_messages(self) -> List[str]:
        """Busca mensagens anteriores à data de corte."""
        if not self.imap_client:
            raise RuntimeError("IMAP não conectado")

        print(f"[*] Buscando mensagens anteriores a {self.before_date} no Gmail...")
        try:
            status, data = self.imap_client.uid("search", None, "BEFORE", self.before_date)
        except imaplib.IMAP4.error as e:
            print(f"[!] Erro ao executar busca IMAP: {e}")
            return []

        if status != "OK" or not data or not data[0]:
            print("[-] Nenhuma mensagem encontrada para o critério.")
            return []

        uids = [u.decode() for u in data[0].split()]
        print(f"[✓] Total de {len(uids)} mensagem(ns) encontrada(s) anteriores a {self.before_date}.")
        return uids

    def log_failure(self, uid: str, internal_date: str, sender: str, subject: str, size_bytes: int, error: str) -> None:
        log_path = os.path.expanduser("~/.gmail_migration_failures.log")
        timestamp = time.strftime("%Y-%m-%d %H:%M:%S")
        size_mb = size_bytes / (1024 * 1024)
        entry = f"[{timestamp}] UID: {uid} | Tamanho: {size_mb:.2f} MB | Data: {internal_date} | De: {sender} | Assunto: {subject} | Erro: {error}\n"
        try:
            with open(log_path, "a", encoding="utf-8") as f:
                f.write(entry)
        except Exception as log_err:
            print(f"  [!] Falha ao gravar no log de erros ({log_err})")

    def process_message(self, uid: str) -> bool:
        """Coleta do Gmail e faz APPEND no Dovecot com data e flags originais."""
        fetch_res = self.fetch_from_gmail(uid)
        if not fetch_res:
            err_msg = "Falha ao obter mensagem do Gmail após múltiplas tentativas de reconexão"
            print(f"[!] Erro ao buscar UID {uid} do Gmail: {err_msg}")
            self.state.mark_failed(uid, err_msg)
            self.log_failure(uid, "", "", "", 0, err_msg)
            return False

        status, data = fetch_res
        raw_bytes = None
        fetch_header = ""
        for part in data:
            if isinstance(part, tuple) and len(part) >= 2:
                fetch_header = part[0].decode("utf-8", errors="replace")
                raw_bytes = part[1]
                break

        if not raw_bytes:
            err_msg = "UID não possui conteúdo bruto válido"
            print(f"[!] UID {uid} não possui conteúdo bruto válido.")
            self.state.mark_failed(uid, err_msg)
            self.log_failure(uid, "", "", "", 0, err_msg)
            return False

        msg_size = len(raw_bytes)
        self.downloaded_bytes += msg_size

        # Extrai INTERNALDATE original do Gmail
        date_match = re.search(r'INTERNALDATE "([^"]+)"', fetch_header, re.IGNORECASE)
        internal_date = date_match.group(1) if date_match else None

        # Extrai FLAGS originais do Gmail (\Seen, \Flagged, etc.)
        flags_match = re.search(r'FLAGS \(([^)]*)\)', fetch_header, re.IGNORECASE)
        raw_flags = flags_match.group(1) if flags_match else ""
        # Limpa flags do sistema válidas para o Dovecot
        valid_flags = []
        for flag in raw_flags.split():
            clean_flag = flag.strip()
            if clean_flag in (r"\Seen", r"\Answered", r"\Flagged", r"\Deleted", r"\Draft"):
                valid_flags.append(clean_flag)
        flags_str = " ".join(valid_flags)

        # Parse leve para extração de remetente, assunto, data de fallback e Message-ID
        message_id = None
        subject = "(Sem assunto)"
        sender = self.gmail_user

        try:
            parsed = email.message_from_bytes(raw_bytes)
            raw_msgid = parsed.get("Message-ID")
            if raw_msgid:
                message_id = str(raw_msgid).strip()

            raw_subject = parsed.get("Subject")
            if raw_subject is not None:
                subject = decode_mime_words(str(raw_subject))

            raw_from = parsed.get("From")
            if raw_from is not None:
                sender = decode_mime_words(str(raw_from))

            if not internal_date and parsed.get("Date"):
                try:
                    dt = email.utils.parsedate_to_datetime(str(parsed.get("Date")))
                    internal_date = dt.strftime("%d-%b-%Y %H:%M:%S %z")
                except Exception:
                    pass
        except Exception as e:
            subject = f"(Falha de parse de bytes: {e})"

        if not internal_date:
            internal_date = time.strftime("%d-%b-%Y %H:%M:%S +0000", time.gmtime())

        if self.state.is_processed(uid, message_id):
            print(f"[-] UID {uid} já processado anteriormente. Pulando.")
            return True

        flags_display = flags_str if flags_str else "(não lido)"
        size_display = f"{msg_size / (1024 * 1024):.2f} MB" if msg_size >= 1024 * 1024 else f"{msg_size / 1024:.1f} KB"
        print(f"  -> UID {uid} | {size_display} | Data: {internal_date} | Flags: {flags_display} | De: {sender[:25]} | Assunto: {subject[:30]}")

        if not self.dry_run:
            if not self.dovecot_imap:
                self.connect_dovecot()
            assert self.dovecot_imap is not None
            try:
                self.dovecot_imap.append(
                    mailbox=self.dest_folder,
                    flags=flags_str,
                    internal_date=internal_date,
                    raw_bytes=raw_bytes,
                )
                self.state.mark_processed(uid, message_id)
            except Exception as e:
                err_msg = str(e).strip()
                print(f"  [!] ERRO ao injetar UID {uid}: {err_msg}")
                self.state.mark_failed(uid, err_msg)
                self.log_failure(uid, internal_date, sender, subject, len(raw_bytes), err_msg)
                # Reinicia a conexão Dovecot para garantir que o pipe IMAP esteja limpo
                try:
                    self.dovecot_imap.connect()
                except Exception as reconnect_err:
                    print(f"  [!] Falha ao restabelecer conexão Dovecot: {reconnect_err}")
                return False
        else:
            print(f"  -> [DRY-RUN] Simulado APPEND UID {uid} na pasta '{self.dest_folder}' com data '{internal_date}'.")

        return True

    def run(self, limit: Optional[int] = None) -> None:
        try:
            self.connect_imap()
            self.connect_dovecot()
            uids = self.search_messages()

            pending_uids = [u for u in uids if not self.state.is_processed(u, None)]
            total_pending = len(pending_uids)
            already_done = len(uids) - total_pending

            print(f"[*] Status: {already_done} já migradas, {total_pending} pendentes.")
            if limit and limit > 0:
                pending_uids = pending_uids[:limit]
                print(f"[*] Limite deste lote: processando {len(pending_uids)} mensagem(ns).")

            count = 0
            success_count = 0
            failed_count = 0
            consecutive_failures = 0
            for uid in pending_uids:
                count += 1
                prefix = f"[{count}/{len(pending_uids)}]"
                print(f"{prefix} Processando UID {uid}...")
                success = self.process_message(uid)
                if success:
                    success_count += 1
                    consecutive_failures = 0
                else:
                    failed_count += 1
                    consecutive_failures += 1

                if consecutive_failures >= 5:
                    print(f"\n[!] AVISO: 5 falhas consecutivas de processamento detectadas.")
                    print(f"    Interrompendo a execução para proteger o lote e evitar requisições desnecessárias.")
                    break

                if self.rate_limited:
                    print(f"\n[!] AVISO: Execução pausada devido ao limite de taxa (rate-limit) imposto pelo Gmail.")
                    print(f"    Aguarde o período de reset do Google (geralmente algumas horas até 24h) antes de retomar.")
                    break

                downloaded_mb = self.downloaded_bytes / (1024 * 1024)
                if self.max_mb > 0 and downloaded_mb >= self.max_mb:
                    print(f"\n[✓] Meta de volume diário atingida: {downloaded_mb:.1f} MB baixados (limite: {self.max_mb:.0f} MB).")
                    print(f"    Pausando execução para respeitar a cota diária de banda do Gmail.")
                    break

                if not self.dry_run and count % 20 == 0:
                    self.state.save()
                    print(f"  [✓] Checkpoint salvo ({len(self.state.migrated_uids)} migradas, {len(self.state.failed_uids)} com erro).")

                if self.delay_seconds > 0:
                    time.sleep(self.delay_seconds)

            downloaded_mb = self.downloaded_bytes / (1024 * 1024)
            volume_str = f"Volume baixado: {downloaded_mb:.2f} MB"
            if downloaded_mb >= 1024:
                volume_str += f" ({downloaded_mb / 1024:.2f} GB)"

            if not self.dry_run:
                self.state.save()
                print(f"\n[✓] Lote concluído! Total: {count} (Sucessos: {success_count}, Falhas: {failed_count}).")
                print(f"    {volume_str}.")
            else:
                print(f"\n[✓] Simulação (--dry-run) concluída com sucesso! Total simulado: {count}.")
                print(f"    {volume_str}.")

        except KeyboardInterrupt:
            if not self.dry_run:
                print("\n[!] Migração pausada pelo usuário. Salvando checkpoint...")
                self.state.save()
                print("[✓] Checkpoint salvo com segurança. Você pode retomar a qualquer momento.")
            else:
                print("\n[!] Simulação pausada pelo usuário.")
        finally:
            if self.imap_client:
                try:
                    self.imap_client.logout()
                except Exception:
                    pass
            if self.dovecot_imap:
                try:
                    self.dovecot_imap.close()
                except Exception:
                    pass


def main():
    parser = argparse.ArgumentParser(
        description="Migrador de mensagens do Gmail para o servidor de e-mail local (Lauda/Dovecot) com preservação total de datas e flags."
    )
    parser.add_argument(
        "--gmail-user",
        default=os.environ.get("GMAIL_USER"),
        help="Endereço de e-mail do Gmail (ou defina a variável GMAIL_USER)",
    )
    parser.add_argument(
        "--gmail-pass",
        default=os.environ.get("GMAIL_PASS"),
        help="Senha de Aplicativo (App Password) do Gmail (ou defina a variável GMAIL_PASS)",
    )
    parser.add_argument(
        "--dest-user",
        default="hi@lumen.pink",
        help="Conta de e-mail local do Dovecot (padrão: hi@lumen.pink)",
    )
    parser.add_argument(
        "--source-folder",
        default="[Gmail]/All Mail",
        help="Pasta IMAP de origem no Gmail (Padrão: '[Gmail]/All Mail' / auto-detecta 'Todos os e-mails')",
    )
    parser.add_argument(
        "--dest-folder",
        default="INBOX",
        help="Pasta de destino no Dovecot local (Padrão: 'INBOX')",
    )
    parser.add_argument(
        "--before",
        default="15-Oct-2026",
        help="Data limite de corte (RFC 3501 DD-Mon-YYYY). Mensagens desta data em diante não serão importadas. (Padrão: 15-Oct-2026)",
    )
    parser.add_argument(
        "--container",
        default="mailserver",
        help="Nome do container Docker do Dovecot (Padrão: mailserver)",
    )
    parser.add_argument(
        "--state-file",
        default="~/.gmail_migration_state.json",
        help="Caminho do arquivo de checkpoint JSON (Padrão: ~/.gmail_migration_state.json)",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=None,
        help="Número máximo de mensagens a migrar nesta execução/lote (opcional)",
    )
    parser.add_argument(
        "--max-mb",
        type=float,
        default=2000.0,
        help="Limite máximo de volume de download em MB por execução para respeitar quota do Gmail (Padrão: 2000 MB / ~2 GB; use 0 para ilimitado)",
    )
    parser.add_argument(
        "--delay",
        type=float,
        default=0.05,
        help="Delay em segundos entre requisições IMAP para evitar burst (Padrão: 0.05s)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Simula a busca, decodificação e exibição de datas/flags sem injetar no Dovecot.",
    )

    args = parser.parse_args()

    user = args.gmail_user
    if not user:
        user = input("Digite seu e-mail do Gmail: ").strip()

    passwd = args.gmail_pass
    if not passwd:
        passwd = getpass.getpass("Digite sua Senha de Aplicativo (App Password) do Gmail: ").strip()

    if not user or not passwd:
        print("[Erro] Usuário e senha de aplicativo são obrigatórios.", file=sys.stderr)
        sys.exit(1)

    migrator = GmailMigrator(
        gmail_user=user,
        gmail_pass=passwd,
        dest_user=args.dest_user,
        source_folder=args.source_folder,
        dest_folder=args.dest_folder,
        before_date=args.before,
        container=args.container,
        state_file=args.state_file,
        dry_run=args.dry_run,
        delay_seconds=args.delay,
        max_mb=args.max_mb,
    )
    migrator.run(limit=args.limit)


if __name__ == "__main__":
    main()
