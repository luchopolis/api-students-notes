#!/bin/sh
# Sin argumentos: un respaldo al arrancar y luego cada 24 h. Con `once`: uno y termina.
umask 077

export RCLONE_CONFIG_R2_TYPE=s3
export RCLONE_CONFIG_R2_PROVIDER=Cloudflare
export RCLONE_CONFIG_R2_ENDPOINT="$BACKUP_S3_ENDPOINT"
export RCLONE_CONFIG_R2_ACCESS_KEY_ID="$BACKUP_S3_ACCESS_KEY_ID"
export RCLONE_CONFIG_R2_SECRET_ACCESS_KEY="$BACKUP_S3_SECRET_ACCESS_KEY"
# El token está limitado a un bucket: no puede comprobar ni crear buckets.
export RCLONE_CONFIG_R2_NO_CHECK_BUCKET=true

log() { echo "$(date -u +%FT%TZ) $*"; }

backup() {
  name="student-manager-$(date -u +%Y%m%d-%H%M%S).dump"

  if ! pg_dump -Fc -f "/backups/$name.tmp"; then
    rm -f "/backups/$name.tmp"
    log "ERROR: pg_dump falló"
    return 1
  fi
  mv "/backups/$name.tmp" "/backups/$name"

  if [ -n "$BACKUP_S3_BUCKET" ] && [ -n "$BACKUP_S3_ACCESS_KEY_ID" ]; then
    if ! rclone copyto "/backups/$name" "r2:$BACKUP_S3_BUCKET/$name"; then
      log "ERROR: $name quedó solo en el servidor, falló la subida a R2"
      return 1
    fi
    log "OK: $name (servidor y R2)"
  else
    log "OK: $name (SOLO en el servidor: faltan las variables BACKUP_S3_*)"
  fi

  find /backups -name 'student-manager-*.dump' -mtime "+${BACKUP_KEEP_DAYS:-7}" -delete

  if [ -n "$BACKUP_PING_URL" ]; then
    wget -q -O /dev/null "$BACKUP_PING_URL" || log "Aviso: no se pudo avisar a BACKUP_PING_URL"
  fi
}

if [ "$1" = "once" ]; then
  backup
  exit
fi

while true; do
  # Si falla, reintenta en una hora.
  if backup; then sleep 86400; else sleep 3600; fi
done
