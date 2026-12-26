#!/bin/sh
set -eu

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export HOME=/root
export LANG=C.UTF-8
export TMPDIR=/tmp

sed -i 's/^CheckSpace/#CheckSpace/' /etc/pacman.conf
if ! grep -q '^DisableSandbox' /etc/pacman.conf; then
  sed -i '/^\[options\]/a DisableSandbox' /etc/pacman.conf
fi
if ! grep -q '^IgnorePkg' /etc/pacman.conf; then
  sed -i '/^\[options\]/a IgnorePkg = linux-aarch64 linux-firmware linux-firmware-* mkinitcpio' /etc/pacman.conf
fi
if grep -q '^#ParallelDownloads' /etc/pacman.conf; then
  sed -i 's/^#ParallelDownloads.*/ParallelDownloads = 5/' /etc/pacman.conf
elif ! grep -q '^ParallelDownloads' /etc/pacman.conf; then
  sed -i '/^\[options\]/a ParallelDownloads = 5' /etc/pacman.conf
fi

if [ ! -f /root/.lm_keyring_ready ]; then
  pacman-key --init
  pacman-key --populate archlinuxarm
  touch /root/.lm_keyring_ready
fi

install_packages() {
  pacman -Syu --noconfirm --needed \
    dbus \
    xfce4 \
    xfce4-terminal \
    openbox \
    xorg-xsetroot \
    noto-fonts \
    ttf-dejavu \
    adwaita-icon-theme \
    xdg-utils \
    mesa \
    vulkan-swrast \
    pulseaudio \
    nautilus \
    gnome-console \
    gnome-text-editor \
    epiphany \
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
    echo "pacman failed after 3 attempts"
    exit 1
  fi
  echo "pacman failed (attempt $attempt), retrying..."
  attempt=$((attempt + 1))
  sleep 3
done

echo "Creating mobile user..."
if ! getent group mobile >/dev/null 2>&1; then
  groupadd -g 1050 mobile
fi

if ! id -u mobile >/dev/null 2>&1; then
  useradd -m -u 1050 -g 1050 -G wheel -s /bin/bash mobile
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
