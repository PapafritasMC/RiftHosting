#!/usr/bin/env bash
set -euo pipefail

readonly SCRIPT_NAME="install-pterodactyl.sh"
readonly PANEL_PATH="/var/www/pterodactyl"
readonly NGINX_SITE="/etc/nginx/sites-available/pterodactyl"
readonly RUN_USER="${SUDO_USER:-root}"

usage() {
  cat <<EOF
Uso: sudo $SCRIPT_NAME --domain <dominio> --db-password <password> [--email <email>]

Opciones:
  --domain         Dominio principal del panel (ej: panel.midominio.com)
  --db-password    Contraseña segura para el usuario MySQL ptero
  --email          Correo para Certbot y SSL automático (opcional)
  --panel-user     Usuario Linux propietario (default www-data)
  --help           Mostrar esta ayuda
EOF
}

parse_args() {
  DOMAIN=""
  DB_PASSWORD=""
  EMAIL=""
  PANEL_USER="www-data"

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --domain)
        DOMAIN="$2"
        shift 2
        ;;
      --db-password)
        DB_PASSWORD="$2"
        shift 2
        ;;
      --email)
        EMAIL="$2"
        shift 2
        ;;
      --panel-user)
        PANEL_USER="$2"
        shift 2
        ;;
      --help|-h)
        usage
        exit 0
        ;;
      *)
        echo "Opción desconocida: $1"
        usage
        exit 1
        ;;
    esac
  done

  if [[ -z "$DOMAIN" || -z "$DB_PASSWORD" ]]; then
    echo "ERROR: Debes proporcionar --domain y --db-password."
    usage
    exit 1
  fi
}

run_as_user() {
  sudo -u "$RUN_USER" bash -lc "$*"
}

install_packages() {
  echo "==> Actualizando repositorios"
  apt update
  apt upgrade -y

  echo "==> Instalando dependencias básicas"
  apt install -y curl wget git unzip zip lsb-release ca-certificates gnupg

  echo "==> Instalando Nginx, MariaDB y PHP"
  apt install -y nginx mariadb-server mariadb-client
  apt install -y php8.2 php8.2-fpm php8.2-cli php8.2-mbstring php8.2-xml php8.2-curl php8.2-zip php8.2-mysql php8.2-gd php8.2-bcmath php8.2-intl php8.2-json php8.2-sqlite3 php8.2-redis php8.2-sodium

  echo "==> Instalando Composer, Node.js y herramientas de construcción"
  apt install -y composer
  curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
  apt install -y nodejs
}

configure_database() {
  echo "==> Configurando base de datos MariaDB"
  mysql -e "CREATE DATABASE IF NOT EXISTS pterodactyl CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
  mysql -e "CREATE USER IF NOT EXISTS 'ptero'@'localhost' IDENTIFIED BY '${DB_PASSWORD}';"
  mysql -e "GRANT ALL PRIVILEGES ON pterodactyl.* TO 'ptero'@'localhost';"
  mysql -e "FLUSH PRIVILEGES;"
}

install_panel() {
  echo "==> Clonando Pterodactyl Panel"
  rm -rf "$PANEL_PATH"
  mkdir -p "$PANEL_PATH"
  git clone https://github.com/pterodactyl/panel.git "$PANEL_PATH"
  chown -R "$RUN_USER":"$RUN_USER" "$PANEL_PATH"

  cd "$PANEL_PATH"
  cp .env.example .env

  echo "==> Instalando dependencias de PHP"
  run_as_user "cd '$PANEL_PATH' && composer install --no-dev --optimize-autoloader"

  echo "==> Generando APP_KEY"
  run_as_user "cd '$PANEL_PATH' && php artisan key:generate --force"

  echo "==> Instalando dependencias de Node y compilando assets"
  run_as_user "cd '$PANEL_PATH' && npm install"
  run_as_user "cd '$PANEL_PATH' && npm run build:production"
}

configure_env() {
  echo "==> Configurando .env de Pterodactyl"
  cd "$PANEL_PATH"

  sed -i "s|APP_URL=.*|APP_URL=https://${DOMAIN}|" .env
  sed -i "s|DB_HOST=.*|DB_HOST=127.0.0.1|" .env
  sed -i "s|DB_PORT=.*|DB_PORT=3306|" .env
  sed -i "s|DB_DATABASE=.*|DB_DATABASE=pterodactyl|" .env
  sed -i "s|DB_USERNAME=.*|DB_USERNAME=ptero|" .env
  sed -i "s|DB_PASSWORD=.*|DB_PASSWORD=${DB_PASSWORD}|" .env
}

install_nginx() {
  echo "==> Configurando Nginx"
  cp /workspaces/RiftHosting/pterodactyl-nginx.conf.example "$NGINX_SITE"
  sed -i "s|example.com|${DOMAIN}|g" "$NGINX_SITE"
  ln -sf "$NGINX_SITE" /etc/nginx/sites-enabled/pterodactyl
  nginx -t
  systemctl reload nginx
}

install_ssl() {
  if [[ -n "$EMAIL" ]]; then
    echo "==> Instalando Certbot para SSL"
    apt install -y certbot python3-certbot-nginx
    certbot --nginx -d "$DOMAIN" --email "$EMAIL" --agree-tos --redirect --non-interactive || true
  fi
}

set_permissions() {
  echo "==> Ajustando permisos"
  chown -R "$PANEL_USER":"$PANEL_USER" "$PANEL_PATH"
  chmod -R 755 "$PANEL_PATH"
  find "$PANEL_PATH/storage" -type d -exec chmod 775 {} +
  find "$PANEL_PATH/bootstrap/cache" -type d -exec chmod 775 {} +
}

install_wings() {
  echo "==> Instalando Wings"
  curl -Lo /tmp/install.sh https://get.pterodactyl.io/wings/install.sh
  bash /tmp/install.sh
}

finish_message() {
  cat <<EOF

Instalación inicial completada.

Siguientes pasos:
  1. Revisa y completa /var/www/pterodactyl/.env.
  2. Ejecuta:
       cd /var/www/pterodactyl
       php artisan migrate --seed --force
       php artisan p:user:make
  3. Si no usaste --email, instala SSL con certbot manualmente.
  4. Configura Wings en /etc/pterodactyl/config.yml usando el ejemplo incluido.

EOF
}

main() {
  if [[ "${EUID}" -ne 0 ]]; then
    echo "Este script debe ejecutarse como root o con sudo."
    exit 1
  fi

  parse_args "$@"
  install_packages
  configure_database
  install_panel
  configure_env
  install_nginx
  install_ssl
  set_permissions
  install_wings
  finish_message
}

main "$@"
