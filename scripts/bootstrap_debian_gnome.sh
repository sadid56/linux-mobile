#!/bin/sh
set -eu

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export HOME=/root
export LANG=C.UTF-8
export TMPDIR=/tmp
export DEBIAN_FRONTEND=noninteractive

# Ensure reliable Debian mirror sources
if [ ! -f /etc/apt/sources.list ] || ! grep -q 'deb.debian.org' /etc/apt/sources.list; then
  cat <<'EOF' > /etc/apt/sources.list
deb http://deb.debian.org/debian trixie main contrib non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free-firmware
EOF
fi

# PRoot-safe apt config: avoid sandbox user drop & skip unneeded recommended bloat
cat <<'EOF' > /etc/apt/apt.conf.d/99linux-mobile
APT::Sandbox::User "root";
Acquire::Retries "3";
Acquire::http::Timeout "20";
EOF

echo "Updating Debian package lists..."
apt-get update -o Acquire::Check-Valid-Until=false

install_packages() {
  apt-get install -y --no-install-recommends \
    ca-certificates \
    dbus \
    dbus-x11 \
    xfce4 \
    xfce4-terminal \
    openbox \
    x11-xserver-utils \
    fonts-noto-core \
    fonts-dejavu-core \
    adwaita-icon-theme \
    xdg-utils \
    libgl1-mesa-dri \
    mesa-vulkan-drivers \
    pulseaudio \
    nautilus \
    gnome-console \
    gnome-text-editor \
    epiphany-browser \
    loupe \
    gnome-calculator \
    sudo
}

attempt=1
while true; do
  if install_packages; then
    break
  fi
  if [ "$attempt" -ge 3 ]; then
    echo "apt-get failed after 3 attempts"
    exit 1
  fi
  echo "apt-get failed (attempt $attempt), retrying..."
  attempt=$((attempt + 1))
  apt-get update -o Acquire::Check-Valid-Until=false || true
  sleep 3
done

echo "Cleaning apt cache..."
apt-get clean

echo "Creating mobile user..."
if ! getent group mobile >/dev/null 2>&1; then
  groupadd -g 1050 mobile
fi

if ! id -u mobile >/dev/null 2>&1; then
  useradd -m -u 1050 -g 1050 -G sudo -s /bin/bash mobile
  echo "mobile ALL=(ALL:ALL) NOPASSWD: ALL" > /etc/sudoers.d/mobile
  chmod 440 /etc/sudoers.d/mobile
fi

mkdir -p /home/mobile/.config/openbox
cat <<'XML' > /home/mobile/.config/openbox/rc.xml
<?xml version="1.0" encoding="UTF-8"?>
<openbox_config xmlns="http://openbox.org/3.4/rc">
  <applications>
    <application class="*">
      <decor>no</decor>
      <maximized>yes</maximized>
    </application>
  </applications>
</openbox_config>
XML

mkdir -p /home/mobile/.config/gtk-3.0 /home/mobile/.config/gtk-4.0
cat <<'INI' > /home/mobile/.config/gtk-3.0/settings.ini
[Settings]
gtk-application-prefer-dark-theme=1
gtk-icon-theme-name=Adwaita
gtk-decoration-layout=:close
INI

cp /home/mobile/.config/gtk-3.0/settings.ini /home/mobile/.config/gtk-4.0/settings.ini
chown -R 1050:1050 /home/mobile/.config
echo "Debian + GNOME Mobile setup complete."
