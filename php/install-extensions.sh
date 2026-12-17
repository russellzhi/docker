#!/bin/sh
set -eu
major="$(php -r 'echo PHP_MAJOR_VERSION;')"
docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp
docker-php-ext-configure ldap --with-libdir="lib/$(dpkg-architecture -qDEB_HOST_MULTIARCH)"
extensions='bcmath bz2 calendar exif ftp gd gettext gmp intl ldap mbstring mysqli pdo_mysql pdo_pgsql pgsql pcntl shmop soap sockets sysvmsg sysvsem sysvshm tidy xsl zip'
if [ "$major" != 8 ]; then extensions="$extensions opcache"; fi
# Skip modules already compiled into the official base image.
missing=''
for extension in $extensions; do
    if ! php -r "exit(extension_loaded('$extension') ? 0 : 1);"; then
        missing="$missing $extension"
    fi
done
# Limit compiler parallelism so two simultaneous builds do not exhaust RAM.
docker-php-ext-install -j2 $missing
rm -rf /var/lib/apt/lists/*
