#!/bin/sh
set -eu
cd /opt/tools
sha256sum -c SHA256SUMS
install -m 755 composer.phar /usr/local/bin/composer
mkdir /tmp/xdebug
tar -xzf "$1" -C /tmp/xdebug --strip-components=1
cd /tmp/xdebug
phpize
./configure --enable-xdebug
make -j2
make install
docker-php-ext-enable --ini-name zz-xdebug.ini xdebug
cat >> "$PHP_INI_DIR/conf.d/zz-xdebug.ini" <<'INI'
xdebug.mode=off
xdebug.start_with_request=trigger
xdebug.client_host=host.docker.internal
xdebug.client_port=9003
INI
php -r 'exit(extension_loaded("xdebug") ? 0 : 1);'
composer --version --no-ansi
rm -rf /tmp/xdebug
