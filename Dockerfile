# ==========================================
# 1. IMAGE PHP / APACHE
# ==========================================

FROM php:8.2-apache AS base

RUN apt-get update && apt-get install -y \
    git \
    unzip \
    libicu-dev \
    libzip-dev \
    && docker-php-ext-install \
        pdo_mysql \
        intl \
        zip \
        opcache \
    && a2enmod rewrite \
    && rm -rf /var/lib/apt/lists/*

# Configuration Apache pour Symfony
RUN sed -i 's#/var/www/html#/var/www/html/public#g' \
    /etc/apache2/sites-available/000-default.conf

COPY symfony.conf /etc/apache2/conf-available/symfony.conf

RUN a2enconf symfony

# Installation de Composer
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

WORKDIR /var/www/html


# ==========================================
# 2. DEPENDANCES PHP
# ==========================================

FROM base AS dependencies

COPY composer.json composer.lock ./

RUN composer install \
    --no-dev \
    --no-scripts \
    --no-interaction \
    --prefer-dist \
    --optimize-autoloader


# ==========================================
# 3. COMPILATION DES ASSETS FRONTEND
# ==========================================

FROM node:20-bullseye AS frontend

WORKDIR /app

# Fichiers de configuration npm
COPY package.json package-lock.json ./

# Dependances JavaScript fournies par Symfony
COPY --from=dependencies \
    /var/www/html/vendor/symfony/stimulus-bundle/assets \
    ./vendor/symfony/stimulus-bundle/assets

COPY --from=dependencies \
    /var/www/html/vendor/symfony/ux-turbo/assets \
    ./vendor/symfony/ux-turbo/assets

# Installation des dependances JavaScript
RUN npm ci

# Sources et configuration Webpack Encore
COPY assets ./assets
COPY webpack.config.js ./

# Compilation des assets de production
RUN npm run build


# ==========================================
# 4. IMAGE FINALE
# ==========================================

FROM dependencies AS final

# Copie du projet Symfony
COPY . .

# Recuperation des assets compiles
COPY --from=frontend \
    /app/public/build \
    ./public/build

# Optimisation de l'autoload Symfony
RUN composer dump-autoload --optimize --no-dev \
    && mkdir -p var \
    && chown -R www-data:www-data var

# Environnement de production
ENV APP_ENV=prod

EXPOSE 80
