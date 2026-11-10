#!/usr/bin/env bash
# Script para instalar o NoMachine no Debian PRoot (idempotente)
set -e

PREFIX_PATH="${PREFIX:-/data/data/com.termux/files/usr}"
CONTAINER_NAME="debian"

echo "=== Instalador do NoMachine no Debian PRoot (Termux) ==="

# 1. Garantir que o proot-distro está instalado
if ! command -v proot-distro >/dev/null 2>&1; then
    echo "[+] Instalando proot-distro..."
    pkg install -y proot-distro
fi

# 2. Instalar container Debian se não existir
if [ ! -d "${PREFIX_PATH}/var/lib/proot-distro/containers/${CONTAINER_NAME}" ]; then
    echo "[+] Instalando container Debian no proot-distro..."
    proot-distro install "${CONTAINER_NAME}"
else
    echo "[+] Container Debian já instalado no proot-distro."
fi

# 3. Verificar se o NoMachine já está instalado no Debian PRoot
if proot-distro login "${CONTAINER_NAME}" -- bash -c '[ -x /usr/NX/bin/nxplayer ]' 2>/dev/null; then
    echo "[+] NoMachine já está instalado no container Debian."
else
    echo "[+] Instalando dependências e NoMachine no Debian PRoot..."
    proot-distro login "${CONTAINER_NAME}" -- bash -c '
    set -e
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y wget curl ca-certificates libx11-6 libxft2 libxrender1 libxtst6 libxi6 libxrandr2 libasound2 libfontconfig1 libfreetype6 dbus-x11 matchbox-window-manager

    echo "[+] Baixando NoMachine ARM64 .deb oficial..."
    wget -O /tmp/nomachine.deb "https://web9001.nomachine.com/download/9.8/Arm/nomachine_9.8.2_1_arm64.deb"
    
    echo "[+] Instalando pacote NoMachine..."
    dpkg -i /tmp/nomachine.deb || apt-get install -f -y
    rm -f /tmp/nomachine.deb
    '
    echo "[+] NoMachine instalado com sucesso no Debian PRoot!"
fi

# 4. Criar atalhos no Termux ($PREFIX/bin/nxplayer, nxclient, nxrunner)
mkdir -p "${PREFIX_PATH}/bin"

for cmd in nxplayer nxclient nxrunner; do
    cat << EOF > "${PREFIX_PATH}/bin/${cmd}"
#!/usr/bin/env bash
export DISPLAY="\${DISPLAY:-:1}"
exec proot-distro login --shared-tmp "${CONTAINER_NAME}" -- env DISPLAY="\${DISPLAY}" /usr/NX/bin/${cmd} "\$@"
EOF
    chmod +x "${PREFIX_PATH}/bin/${cmd}"
done

# 5. Criar entrada de aplicativo (.desktop) para Rofi ($mod+d)
mkdir -p "${PREFIX_PATH}/share/applications" ~/.local/share/applications 2>/dev/null || true

cat << EOF > "${PREFIX_PATH}/share/applications/nxplayer.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=NoMachine
Comment=NoMachine Client
Exec=${PREFIX_PATH}/bin/nxplayer
Icon=nomachine
Categories=Network;RemoteAccess;
Terminal=false
EOF

cp "${PREFIX_PATH}/share/applications/nxplayer.desktop" ~/.local/share/applications/ 2>/dev/null || true

echo "=== Instalação do NoMachine (PRoot Debian) concluída com sucesso! ==="
