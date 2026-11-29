# Garuda-Hub - Laravel 12 untuk Render
FROM php:8.4-apache-bookworm

WORKDIR /var/www/html

# Ekstensi PHP: pdo_pgsql untuk Neon, pdo_mysql untuk lokal
RUN apt-get update && apt-get install -y --no-install-recommends git unzip libpq-dev libzip-dev libicu-dev \
    && docker-php-ext-install pdo_pgsql pdo_mysql zip intl bcmath opcache \
    && rm -rf /var/lib/apt/lists/*

# Mode production + sembunyikan versi PHP
RUN mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini" \
    && echo "expose_php=Off" > "$PHP_INI_DIR/conf.d/security.ini"

COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer

# Dependency dulu (agar build berikutnya lebih cepat)
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-interaction --prefer-dist --no-scripts --no-autoloader

# Kode aplikasi
COPY . .
RUN composer dump-autoload --no-dev --optimize \
    && php artisan package:discover --ansi

# Apache: DocumentRoot ke folder public, aktifkan .htaccess, port 10000 (default Render)
RUN a2enmod rewrite headers \
    && sed -i 's!DocumentRoot /var/www/html!DocumentRoot /var/www/html/public!' /etc/apache2/sites-available/000-default.conf \
    && printf '<Directory /var/www/html/public>\n    AllowOverride All\n    Require all granted\n</Directory>\n' > /etc/apache2/conf-available/laravel.conf \
    && a2enconf laravel \
    && sed -i 's/^Listen 80$/Listen 10000/' /etc/apache2/ports.conf \
    && sed -i 's/<VirtualHost \*:80>/<VirtualHost *:10000>/' /etc/apache2/sites-available/000-default.conf \
    && echo "ServerTokens Prod" >> /etc/apache2/conf-available/security.conf \
    && echo "ServerSignature Off" >> /etc/apache2/conf-available/security.conf

# Folder yang harus bisa ditulis Laravel
RUN mkdir -p storage/framework/cache/data storage/framework/sessions storage/framework/views storage/logs bootstrap/cache \
    && chown -R www-data:www-data storage bootstrap/cache

EXPOSE 10000

# Saat start: migrate (atau migrate:fresh --seed kalau RUN_SEED=true), lalu jalankan Apache
CMD ["sh", "-c", "if [ \"$RUN_SEED\" = \"true\" ]; then php artisan migrate:fresh --seed --force; else php artisan migrate --force; fi && chown -R www-data:www-data storage bootstrap/cache && exec apache2-foreground"]
