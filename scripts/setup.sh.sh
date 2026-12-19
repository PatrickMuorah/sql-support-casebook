#!/usr/bin/env bash
# =============================================================================
# scripts/setup.sh
# =============================================================================
# Creates company_db and loads schema + clean seed + dirty data, in that order.
#
# Usage:
#   cp scripts/env.example.sh scripts/env.sh    # fill in DB credentials
#   chmod +x scripts/*.sh
#   ./scripts/setup.sh
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# ---- Load credentials -------------------------------------------------------
if [[ ! -f "$SCRIPT_DIR/env.sh" ]]; then
    echo "ERROR: $SCRIPT_DIR/env.sh not found." >&2
    echo "       Copy scripts/env.example.sh to scripts/env.sh and edit it." >&2
    exit 1
fi
# shellcheck source=/dev/null
source "$SCRIPT_DIR/env.sh"

# Required variables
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

# ---- Helper: run a SQL file against a given database ------------------------
run_sql_file() {
    local db="$1"
    local file="$2"
    echo "==> Loading $(basename "$file") into $db"
    "$MYSQL" \
        -h "$DB_HOST" \
        -P "$DB_PORT" \
        -u "$DB_USER" \
        -p"$DB_PASS" \
        --default-character-set=utf8mb4 \
        "$db" < "$file"
}

# ---- 1. Create the database -------------------------------------------------
echo "==> Creating database '$DB_NAME' (utf8mb4 / utf8mb4_0900_ai_ci)"
"$MYSQL" \
    -h "$DB_HOST" \
    -P "$DB_PORT" \
    -u "$DB_USER" \
    -p"$DB_PASS" \
    -e "CREATE DATABASE IF NOT EXISTS \`$DB_NAME\`
        CHARACTER SET utf8mb4
        COLLATE utf8mb4_0900_ai_ci;"

# ---- 2. Apply schema, clean seed, then dirty data ---------------------------
# 01_schema.sql contains CREATE DATABASE / USE statements of its own, so it is
# run without a target database argument. The seed and dirty files use the
# database selected by the schema, but we pass DB_NAME anyway to be explicit.
echo "==> Applying schema"
"$MYSQL" \
    -h "$DB_HOST" \
    -P "$DB_PORT" \
    -u "$DB_USER" \
    -p"$DB_PASS" \
    --default-character-set=utf8mb4 \
    < "$PROJECT_ROOT/database/01_schema.sql"

run_sql_file "$DB_NAME" "$PROJECT_ROOT/database/02_seed_data.sql"
run_sql_file "$DB_NAME" "$PROJECT_ROOT/database/03_dirty_data.sql"

# ---- 3. Quick sanity check --------------------------------------------------
echo "==> Row counts"
"$MYSQL" \
    -h "$DB_HOST" \
    -P "$DB_PORT" \
    -u "$DB_USER" \
    -p"$DB_PASS" \
    "$DB_NAME" \
    -e "SELECT 'customers'  AS table_name, COUNT(*) AS rows FROM customers
  UNION ALL SELECT 'employees',  COUNT(*) FROM employees
  UNION ALL SELECT 'products',   COUNT(*) FROM products
  UNION ALL SELECT 'orders',     COUNT(*) FROM orders
  UNION ALL SELECT 'order_items',COUNT(*) FROM order_items
  UNION ALL SELECT 'transactions',COUNT(*) FROM transactions;"

echo "==> Done. Run ./scripts/verify.sh to run verification checks."