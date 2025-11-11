#!/bin/bash

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log() { echo -e "${GREEN}[$(date +'%H:%M:%S')] $1${NC}"; }
error() { echo -e "${RED}[ERROR] $1${NC}"; }

# Check root
if [ "$EUID" -ne 0 ]; then
    error "Запусти скрипт с root: sudo bash setup.sh"
    exit 1
fi

# Конфиг
SSH_PORT="2222"
USERNAME="admin"

log "Начинаю настройку сервера..."

# Обновление системы
log "Обновляю систему..."
pacman -Syu --noconfirm

# Ставим нужные пакеты
log "Ставлю пакеты..."
pacman -S --noconfirm sudo vim git curl wget htop tree tmux docker

# Создаем пользователя
log "Создаю пользователя $USERNAME..."
useradd -m -G wheel,docker $USERNAME
echo "$USERNAME ALL=(ALL) ALL" >> /etc/sudoers

# Пароль для пользователя
echo "Придумай пароль для пользователя $USERNAME:"
passwd $USERNAME

# Настройка SSH
log "Настраиваю SSH..."
cp /etc/ssh/sshd_config /etc/ssh/sshd_config.backup

cat > /etc/ssh/sshd_config << EOF
Port $SSH_PORT
PermitRootLogin no
PasswordAuthentication yes
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
ChallengeResponseAuthentication no
UsePAM yes
PrintMotd no
Subsystem sftp /usr/lib/ssh/sftp-server
EOF

# Создаем SSH ключи
log "Генерирую SSH ключи..."
sudo -u $USERNAME ssh-keygen -t rsa -b 4096 -f /home/$USERNAME/.ssh/id_rsa -N "" -q
sudo -u $USERNAME cp /home/$USERNAME/.ssh/id_rsa.pub /home/$USERNAME/.ssh/authorized_keys
chmod 700 /home/$USERNAME/.ssh
chmod 600 /home/$USERNAME/.ssh/*
chown -R $USERNAME:$USERNAME /home/$USERNAME/.ssh

# Фаервол
log "Настраиваю фаервол..."
pacman -S --noconfirm iptables-nft

iptables -F
iptables -A INPUT -i lo -j ACCEPT
iptables -A INPUT -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
iptables -A INPUT -p tcp --dport $SSH_PORT -j ACCEPT
iptables -P INPUT DROP
iptables -P FORWARD DROP

mkdir -p /etc/iptables
iptables-save > /etc/iptables/iptables.rules

systemctl enable iptables

# Включаем сервисы
log "Включаю сервисы..."
systemctl enable sshd iptables docker
systemctl start sshd docker

# Получаем IP сервера
SERVER_IP=$(curl -s ifconfig.me)

# Показываем приватный ключ
log "Настройка завершена!"
echo "=========================================="
echo "Данные для подключения:"
echo "Сервер: $SERVER_IP"
echo "Порт: $SSH_PORT"
echo "Пользователь: $USERNAME"
echo ""
echo "Приватный ключ (сохрани его!):"
echo "=========================================="
cat /home/$USERNAME/.ssh/id_rsa
echo "=========================================="
echo ""
echo "Команда для подключения:"
echo "ssh -p $SSH_PORT $USERNAME@$SERVER_IP"
echo ""
echo "Или сохрани ключ в файл ~/.ssh/id_rsa и подключись:"
echo "ssh -p $SSH_PORT $USERNAME@$SERVER_IP -i ~/.ssh/id_rsa"