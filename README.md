# RiftHosting

## Instalación de Pterodactyl Panel + Wings en tu propio VPS

Este repositorio contiene una guía completa y un script de instalación para desplegar Pterodactyl Panel en un VPS Ubuntu (22.04 / 24.04).

### Archivos incluidos

- `install-pterodactyl.sh`: script para preparar el servidor, instalar dependencias, clonar el panel y dejarlo listo para configuración.
- `pterodactyl-nginx.conf.example`: ejemplo de configuración de Nginx para servir el panel.
- `pterodactyl-wings-config.example.yml`: ejemplo de configuración de Wings (daemon).

---

## Requisitos

- VPS con Ubuntu 22.04 o 24.04
- Acceso `root` o `sudo`
- Nombre de dominio apuntando al VPS
- Un usuario con permiso sudo en el VPS
- Puerto `80` y `443` abiertos
- El dominio debe resolver al VPS antes de generar SSL

---

## Uso rápido

1. Copia el script al VPS.
2. Dale permisos de ejecución:

```bash
sudo chmod +x install-pterodactyl.sh
```

3. Ejecuta el script con tu dominio y contraseña de base de datos:

```bash
sudo ./install-pterodactyl.sh --domain ejemplo.com --db-password "TuPasswordSeguro123"
```

4. Si quieres que el script también genere SSL automático con Let's Encrypt, agrega `--email`:

```bash
sudo ./install-pterodactyl.sh --domain ejemplo.com --db-password "TuPasswordSeguro123" --email admin@ejemplo.com
```

5. Una vez termine, revisa `/var/www/pterodactyl/.env`, ejecuta migraciones y crea el usuario admin.

---

## Guía completa paso a paso

### 1. Preparar el servidor

```bash
sudo apt update
sudo apt upgrade -y
sudo apt install -y curl wget git unzip zip lsb-release ca-certificates gnupg
```

### 2. Instalar dependencias básicas

```bash
sudo apt install -y nginx mariadb-server mariadb-client
sudo apt install -y php8.2 php8.2-fpm php8.2-cli php8.2-mbstring php8.2-xml php8.2-curl php8.2-zip php8.2-mysql php8.2-gd php8.2-bcmath php8.2-intl php8.2-json php8.2-sqlite3 php8.2-redis php8.2-sodium
sudo apt install -y composer git curl unzip zip
```

### 3. Instalar Node.js y npm

```bash
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt install -y nodejs
```

### 4. Configurar la base de datos

```bash
sudo mysql -e "CREATE DATABASE IF NOT EXISTS pterodactyl CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
sudo mysql -e "CREATE USER IF NOT EXISTS 'ptero'@'localhost' IDENTIFIED BY 'TuPasswordSeguro123';"
sudo mysql -e "GRANT ALL PRIVILEGES ON pterodactyl.* TO 'ptero'@'localhost';"
sudo mysql -e "FLUSH PRIVILEGES;"
```

### 5. Clonar Pterodactyl Panel

```bash
cd /var/www
sudo git clone https://github.com/pterodactyl/panel.git pterodactyl
cd /var/www/pterodactyl
sudo cp .env.example .env
```

### 6. Ajustar `.env`

Edita `/var/www/pterodactyl/.env` y configura al menos:

- `APP_URL=https://tu-dominio.com`
- `DB_HOST=127.0.0.1`
- `DB_PORT=3306`
- `DB_DATABASE=pterodactyl`
- `DB_USERNAME=ptero`
- `DB_PASSWORD=TuPasswordSeguro123`

Asegúrate también de revisar:

- `CACHE_DRIVER=file`
- `SESSION_DRIVER=file`
- `QUEUE_CONNECTION=redis`

### 7. Instalar paquetes de Composer y Node

```bash
cd /var/www/pterodactyl
sudo composer install --no-dev --optimize-autoloader
sudo php artisan key:generate --force
sudo npm install
sudo npm run build:production
```

### 8. Permisos

```bash
sudo chown -R www-data:www-data /var/www/pterodactyl
sudo chmod -R 755 /var/www/pterodactyl
sudo find /var/www/pterodactyl/storage -type d -exec chmod 775 {} +
sudo find /var/www/pterodactyl/bootstrap/cache -type d -exec chmod 775 {} +
```

### 9. Migrar la base de datos y crear un usuario admin

```bash
cd /var/www/pterodactyl
sudo php artisan migrate --seed --force
sudo php artisan p:user:make
```

### 10. Configurar Nginx

Edita `pterodactyl-nginx.conf.example` y reemplaza `example.com` con tu dominio.

```bash
sudo cp pterodactyl-nginx.conf.example /etc/nginx/sites-available/pterodactyl
sudo ln -sf /etc/nginx/sites-available/pterodactyl /etc/nginx/sites-enabled/
sudo nginx -t
sudo systemctl restart nginx
```

### 11. Instalar Wings (daemon)

```bash
curl -Lo /tmp/install.sh https://get.pterodactyl.io/wings/install.sh
sudo bash /tmp/install.sh
```

Luego edita `/etc/pterodactyl/config.yml` y pega los valores correctos para tu nodo.

Si quieres un ejemplo de configuración, revisa `pterodactyl-wings-config.example.yml`.

### 12. Activar SSL con Let's Encrypt

Si no usaste `--email` en el script, hazlo manualmente:

```bash
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d tu-dominio.com
```

---

## Ejemplo de configuración de Wings

Guarda la configuración del daemon en `/etc/pterodactyl/config.yml`.

Ejemplo: `pterodactyl-wings-config.example.yml`.

Asegúrate de reemplazar:

- `fqdn`: tu dominio o IP del nodo
- `token_id` y `token`: valores del daemon generados desde el panel
- `upload_limit`: según tu ancho de banda disponible

---

## Temas personalizados

1. Copia el tema que quieras en `/var/www/pterodactyl/resources/themes/tu-tema`.
2. Ajusta los archivos CSS/JS según las instrucciones del tema.
3. Limpia y cachea Laravel:

```bash
cd /var/www/pterodactyl
sudo php artisan view:clear
sudo php artisan config:cache
sudo php artisan route:cache
sudo php artisan optimize
```

4. Si el tema incluye build propio, vuelve a ejecutar:

```bash
sudo npm run build:production
```

---

## Notas

- El script `install-pterodactyl.sh` automatiza la instalación inicial, pero siempre revisa y edita el archivo `.env` antes de migrar.
- Si deseas usar una sola VPS para Panel y Wings, instala Wings en la misma máquina y registra el `daemon token` en el panel.
- Para producción real, lo recomendable es tener el panel en una máquina separada de los nodos de juego.
