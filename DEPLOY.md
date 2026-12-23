# Despliegue en un VPS de DigitalOcean (un solo usuario)

```
navegador ─► Caddy (80/443) ─► /       frontend
                            └► /api/*  NestJS ─► Postgres (contenedor)
                                              └► Cloudflare R2 (.xlsx)
             backup ─► ./backups y R2 (dump diario)
```

Todo está en `docker-compose.prod.yaml`. Archivos relacionados: `Dockerfile`, `deploy/Caddyfile`, `deploy/backup/`, `.env.production.example`.

## 1. Una sola vez

**Droplet**: plan *Basic*, 1 GB (unos 6 USD al mes), Ubuntu 24.04, con *Monitoring* activado y tu clave SSH.

**Cloud Firewall** (Networking → Firewalls), aplicado al Droplet: entrada `22`, `80` y `443`. Mientras uses HTTP por IP, limita el origen a tu IP. No uses `ufw` para esto: Docker se lo salta.

**En el Droplet** (`ssh root@IP`):

```bash
curl -fsSL https://get.docker.com | sh

# Swap: con 1 GB de RAM la compilación se queda sin memoria
fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab

# Deja que el Droplet lea tus repos (ver abajo) y clona los dos, uno al lado del otro
git clone git@github.com:luchopolis/api-students-notes.git ~/student-manager
git clone git@github.com:luchopolis/student-manager-front.git ~/student-manager-frontend
cd ~/student-manager
cp .env.production.example .env && chmod 600 .env && nano .env
mkdir -p backups
```

En `.env` rellena como mínimo `POSTGRES_PASSWORD`, `JWT_SECRET`, `ADMIN_EMAIL` y `ADMIN_PASSWORD`.

**Acceso a GitHub** (si los repos son privados): GitHub no permite reutilizar una *deploy key* en dos repos, así que añade la clave del Droplet (`ssh-keygen -t ed25519`, luego `cat ~/.ssh/id_ed25519.pub`) en tu cuenta → *Settings → SSH and GPG keys*. Esa clave da acceso a todos tus repos; si prefieres limitarlo, crea una clave por repo como deploy key de solo lectura.

## 2. Cada despliegue

En el Droplet:

```bash
cd ~/student-manager-frontend && git pull
cd ~/student-manager && git pull
docker compose build
docker compose run --rm --build migrate   # esquema y usuario principal
docker compose up -d
docker compose logs -f api
```

La app queda en `http://IP` (o `https://tudominio`).

## Dominio y HTTPS

Apunta un registro `A` del dominio a la IP, pon `SITE_ADDRESS=notas.tudominio.com` en `.env`, abre `80` y `443` a todo el mundo y ejecuta `docker compose up -d`. Caddy pide y renueva el certificado. El frontend no necesita cambios.

Sin dominio, la contraseña y los datos viajan sin cifrar: usa datos inventados.

## Cloudflare R2

1. Crea dos buckets, por ejemplo `student-manager-files` y `student-manager-backups`.
2. Crea un token *Object Read & Write* para cada uno, limitado a su bucket.
3. Copia a `.env` el endpoint (`https://<ACCOUNT_ID>.r2.cloudflarestorage.com`), los nombres y las claves (`S3_*` y `BACKUP_S3_*`).
4. En el bucket de respaldos, añade una regla de ciclo de vida que borre a los 90 días.
5. `docker compose up -d`, genera un Excel y descárgalo.

## Respaldos

Se hace uno al arrancar el servicio `backup` y otro cada 24 h.

```bash
docker compose logs backup               # ver que se ejecutan
docker compose run --rm backup once      # uno ahora mismo
ls -lh backups/
```

**Restaurar** (borra y reemplaza los datos actuales):

```bash
docker compose stop api backup
docker compose exec -T postgres pg_restore -U student -d student_manager --clean --if-exists --no-owner --single-transaction < backups/ARCHIVO.dump
docker compose up -d
```

## Operación

- **Contraseña de la app**: cambia `ADMIN_PASSWORD` y ejecuta `docker compose run --rm --build migrate`. Para cerrar las sesiones abiertas, cambia también `JWT_SECRET` y `docker compose up -d`.
- **Nunca** ejecutes `docker compose down -v` en el servidor: borra la base de datos.
- **Datos que ya tengas en otra base** (p. ej. Neon): se pasan con `pg_dump -Fc` y el comando de restaurar.

## Despliegue sin VPS: Render (API) + Cloudflare Pages (frontend)

Todo gratis y con HTTPS. La base de datos va en Neon (crea el proyecto y usa la connection string *directa*, host sin `-pooler`, con `?sslmode=require`) y los archivos en R2 (sección "Cloudflare R2").

```
navegador ─► https://<proyecto>.pages.dev        Cloudflare Pages → frontend (dist/)
          ─► https://<servicio>.onrender.com     Render (Docker)  → Neon + R2
pinger cada 10 min ─► https://<servicio>.onrender.com/health   (evita que se duerma)
```

**Por qué el ping**: el plan Free de Render apaga el servicio tras ~15 min sin tráfico y el siguiente
request tarda 30–60 s en arrancarlo. Las horas gratis al mes alcanzan para tener un servicio encendido
todo el mes, así que un ping periódico lo mantiene despierto. `/health` no toca la base, así que Neon
puede seguir suspendiéndose cuando nadie usa la app (despierta en menos de un segundo).
Límites y condiciones del plan gratis cambian: revísalos en render.com/pricing.

### 1. Esquema y usuario en Neon (desde tu máquina, una vez y tras cada cambio del esquema)

```bash
cd api-student-manager && yarn build
DATABASE_URL='postgresql://…neon.tech/neondb?sslmode=require' \
ADMIN_NAME='Profesora' ADMIN_EMAIL='profesora@ejemplo.com' ADMIN_PASSWORD='clave-larga' \
sh -c 'npx prisma db update --no-interactive && node dist/prisma/seed-admin.js'
```

(Es lo mismo que hace el servicio `migrate` del compose. Render Free no tiene pre-deploy command.)

### 2. API en Render

1. Sube el repo del backend a GitHub.
2. Render → *New* → *Blueprint* → elige el repo. Lee `render.yaml` y pide los valores marcados como secretos:
   `CORS_ORIGIN` (la URL de Pages del paso 3; puedes poner una provisional y cambiarla después),
   `DATABASE_URL`, `S3_BUCKET`, `S3_ENDPOINT`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`.
   `JWT_SECRET` se genera solo.
3. Al terminar, abre `https://<servicio>.onrender.com/health` → `{"status":"ok"}`.

Cada `git push` a la rama principal redespliega.

### 3. Frontend en Cloudflare Pages

Pages → *Create* → *Connect to Git* → repo del frontend:

- Build command: `npm run build` · Output: `dist`
- Variable de entorno: `VITE_API_URL=https://<servicio>.onrender.com`

Pages sirve `index.html` en rutas desconocidas, así que las rutas de React Router funcionan al recargar.
Pon la URL final (`https://<proyecto>.pages.dev`) en `CORS_ORIGIN` de Render.

### 4. Ping para que no se duerma

En **cron-job.org** (o UptimeRobot), crea un monitor `GET https://<servicio>.onrender.com/health` cada 10 minutos.
Además te avisa por email si la API deja de responder.

### Qué sigue sin estar garantizado

- Render puede reiniciar el servicio (redeploys, mantenimiento): unos segundos o un minuto sin servicio.
- Si el ping falla un rato, el siguiente acceso tendrá el arranque en frío de 30–60 s.
- Para "nunca se cae" de verdad hace falta un plan de pago (Render Starter, un VPS pequeño, etc.).
