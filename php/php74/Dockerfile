FROM php:7.4.33-fpm

COPY resources.lock.json /usr/local/share/php-resources.lock.json
COPY verify-resources.php /usr/local/bin/project-verify-resources
COPY install-offline-deps.sh install-extensions.sh install-pecl.sh /usr/local/bin/
# Use the bundled Dockerfile frontend; do not download an external syntax image.
# Bind mounts keep the dependency archives out of the final image layers.
RUN --mount=type=bind,source=resources/php74,target=/opt/resources \
    sh /usr/local/bin/install-offline-deps.sh /opt/resources \
    && sh /usr/local/bin/install-extensions.sh \
    && sh /usr/local/bin/install-pecl.sh /opt/resources

COPY install-tools.sh /usr/local/bin/
RUN --mount=type=bind,source=tools,target=/opt/tools \
    sh /usr/local/bin/install-tools.sh xdebug-3.1.6.tgz

COPY entrypoint.sh /usr/local/bin/project-php-entrypoint
RUN chmod +x /usr/local/bin/project-php-entrypoint
ENTRYPOINT ["project-php-entrypoint"]
CMD ["php-fpm"]
