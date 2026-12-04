#!/bin/sh
set -eu

# https://www.postgresql.org/docs/current/app-pgdump.html
# https://www.postgresql.org/docs/current/app-pgrestore.html
cd "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
backup_dir="${BACKUP_DIR:-/var/backups/online-dars}"
retention_days="${BACKUP_RETENTION_DAYS:-14}"
case "$retention_days" in ''|*[!0-9]*) exit 2 ;; esac
umask 077
mkdir -p -- "$backup_dir"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
tmp="$(mktemp "$backup_dir/.online-dars-$stamp.XXXXXX")"
trap 'rm -f -- "$tmp"' EXIT HUP INT TERM
compose() { docker compose -f docker-compose.prod.yml "$@"; }
compose exec -T db sh -c 'exec pg_dump --format=custom --no-owner -U "$POSTGRES_USER" "$POSTGRES_DB"' > "$tmp"
compose exec -T db pg_restore --list < "$tmp" > /dev/null
archive="$backup_dir/online-dars-$stamp.dump"
mv -- "$tmp" "$archive"
find "$backup_dir" -maxdepth 1 -type f -name 'online-dars-*.dump' -mtime "+$retention_days" -delete
printf '%s\n' "$archive"
