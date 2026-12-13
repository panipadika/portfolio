#!/bin/sh
set -eu

cd /app

echo "[entrypoint] Preparing directories..."
mkdir -p \
    /tmp/caddy/config \
    /tmp/caddy/data \
    storage/app/private \
    storage/app/public \
    storage/framework/cache/data \
    storage/framework/sessions \
    storage/framework/views \
    storage/logs \
    bootstrap/cache

if [ -z "${APP_KEY:-}" ]; then
    echo "[entrypoint] ERROR: APP_KEY is not set! Generate one with 'php artisan key:generate --show' and add it to Render Environment Variables." >&2
    exit 1
fi

# ------------------------------------------------------------------------------
# Configure MySQL TLS CA certificate automatically for TiDB Cloud / Aiven
# - Aiven: set DB_SSL_CA_BASE64 (base64 of ca.pem) or DB_SSL_CA_PEM
# - TiDB Cloud Serverless: uses Debian system CA bundle automatically
# ------------------------------------------------------------------------------
if [ -n "${DB_SSL_CA_BASE64:-}" ]; then
    printf '%s' "$DB_SSL_CA_BASE64" | base64 -d > /tmp/db-ca.pem
    export MYSQL_ATTR_SSL_CA=/tmp/db-ca.pem
    echo "[entrypoint] Loaded MySQL CA certificate from DB_SSL_CA_BASE64."
elif [ -n "${DB_SSL_CA_PEM:-}" ]; then
    printf '%s\n' "$DB_SSL_CA_PEM" > /tmp/db-ca.pem
    export MYSQL_ATTR_SSL_CA=/tmp/db-ca.pem
    echo "[entrypoint] Loaded MySQL CA certificate from DB_SSL_CA_PEM."
elif [ "${DB_CONNECTION:-mysql}" = "mysql" ] || [ "${DB_CONNECTION:-mysql}" = "mariadb" ]; then
    if [ -z "${MYSQL_ATTR_SSL_CA:-}" ] && [ "${DB_SSL_DISABLE:-false}" != "true" ] && [ -f /etc/ssl/certs/ca-certificates.crt ]; then
        export MYSQL_ATTR_SSL_CA=/etc/ssl/certs/ca-certificates.crt
        echo "[entrypoint] Using system CA bundle for MySQL TLS (TiDB Cloud compatible)."
    fi
fi

# Create storage symlink (non-fatal; PublicStorageController also serves /storage/*)
php artisan storage:link --no-interaction >/dev/null 2>&1 || true

# Rebuild caches against runtime environment variables.
# Note: route:cache is intentionally skipped because routes/web.php defines Closure routes.
echo "[entrypoint] Warming Laravel caches..."
php artisan config:clear --no-interaction
php artisan route:clear --no-interaction
php artisan config:cache --no-interaction
php artisan view:cache --no-interaction
php artisan event:cache --no-interaction

# Run database migrations with retry (handles cold-start wakeups on serverless DBs)
if [ "${RUN_MIGRATIONS:-true}" = "true" ]; then
    echo "[entrypoint] Running database migrations..."
    attempt=1
    max_attempts=5
    until php artisan migrate --force --no-interaction; do
        if [ "$attempt" -ge "$max_attempts" ]; then
            echo "[entrypoint] ERROR: Database migration failed after ${max_attempts} attempts." >&2
            exit 1
        fi
        echo "[entrypoint] Migration attempt ${attempt}/${max_attempts} failed; retrying in 4s..."
        attempt=$((attempt + 1))
        sleep 4
    done
fi

# Safe one-time initial seed: ONLY executes when RUN_INITIAL_SEED=true AND users table is empty
# (prevents PortfolioSeeder::truncate() from ever wiping data on subsequent redeploys)
if [ "${RUN_INITIAL_SEED:-false}" = "true" ]; then
    user_count=$(php -r '
        require "/app/vendor/autoload.php";
        $app = require "/app/bootstrap/app.php";
        $app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
        echo App\Models\User::count();
    ' 2>/dev/null || echo "error")

    if [ "$user_count" = "0" ]; then
        echo "[entrypoint] Database is empty. Running initial DatabaseSeeder..."
        php artisan db:seed --force --no-interaction
    elif [ "$user_count" = "error" ]; then
        echo "[entrypoint] WARNING: Could not inspect users table; skipping initial seed." >&2
    else
        echo "[entrypoint] Existing users found (${user_count}); skipping initial seed to protect data."
    fi
fi

echo "[entrypoint] Starting FrankenPHP on port ${PORT:-10000}..."
exec frankenphp run --config /etc/caddy/Caddyfile --adapter caddyfile
