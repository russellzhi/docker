# Use the existing PHP build toolchain, without additional image downloads.
FROM php:8.6.0-fpm AS sqlite
WORKDIR /src
COPY sqlite-autoconf-3550000.tar.gz SHA256SUMS ./
RUN sha256sum -c SHA256SUMS \
    && tar -xzf sqlite-autoconf-3550000.tar.gz --strip-components=1 \
    && gcc -static -Os -s -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_THREADSAFE=1 \
       shell.c sqlite3.c -o /sqlite3 -lm -lpthread

FROM mysql:9.7.4.1
COPY --from=sqlite /sqlite3 /usr/local/bin/sqlite3
RUN sqlite3 -version && tar --version
