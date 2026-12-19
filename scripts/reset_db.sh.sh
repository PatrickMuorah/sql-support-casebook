#!/usr/bin/env bash
# =============================================================================
# scripts/reset_db.sh
# =============================================================================
# Drops company_db and re-runs setup.sh. Safe to re-run — always returns the
# database to the baseline (schema + clean seed + dirty data).
#
# Usage:
#   ./scripts/reset_db.sh
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ ! -f "$SCRIPT_DIR/env.sh" ]]; then
    echo "ERROR: $SCRIPT_DIR/env.sh not found." >&2
    echo "       Copy scripts/env.example.sh to scripts/env.sh and edit it." >&2
    exit 1
fi
# shellcheck source=/dev/null
source "$SCRIPT_DIR/env.sh"

for var in DB_HOST DB_PORT DB_USER DB_PASS DB_NAME; do
    if [[ -z "${!var:-}" ]]; then
        echo "ERROR: $var is not set in scripts/env.sh" >&2
        exit 1
    fi
done

MYSQL="${MYSQL_BIN:-mysql}"
if ! command -v "$MYSQL" >/dev/null 2>&1; then
    echo "ERROR: mysql client not found ('$MYSQL')." >&2
    echo "       Install MySQL 8 client or set MYSQL_BIN in scripts/env.sh." >&2
    exit 1
fi

echo "==> Dropping database '$DB_NAME'"
"$MYSQL" \
    -h "$DB_HOST" \
    -P "$DB_PORT" \
    -u "$DB_USER" \
    -p"$DB_PASS" \
    -e "DROP DATABASE IF EXISTS \`$DB_NAME\`;"

echo "==> Re-running setup.sh"
exec "$SCRIPT_DIR/setup.sh"