#!/usr/bin/env bash
set -euo pipefail
umask 077
export LC_ALL=C
for value in "$BACKUP_KEEP" "$LOG_MAX_MB" "$LOG_KEEP"; do
    [[ $value =~ ^[1-9][0-9]{0,5}$ ]] || { echo "Invalid maintenance limit: $value" >&2; exit 2; }
done

# Only prune this script's timestamped archives after a successful write.
prune() {
    local keep=$1
    shift
    while (( $# > keep )); do
        if [[ $1 =~ (db-|[.]log[.])[0-9]{8}T[0-9]{15}Z[.](sql[.])?gz$ ]]; then
            rm -- "$1"
        fi
        shift
    done
}

backup() (
    export MYSQL_PWD="$MYSQL_ROOT_PASSWORD"
    query="SELECT SCHEMA_NAME FROM information_schema.SCHEMATA WHERE SCHEMA_NAME NOT IN ('information_schema','performance_schema','sys','mysql') ORDER BY SCHEMA_NAME"
    names=$(mysql -h mysql -uroot -BN -e "$query")
    [[ -n $names ]] || { echo 'No application databases found' >&2; exit 1; }
    mapfile -t dbs <<< "$names"
    tmp=$(mktemp /backups/.dump.XXXXXXXX)
    trap 'rm -f -- "$tmp"' EXIT
    mysqldump -h mysql -uroot --single-transaction --quick --no-tablespaces \
        --routines --events --triggers --hex-blob --set-gtid-purged=OFF \
        --databases -- "${dbs[@]}" | gzip -c > "$tmp"
    gzip -t "$tmp"
    chown --reference=/backups "$tmp"
    out="/backups/db-$(date -u +%Y%m%dT%H%M%S%NZ).sql.gz"
    mv "$tmp" "$out"
    echo "Backup completed: $out"
    prune "$BACKUP_KEEP" /backups/db-????????T???????????????Z.sql.gz
)

rotate() (
    for file in /logs/{mysql,nginx,php74,php86}/*.log; do
        [[ -f $file && ! -L $file && ! -L ${file%/*} ]] || continue
        size=$(stat -c %s "$file")
        (( size >= LOG_MAX_MB * 1048576 )) || continue
        tmp=$(mktemp /logs/.rotate.XXXXXXXX)
        trap 'rm -f -- "$tmp"' EXIT
        # Preserve the inode used by open log writers. Compress after truncation.
        archive="$file.$(date -u +%Y%m%dT%H%M%S%NZ)"
        cp -- "$file" "$tmp"
        mv "$tmp" "$archive"
        truncate -s 0 "$file"
        gzip -- "$archive"
        chown --reference=/logs "$archive.gz"
        prune "$LOG_KEEP" "$file".????????T???????????????Z.gz
    done
)

case "${1:-schedule}" in
    backup) backup ;;
    backup-gogs)
        bash /backup-gogs.sh "${2:-}"
        files=()
        for file in /gogs-backups/gogs-*.tar.gz; do
            [[ $file =~ /gogs-[0-9]{8}T[0-9]{15}Z[.]tar[.]gz$ ]] && files+=("$file")
        done
        while (( ${#files[@]} > BACKUP_KEEP )); do
            rm -- "${files[0]}"
            files=("${files[@]:1}")
        done ;;
    rotate) rotate ;;
    schedule)
        while :; do
            # Use a separate shell so errexit remains active in both jobs.
            failed=0
            if [[ -z $(find /backups -maxdepth 1 -type f -name 'db-????????T???????????????Z.sql.gz' -mmin -1440 -print -quit) ]]; then
                bash "$0" backup || { echo 'Backup failed' >&2; failed=1; }
            fi
            if [[ -z $(find /gogs-backups -maxdepth 1 -type f -name 'gogs-????????T???????????????Z.tar.gz' -mmin -1440 -print -quit) ]]; then
                bash "$0" backup-gogs scheduled || { echo 'Gogs backup failed' >&2; failed=1; }
            fi
            bash "$0" rotate || { echo 'Rotation failed' >&2; failed=1; }
            if (( failed )); then
                rm -f /tmp/maintenance-ok
                sleep 60
            else
                touch /tmp/maintenance-ok
                sleep 300
            fi
        done ;;
    *) exit 2 ;;
esac
