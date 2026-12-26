#!/bin/sh
set -eu

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export HOME=/root
export LANG=C.UTF-8
export TMPDIR=/tmp

echo "Installing GNOME Mobile apps via dnf..."

install_packages() {
  dnf install -y --setopt=install_weak_deps=False \
    ca-certificates \
    dbus-daemon \
    xfce4-session \
    xfce4-panel \
    xfdesktop \
    xfwm4 \
    xfce4-settings \
    xfce4-terminal \
    openbox \
    xsetroot \
    google-noto-sans-fonts \
    dejavu-sans-fonts \
    adwaita-icon-theme \
    xdg-utils \
    mesa-dri-drivers \
    mesa-vulkan-drivers \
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
    echo "dnf failed after 3 attempts"
    exit 1
  fi
  echo "dnf failed (attempt $attempt), retrying..."
  attempt=$((attempt + 1))
  sleep 3
done

echo "Cleaning dnf cache..."
dnf clean all || true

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
echo "Fedora + GNOME Mobile setup complete."
