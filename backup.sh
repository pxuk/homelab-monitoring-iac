#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOMELAB_DIR="${HOMELAB_DIR:-$SCRIPT_DIR}"
BACKUP_DIR="${BACKUP_DIR:-$HOMELAB_DIR/backups}"
BACKUP_PREFIX="${BACKUP_PREFIX:-homelab-backup}"
DATE=$(date +"%Y-%m-%d_%H-%M")
ARCHIVE="$BACKUP_DIR/${BACKUP_PREFIX}-$DATE.tar.gz"

ADGUARD_CONF="$HOMELAB_DIR/stacks/adguardhome/conf"
GRAFANA_PATH="${GRAFANA_PATH:-/var/lib/docker/volumes/monitoring_grafana_data/_data}"
KUMA_PATH="${KUMA_PATH:-/var/lib/docker/volumes/monitoring_uptime_kuma_data/_data}"
COMPOSE_FILES="$HOMELAB_DIR/stacks"

mkdir -p "$BACKUP_DIR"

tar -czf "$ARCHIVE" \
  --exclude="stacks/adguardhome/work" \
  "$COMPOSE_FILES" \
  "$ADGUARD_CONF" \
  "$GRAFANA_PATH" \
  "$KUMA_PATH"

find "$BACKUP_DIR" -type f -name "${BACKUP_PREFIX}-*.tar.gz" -mtime +14 -delete

echo "[$DATE] Backup created: $ARCHIVE"
