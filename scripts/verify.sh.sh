#!/usr/bin/env bash
# =============================================================================
# scripts/verify.sh
# =============================================================================
# Runs tests/verification_queries.sql against company_db.
#
# Usage:
#   ./scripts/verify.sh
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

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

echo "==> Running verification queries"
"$MYSQL" \
    -h "$DB_HOST" \
    -P "$DB_PORT" \
    -u "$DB_USER" \
    -p"$DB_PASS" \
    --default-character-set=utf8mb4 \
    "$DB_NAME" < "$PROJECT_ROOT/tests/verification_queries.sql"