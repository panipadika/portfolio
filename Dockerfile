# syntax=docker/dockerfile:1

# ==============================================================================
# Stage 1: Base PHP 8.5 + FrankenPHP runtime (shared between build & production)
# Note: OPcache is built into PHP 8.5 core and tuned via 99-production.ini.
# ==============================================================================
FROM dunglas/frankenphp:1-php8.5 AS base

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && install-php-extensions \
        pdo_mysql \
        pdo_pgsql \
        gd \
        intl \
        bcmath \
        zip \
        exif

WORKDIR /app

# ==============================================================================
# Stage 2: Build Composer dependencies + Vite Plus (Node 22 + Wayfinder PHP)
# Wayfinder invokes `php artisan` during `vp build`, so PHP + vendor must be
# present in the same build stage as Node 22.
# ==============================================================================
FROM base AS builder

RUN apt-get update \
    && apt-get install -y --no-install-recommends git unzip \
    && rm -rf /var/lib/apt/lists/*

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
COPY --from=node:22-bookworm-slim /usr/local/bin/node /usr/local/bin/node
COPY --from=node:22-bookworm-slim /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -sf /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -sf /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

# Install PHP production dependencies first for Docker layer caching
COPY composer.json composer.lock ./
RUN composer install \
    --no-dev \
    --no-interaction \
    --prefer-dist \
    --no-scripts \
    --no-autoloader

# Install JS dependencies for Vite Plus build
COPY package.json package-lock.json .npmrc ./
RUN npm ci

# Copy application source
COPY . .

# Generate optimized Composer autoloader
RUN composer dump-autoload --no-dev --optimize --no-interaction

# Prepare minimal temporary env for Laravel Wayfinder & Vite Plus build
RUN cp .env.example .env \
    && mkdir -p database storage/framework/cache/data storage/framework/sessions storage/framework/views storage/logs bootstrap/cache \
    && touch database/database.sqlite \
    && php artisan key:generate --no-interaction \
    && php artisan package:discover --ansi \
    && npm run build \
    && rm -f .env database/database.sqlite \
    && rm -rf node_modules public/hot storage/logs/*.log storage/framework/views/*.php

# ==============================================================================
# Stage 3: Minimal production image for Render Free (512 MB RAM)
# ==============================================================================
FROM base AS production

WORKDIR /app

# Copy application code, vendor/, and compiled public/build/ from builder
COPY --from=builder /app /app

# Copy production PHP, FrankenPHP/Caddy, and entrypoint configs
COPY docker/php/99-production.ini /usr/local/etc/php/conf.d/99-production.ini
COPY docker/frankenphp/Caddyfile /etc/caddy/Caddyfile
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh

# Normalize line endings (safe when edited on Windows) and set permissions
RUN sed -i 's/\r$//' /usr/local/bin/entrypoint.sh /etc/caddy/Caddyfile /usr/local/etc/php/conf.d/99-production.ini \
    && chmod +x /usr/local/bin/entrypoint.sh \
    && mkdir -p \
        storage/app/private \
        storage/app/public \
        storage/framework/cache/data \
        storage/framework/sessions \
        storage/framework/views \
        storage/logs \
        bootstrap/cache \
    && chmod -R 775 storage bootstrap/cache

ENV APP_ENV=production \
    APP_DEBUG=false \
    PORT=10000 \
    SERVER_NAME=:10000 \
    XDG_CONFIG_HOME=/tmp/caddy/config \
    XDG_DATA_HOME=/tmp/caddy/data

EXPOSE 10000

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
