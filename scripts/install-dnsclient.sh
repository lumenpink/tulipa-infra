sudo apt update && sudo apt install resolvconf

# Ignorar o tailscale0
sudo mkdir -p /etc/NetworkManager/conf.d
sudo tee /etc/NetworkManager/conf.d/99-tailscale.conf > /dev/null << 'EOF'
[keyfile]
unmanaged-devices=interface-name:tailscale0
EOF
# Forçar o uso do resolvconf
sudo tee /etc/NetworkManager/conf.d/rc-manager.conf > /dev/null << 'EOF'
[main]
rc-manager=resolvconf
EOF
sudo systemctl restart NetworkManager
sudo systemctl restart tailscaled
