# Local Setup Guide (MySQL 8)

Step-by-step instructions to get `company_db` running on your machine. No Docker, no external services.

## Prerequisites

- **MySQL 8.0.16 or later** (server + client). Verify with:

  ```bash
  mysql --version
  ```

- **Bash** — Linux/macOS terminal, or Git Bash / WSL on Windows.
- **Git** to clone the repository.

The 8.0.16 minimum matters because `CHECK` constraints (used on `products.unit_price` and `order_items.quantity`) are only enforced from that release. Earlier 8.0 builds parse them and silently ignore them.

## 1. Install MySQL

### Windows

1. Download the MySQL 8 Installer from <https://dev.mysql.com/downloads/installer/>.
2. Choose **Developer Default** or **Server only**; set a root password during setup.

### macOS (Homebrew)

```bash
brew install mysql
brew services start mysql
mysql_secure_installation
```

### Linux (Debian/Ubuntu)

```bash
sudo apt update
sudo apt install mysql-server
sudo systemctl enable --now mysql
sudo mysql_secure_installation
```

### Linux (Fedora/RHEL)

```bash
sudo dnf install mysql-server
sudo systemctl enable --now mysqld
sudo mysql_secure_installation
```

Confirm the server is up:

```bash
mysql -u root -p -e "SELECT VERSION();"
```

## 2. Enable the binary log (for Scenario 5)

Scenario 5 recovers from an accidental `UPDATE` using the binary log. MySQL 8.0 enables `log_bin` by default, but verify:

```sql
SHOW VARIABLES LIKE 'log_bin';         -- expect ON
SHOW VARIABLES LIKE 'binlog_format';   -- expect ROW
```

If `log_bin` is `OFF` or `binlog_format` is not `ROW`, add these lines to your `my.cnf` / `my.ini` under `[mysqld]` and restart MySQL:

```ini
[mysqld]
log_bin = mysql-bin
binlog_format = ROW
server_id = 1
```

Config file locations:

- **Linux:** `/etc/mysql/my.cnf` or `/etc/my.cnf`
- **macOS (Homebrew):** `$(brew --prefix)/etc/my.cnf`
- **Windows:** `C:\ProgramData\MySQL\MySQL Server 8.0\my.ini`

## 3. Clone the repository

```bash
git clone https://github.com/PatrickMuorah/sql-support-casebook
cd sql-support-casebook
```

## 4. Configure database credentials

```bash
cp scripts/env.example.sh scripts/env.sh
```

Edit `scripts/env.sh`:

```bash
DB_HOST="localhost"
DB_PORT="3306"
DB_USER="root"
DB_PASS="your_mysql_root_password"
DB_NAME="company_db"
```

`scripts/env.sh` is listed in `.gitignore` and will not be committed.

## 5. Run the setup script

```bash
chmod +x scripts/*.sh
./scripts/setup.sh
```

What it does:

1. Creates the `company_db` database (`utf8mb4` / `utf8mb4_0900_ai_ci`).
2. Loads `database/01_schema.sql` — tables, keys, constraints.
3. Loads `database/02_seed_data.sql` — clean records.
4. Loads `database/03_dirty_data.sql` — the deliberate problems for each scenario.

Expected final line: `==> Done.`

## 6. Verify the load

```bash
./scripts/verify.sh
```

You should see row counts for all six tables and a passing result for each verification check. If a table is empty or a check fails, the previous import failed silently — see [Troubleshooting](#troubleshooting) below.

## 7. Reset between scenarios

After working through a scenario you may have altered data. To return to the baseline:

```bash
./scripts/reset_db.sh
```

This drops `company_db` and re-runs `setup.sh`. Safe to re-run — it always returns to the baseline.

## Connecting manually

You can also open an interactive session:

```bash
mysql -h localhost -u root -p company_db
```

Then run baseline queries directly:

```sql
SOURCE queries/01_customer_lookup.sql;
```

Or use a GUI client (MySQL Workbench, DBeaver, TablePlus, DataGrip) with the same host, port, user, and database name.

## Troubleshooting

**`ERROR 1045 (28000): Access denied for user 'root'@'localhost'`**

- The password in `scripts/env.sh` does not match your MySQL root password.
- On fresh Ubuntu installs, `root` may use `auth_socket` instead of a password. Either switch to a password user or create a dedicated app user (see below).

**`ERROR 2002 (HY000): Can't connect to local MySQL server`**

The MySQL service is not running. Start it:

- **Linux:** `sudo systemctl start mysql`
- **macOS:** `brew services start mysql`
- **Windows:** Services → MySQL80 → Start

**`ERROR 1267 (HY000): Illegal mix of collations`**

Expected during Scenario 2. It is part of the simulation, not a setup failure.

**`mysql: command not found` on Windows**

The MySQL `bin` directory is not on your `PATH`. Either add it, or run the scripts from Git Bash after adding `C:\Program Files\MySQL\MySQL Server 8.0\bin` to your `PATH`.

**`CHECK` constraints not being enforced**

The server is older than 8.0.16. Upgrade MySQL, or note that the schema's `CHECK` clauses are inert on your version.

**Setup script stops partway with an SQL error**

The schema did not load cleanly. Re-run after a reset to see the failing line:

```bash
./scripts/reset_db.sh
```

Then scroll up to the first error message in the output.

## Optional: dedicated application user

Using `root` is fine for a local portfolio project. To use a less privileged account instead:

```sql
CREATE USER 'casebook'@'localhost' IDENTIFIED BY 'casebook_pass';
GRANT ALL PRIVILEGES ON company_db.* TO 'casebook'@'localhost';
FLUSH PRIVILEGES;
```

Then set `DB_USER="casebook"` and `DB_PASS="casebook_pass"` in `scripts/env.sh`.
