# Misma versión mayor que el servicio postgres.
FROM postgres:16-alpine
RUN apk add --no-cache rclone
COPY --chmod=755 backup.sh /usr/local/bin/backup.sh
ENTRYPOINT ["/usr/local/bin/backup.sh"]
