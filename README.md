# PHP 多版本 Docker 开发环境

用于 PHP 项目本地开发和版本兼容测试，提供 PHP 7.4 / 8.6、Nginx、MySQL 和 Redis。PHP 编译所需的系统依赖包、扩展源码随仓库保存，构建时直接使用本地文件，减少对 Debian、PECL、GitHub 下载服务的依赖。

## 1. 服务与访问地址

| 服务 | 固定版本 | 宿主机访问方式 | 容器内连接地址 |
| --- | --- | --- | --- |
| Nginx | 1.31.11 | `0.0.0.0:8001`、`:8002`、`:18001`、`:18002`、`:3000`、`:13000` | `nginx:8001`、`nginx:8002` 等 |
| PHP 7.4 | 7.4.33 | 通过 demo1 访问 | `php74:9000`，FastCGI |
| PHP 8.6 | 8.6.0 | 通过 demo2 访问 | `php86:9000`，FastCGI |
| MySQL | 镜像 `9.7.4.1`，9.7 LTS | `0.0.0.0:3306` | `mysql:3306` |
| Redis | 8.12.2 | 未映射宿主机端口 | `redis:6379` |
| Gogs | 0.14.4 | <https://localhost:13000/>、SSH 2222 | `gogs:3000` |

| 演示站点 | 浏览器地址 | PHP | 代码目录 | 数据表 |
| --- | --- | --- | --- | --- |
| demo1 | <http://localhost:8001> | 7.4.33 | `www/demo1/` | `demo.demo1` |
| demo2 | <http://localhost:8002> | 8.6.0 | `www/demo2/` | `demo.demo2` |

演示页实际查询 MySQL，并显示 PHP、Nginx、MySQL、Redis 的运行版本。MySQL 的 `SELECT VERSION()` 可能显示 `9.7.4`，与镜像标签 `9.7.4.1` 的表示方式不同。

已发布的端口绑定宿主机所有 IPv4 接口（`0.0.0.0`）。远程访问时请将 localhost 换成服务器 IP 或域名。默认不监听或映射 80 端口，请使用上表中的地址。需要通过域名访问 80 端口时，按第 8 节启用。

**云服务器部署前**，请先用安全组限制来源，尤其是 MySQL 3306 和尚未完成初始化的 Gogs 3000、13000。不要将示例密码用于公网服务。已有数据库需在 MySQL 内修改密码并同步配置。默认 HTTPS 证书只覆盖本机地址，外部访问需使用匹配域名或 IP 的可信证书。

## 2. 环境要求与首次启动

- 在 Linux / WSL 的 Linux 文件系统中操作，例如 `/home/dezhi/docker`。下方命令均在项目根目录执行。
- Docker Engine、支持 BuildKit 的默认 `docker` 驱动构建器，以及支持 `--wait` 的 Docker Compose V2。
- Python 3.9 或更新版本。
- 当前资源集为 **Linux amd64**。PHP 7.4 使用 Debian 11 Bullseye，PHP 8.6 使用 Debian 13 Trixie；不能混用依赖包或直接用于 ARM64。
- 新机器首次使用需要访问 Docker Hub。仅为重新建立依赖资源集时，才额外需要 curl、tar 和 Debian / PECL / GitHub 网络访问。

### 一键初始化（推荐）

在项目根目录运行 `bash init.sh`。脚本仅在缺少 `.env` 时复制示例配置，校验离线资源，补齐缺失的基础镜像，构建 PHP，然后启动服务并等待健康检查。再次运行会利用构建缓存，镜像或配置变更时可能重建容器。日常启动见第 3 节。

如需自定义数据库密码，请在**第一次启动前**复制并修改 `.env`。默认启动 7 个服务，包含自动备份和日志轮转的 `maintenance`。Xdebug 默认关闭，Gogs 随主项目启动，两个演示站点默认同时提供 HTTP 和 HTTPS，见第 11 至 13 节。

### 手动分步安装

新克隆的项目中，先复制密码配置；已有 `.env` 时保留原文件：

```sh
cd ~/docker
if [ ! -f .env ]; then install -m 600 .env.example .env; fi
mkdir -p backups/mysql backups/gogs
```

按需编辑 `.env`，然后依次执行：

```sh
# 补齐缺失的 PHP 基础镜像，并校验本地依赖。
python3 scripts/offline.py prepare

# 拉取直接使用官方镜像的服务。
docker compose pull nginx mysql redis gogs

# 从仓库资源构建两个 PHP 镜像及包含 SQLite 的维护镜像。
docker compose build php74 php86 maintenance

# 使用本机已有镜像启动，不在启动时临时拉取或编译。
docker compose up -d --no-build --pull never --wait

docker compose ps
```

首次编译包含较多扩展，耗时通常比单纯拉取镜像更长。启动顺序为 MySQL 健康后启动 PHP，PHP-FPM 就绪后启动 Nginx；Redis 独立启动，不作为 PHP 的强制依赖。

## 3. 日常启停与验证

从独立部署的旧版 Gogs 升级时，请在更新代码前先到旧版 `app/gogs/` 目录执行 `docker compose down`，保留 `data/`。如果 Gogs 已由主项目管理，先在根目录执行 `docker compose stop gogs`。更新后、首次启动前，将旧的 `app/gogs/data/` 完整迁移至 `gogs/data/`，再运行 `docker compose up -d --wait`。若新旧目录均有数据，请先备份并核对，避免覆盖。

### 日常启停

首次配置完成后，按上次的关闭方式选择启动命令。

| 关闭命令 | 关闭后的状态 | 下次启动 |
| --- | --- | --- |
| `docker compose stop` | 停止并保留容器和项目网络 | `docker compose start` |
| `docker compose down` | 停止并删除容器和项目网络 | `docker compose up -d --wait` |

普通的 `docker compose down` 会保留本地镜像、网站源码、配置文件，以及挂载到宿主机的 MySQL 数据（`mysql/data/`）、Redis 数据（`redis/data/`）和日志（`logs/`）。仅写在容器可写层中的文件会随容器删除。

执行 `down` 后，`start` 无法恢复已删除的容器。只要所需镜像仍在本机且配置未变，直接运行以下命令即可重新创建网络和容器，无需重复首次配置、拉取镜像或编译 PHP。

```sh
docker compose up -d --wait
docker compose ps
```

重启现有容器可用 `docker compose restart`，只重启 Nginx 可用 `docker compose restart nginx`。修改 Compose 配置或容器环境变量后，使用 `docker compose up -d --wait` 应用变更。

### 只使用本地镜像启动

普通的 `up` 在镜像缺失时可能拉取或构建镜像。要确保启动时只使用本地镜像，可在首次构建完成后或日常启动时执行以下命令。

```sh
docker compose up -d --no-build --pull never --wait
```

| 参数 | 作用 |
| --- | --- |
| `up` | 创建并启动服务，配置或镜像变化时按需重建容器 |
| `-d` | 容器在后台运行，终端不持续显示日志 |
| `--no-build` | 禁止自动构建 PHP 镜像 |
| `--pull never` | 禁止从镜像仓库拉取镜像 |
| `--wait` | 等待有健康检查的服务通过检查，其余服务进入运行状态 |

如果缺少镜像，严格使用本地镜像的命令会报错。按第 2 节补齐缺少的镜像后再启动。

### 启动时检查什么

- MySQL 使用 `demo` 账号连接数据库，查询 `demo1` 和 `demo2` 两张表。
- PHP 7.4 和 8.6 分别检查本容器的 PHP-FPM 9000 端口能否连接。
- Redis 使用配置的密码认证，检查 `PING` 是否返回 `PONG`。
- `maintenance` 检查最近一次维护循环是否成功。备份失败时查看 `docker compose logs maintenance`。
- Gogs 检查容器内 HTTP 3000 端口的首页响应。
- Nginx 没有独立健康检查，`--wait` 只确认容器正在运行。要验证网页能否正常访问，可打开第 1 节的两个演示地址或运行下方的冒烟测试。

如果启动失败，先用 `docker compose ps -a` 查看所有容器状态，再用 `docker compose logs --tail=100 mysql` 查看日志，将 `mysql` 换成异常服务名即可。

### 功能验证

启动后可运行：

| 命令 | 验证内容 |
| --- | --- |
| `python3 scripts/smoke.py` | PHP 版本、演示数据、隐藏文件保护及不存在文件的响应 |
| `python3 scripts/check-extensions.py` | 扩展加载、数学运算、图片、ZIP、APCu 等功能 |
| `python3 scripts/check-redis.py` | 两个 PHP 版本的 Redis 认证、读写和过期 |
| `python3 scripts/check-gogs-backup.py` | 用临时数据验证 SQLite WAL 快照、归档恢复、轮换和失败保护 |
| `python3 scripts/check-logs.py` | Nginx、PHP、FPM、MySQL 的日志实际落盘 |

扩展和 Redis 检查可指定运行时，例如 `python3 scripts/check-extensions.py php74`、`python3 scripts/check-redis.py php86`。

日志检查会临时创建随机命名的 PHP 文件，产生约 7 秒的慢请求和 2.2 秒的慢查询，结束后清理测试文件；其他服务的日志中仍会保留测试记录。

## 4. 本地依赖与构建方式

### 仓库保存哪些资源

| 路径 | 用途 |
| --- | --- |
| `php/resources/php74/debs/` | PHP 7.4 基础系统所需的 191 个 Debian 依赖包 |
| `php/resources/php86/debs/` | PHP 8.6 基础系统所需的 223 个 Debian 依赖包 |
| `php/resources/php74/extensions/` | PHP 7.4 的 Redis、APCu、Imagick 源码 |
| `php/resources/php86/extensions/` | PHP 8.6 对应的三个固定提交源码包 |
| `php/resources.lock.json` | 基础镜像 ID/摘要、架构、依赖声明、源码地址及各文件 SHA256 |
| `php/tools/` | Composer PHAR、两个 Xdebug 源码包和独立的 `SHA256SUMS` |
| `php/build-packages.txt` | 共同的直接系统依赖；PHP 8.6 另加 `libonig-dev` |

`php/resources/` 约 191 MB，`php/tools/` 另约 4.4 MB，当前最大单文件约 10.8MB，按普通 Git 文件提交，不使用 Git LFS。`.gitattributes` 禁止转换这些资源的行尾，避免检出后破坏校验值。

项目不保存 Docker 基础镜像或成品镜像归档。MySQL、Redis 的运行数据、日志、密码及额外业务项目也不属于构建资源。

### 联网范围

| 操作 | 网络依赖 |
| --- | --- |
| 已有资源锁时运行 `prepare` | 缺少 PHP 基础镜像时访问 Docker Hub；本地镜像齐全时仅校验 |
| 运行 `verify` | 不联网，要求基础镜像和本地资源已存在 |
| PHP 的编译步骤 | 不联网，直接安装本地 deb 包并编译本地源码 |
| 首次拉取 Nginx / MySQL / Redis / Gogs | 访问 Docker Hub |
| 没有锁文件时重新建立资源集 | 需要 Docker Hub、Debian、PECL、GitHub |

**本地依赖齐全不等于整个项目可以从零完全离线安装。** 基础镜像仍需提前存在于 Docker 中；如果官方删除对应镜像，仅凭本仓库不能重建它。仓库保留的依赖能够避免软件源、扩展源码下架导致的重新下载问题。

Compose 设置了 `build.network: none`，限制 Dockerfile 的 RUN 步骤；此设置不能阻止构建器在缺少基础镜像时尝试解析或拉取镜像，因此应先执行 `prepare`。Dockerfile 使用 Docker 内置 frontend，不额外拉取 frontend 镜像。

### 三个资源命令的区别

```sh
# 有锁文件：补齐锁定的 PHP 基础镜像并校验资源。
python3 scripts/offline.py prepare

# 只校验：文件大小、SHA256、依赖声明、基础镜像 ID 与架构。
python3 scripts/offline.py verify

# 无缓存、关闭构建网络，从源码重新编译两个验证镜像。
python3 scripts/offline.py build
```

`build` 生成 `local/php74-offline:verified` 和 `local/php86-offline:verified`，用于验证可重建性，不会替换 Compose 使用的镜像或重建正在运行的容器。

正式构建、应用镜像时执行：

```sh
python3 scripts/offline.py verify
docker compose build php74 php86 maintenance
docker compose up -d --no-build --pull never --wait
```

仅需重建一个版本时，将构建命令改为 `docker compose build php86`。需要排除旧构建层影响时使用 `docker compose build --no-cache php86`。

### 资源缺失、更新与提交

已有锁文件时，`prepare` 不重新下载依赖包和源码，也不会静默替换旧资源。缺失或损坏的文件应从 Git 的正确版本恢复，不要通过删除锁文件来跳过校验。

需要升级 PHP、扩展或系统依赖时，在独立工作副本中同步处理：

1. 修改 Dockerfile 的基础版本、`scripts/offline.py` 中的版本与源码声明、`php/build-packages.txt` 等相关配置。
2. 将该副本中的旧资源目录和锁文件移到备份位置，再执行 `prepare`，建立新资源集。此阶段在对应干净基础镜像中通过 APT 下载完整依赖，保留官方仓库签名校验。
3. 执行 `build` 验证，正式构建应用后再运行页面、扩展及连接检查；版本变化时同步更新检查脚本和本文。
4. 将资源、锁文件、构建脚本和 Dockerfile 一起提交，避免新旧版本混用。

提交前执行：

```sh
python3 scripts/offline.py check-git-size
git diff --check
```

大小检查覆盖已跟踪和未被忽略的候选文件，拒绝单文件达到或超过 100,000,000 字节。Git 本身不支持按大小自动忽略文件。

## 5. 目录与 Git 管理

```text
.
├── compose.yaml
├── init.sh                     # 一键初始化
├── backups/mysql/              # MySQL 业务库备份，Git 忽略
├── backups/gogs/               # Gogs 归档，Git 忽略
├── maintenance/                # 维护镜像、SQLite 源码和校验清单
├── app/                        # 预留给后续应用
├── gogs/
│   └── data/                   # 仓库、数据库和密钥，Git 忽略
├── .env.example                # 演示密码配置模板
├── www/
│   ├── demo1/               # PHP 7.4 演示站点
│   └── demo2/               # PHP 8.6 演示站点
├── nginx/                      # 主配置与虚拟主机
├── php/
│   ├── php74/                  # PHP 7.4 Dockerfile
│   ├── php86/                  # PHP 8.6 Dockerfile
│   ├── resources/              # 随仓库保存的依赖包、源码及基础包清单
│   ├── tools/                  # Composer、Xdebug 和校验清单
│   ├── resources.lock.json
│   ├── common.ini              # 两个版本共用的 PHP 配置
│   └── fpm-logging.conf
├── mysql/
│   ├── init/                   # 空数据目录首次启动时执行的 SQL
│   └── data/                   # 本机运行数据，Git 忽略
├── redis/
│   └── data/                   # 本机运行数据，Git 忽略
├── scripts/                    # 资源管理及功能检查脚本
└── logs/                       # 映射日志，Git 忽略
```

宿主机的 `www/` 挂载到容器内的 `/var/www/html`。从旧版升级时，如有未纳入 Git 的业务站点，请将它们从原 `html/` 迁移至 `www/`，确认没有同名文件冲突后再启动。执行 `docker compose up -d --wait` 应用新挂载，无需重新构建 PHP 镜像。

`app/` 预留给后续应用，Git 只保留 `.gitkeep` 占位文件。Gogs 使用根目录的 `compose.yaml`，仅将 `gogs/data/` 挂载至 Gogs 的 `/data`。

`.env`、数据库数据、日志、额外 `www/` 站点和额外 `nginx/conf.d/` 配置均被 Git 忽略；两个 demo 站点及其虚拟主机、Gogs 代理配置为例外。业务代码和配置需要自行做好版本管理。克隆仓库不会带回这些被忽略的文件。

## 6. MySQL 与密码配置

`.env.example` 提供以下本地开发默认值；不创建 `.env` 时，Compose 也使用相同默认值：

```dotenv
MYSQL_ROOT_PASSWORD=root_local_password
MYSQL_PASSWORD=demo_local_password
REDIS_PASSWORD=redis_local_password
```

两个 demo 使用数据库 `demo` 和普通账号 `demo`，分别查询 `demo1`、`demo2` 表。每张表包含 `id`、`name` 两个字段，首次初始化各插入两条演示记录。

- PHP 容器中的应用连接 `mysql:3306`；Windows 的 Navicat 等客户端连接 `127.0.0.1:3306`。
- 新增业务项目在自己的应用配置中设置数据库和独立账号，演示用的 `DEMO_DB_*` 变量不会自动配置其他框架。
- MySQL 使用默认 `caching_sha2_password` 认证，两个 PHP 版本均已验证可连接。
- 数据存放在 `mysql/data/`。初始化 SQL 仅在空数据目录首次启动时执行，修改 SQL 后重启不会重置已有数据库。
- `.env` 中的 MySQL 密码用于初始化和容器配置；修改它不会自动改变已有用户密码。已有实例应先通过 `ALTER USER` 修改账号，再同步 `.env` 和应用配置，随后执行 `docker compose up -d --no-build --pull never --wait`。
- 不要通过删除 `mysql/data/` 更新密码、表结构或演示数据。运行数据需要单独备份。

MySQL 健康检查使用 `demo` 账号读取两张演示表；账号、密码或表被删除、修改时，健康检查可能失败，并影响后续 PHP 启动。

### 自动备份与恢复

`maintenance` 复用 MySQL 镜像中的客户端，不启动第二个数据库，也不映射端口。它使用 `MYSQL_ROOT_PASSWORD` 通过内部网络连接 `mysql`，要求该账号允许容器网络连接。现有数据库的密码必须与 `.env` 一致。

- 启动时检查，之后每 5 分钟检查一次。没有最近 24 小时内的备份时，导出全部业务库，包含数据、表结构、触发器、事件和存储过程。停机期间不会运行，启动后补做。
- 备份使用 InnoDB 单事务快照，尽量避免同时修改表结构。排除 `mysql`、`sys`、`information_schema`、`performance_schema`，不含 MySQL 用户和授权、Redis 或 Gogs 文件。Gogs 的 SQLite 和仓库由第 12 节的独立任务备份。
- 归档写入 `backups/mysql/db-<UTC时间>.sql.gz`。压缩校验成功后才轮换，默认保留最近 `BACKUP_KEEP=7` 份，手动备份也参与轮换。失败后 60 秒重试。备份未加密，请另存重要副本到其他设备。

```sh
docker compose exec -T maintenance bash /maintenance.sh backup
ls -lht backups/mysql/
docker compose logs --tail=50 maintenance
```

恢复前先在独立空实例验证。下面的 `mysql-restore` 指自行准备的临时容器，容器内需设置 `MYSQL_ROOT_PASSWORD`。请将路径换成选定的备份文件。**导入会重建同名表，切勿直接对正在使用的业务库试跑。**

```sh
set -o pipefail
file=backups/mysql/替换为实际文件名.sql.gz
gzip -t "$file" && gzip -dc "$file" | docker exec -i mysql-restore sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot'
```

## 7. Redis

Redis 容器名为 `redis`，通过 `redis:6379` 供容器内应用使用，密码与 `.env` 的 `REDIS_PASSWORD` 一致。宿主机没有 6379 端口映射。

```php
$redis = new Redis();
$redis->connect('redis', 6379, 3);
$redis->setOption(Redis::OPT_READ_TIMEOUT, 3);
$redis->auth($password); // 从应用自己的配置读取
```

Redis 启动脚本生成临时认证配置，密码不写入版本库内的 redis.conf，也不放在 Redis 进程参数中。修改 `.env` 的密码后，应用新的容器环境：

```sh
docker compose up -d --no-build --pull never --wait redis php74 php86
python3 scripts/check-redis.py
```

业务项目自己的连接配置也需同步。两个演示页使用 `DEMO_REDIS_*` 变量读取版本信息；PHP Session 存储方式保持由各项目自行选择。

`redis/redis.conf` 默认开启 AOF、每秒同步，数据存放在 `redis/data/`。异常故障仍可能丢失约一秒的数据；持久化不能代替备份。数据内存上限为 256MB，使用 `noeviction`，达到上限后相关写入报错，不自动淘汰 Session 或队列数据；进程总内存还包含持久化缓冲等开销。

多个项目共用实例时使用不同键前缀。数据库编号只能区分命名空间，内存、淘汰策略以及 `FLUSHALL` 等行为仍然作用于同一实例。

## 8. 添加 PHP 站点

1. 将代码放入 `www/example.test/`。Nginx 和两个 PHP 容器内的对应路径统一为 `/var/www/html/example.test/`。
2. 在 `nginx/conf.d/` 新建 `example.test.conf`，监听容器 80 端口，使用 `server_name example.test`，将 `fastcgi_pass` 设为 `php74` 或 `php86`。
3. 在浏览器所在系统的 hosts 文件中增加 `127.0.0.1 example.test`。使用 Windows 浏览器时修改 Windows 的 hosts 文件。
4. 如需使用 `http://example.test/`，在 `compose.yaml` 的 `services.nginx.ports` 列表中添加 `- "127.0.0.1:80:80"`。多个域名可共用这条映射。
5. 检查配置并应用端口变更，无需重建 PHP 镜像。

```sh
docker compose exec nginx nginx -t
docker compose up -d --no-deps nginx
```

以后只修改虚拟主机配置时，运行 `docker compose exec nginx nginx -t && docker compose exec nginx nginx -s reload`。也可用 Host 请求头测试域名。

```sh
curl -H 'Host: example.test' http://127.0.0.1/
```

普通 PHP 站点可参考两个 demo 配置。Laravel 等框架应以 `public/` 为 Web 根目录，只把公开入口转交 PHP：

```nginx
server {
    listen 80;
    server_name example.test;
    root /var/www/html/example.test/public;
    index index.php;

    location ~ /\. {
        deny all;
    }

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location = /index.php {
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME $document_root/index.php;
        fastcgi_pass php86;
    }

    location ~ \.php(?:/|$) {
        return 404;
    }
}
```

Nginx 只读挂载 `www/`，两个 PHP 容器共用可读写挂载。PHP-FPM 以 `www-data` 运行，只给应用需要写入的目录设置权限，例如 Laravel 的 `storage/`、`bootstrap/cache/`。两个 PHP 服务和站点共享文件目录及运行用户，不提供严格的站点隔离。

## 9. PHP 扩展与运行参数

两个版本共同提供：

| 类别 | 扩展或能力 |
| --- | --- |
| 数据库 | PDO、pdo_mysql、mysqli、pdo_pgsql、pgsql、pdo_sqlite、sqlite3 |
| 文本与 Web | mbstring、intl、iconv、curl、openssl、fileinfo、ctype、tokenizer、JSON |
| XML 与集成 | DOM、SimpleXML、XMLReader、XMLWriter、SOAP、XSL、LDAP、Tidy |
| 图片与压缩 | GD（JPEG、PNG、FreeType、WebP）、Imagick、EXIF、ZIP、BZ2、zlib |
| 数学与系统 | BCMath、GMP、calendar、gettext、FTP、sockets、pcntl、shmop、sysvmsg、sysvsem、sysvshm |
| 缓存与加密 | OPcache、Redis、APCu、sodium |

PHP 7.4 使用 Redis 扩展 6.3.0、APCu 5.1.28、Imagick 3.8.1；PHP 8.6 使用锁文件中记录的固定上游提交。这里的 Redis **扩展版本**与 Redis **服务端版本**是两回事。PHP 8.6 的 OPcache 已内置。

已安装 PostgreSQL 驱动，但 Compose 不提供 PostgreSQL 服务。Swoole、MongoDB、Oracle、SQL Server 等业务相关扩展未预装；具体框架和 Composer 依赖仍须支持选择的 PHP 版本。

`php/common.ini` 由两个版本共用：时区 `Asia/Shanghai`，单请求内存 256MB，单文件上传 32MB，POST 请求体 40MB；Nginx 请求体上限同为 40MB。OPcache 每次检查代码时间，便于本地修改。共用的 `php/browscap.ini` 供 `get_browser()` 使用。

PHP 7.4 已停止官方支持，保留用于兼容和过渡。这套配置面向本地开发，发布生产环境前需另行设计权限、网络和运维方案。

## 10. 日志与常见问题

`maintenance` 每 5 分钟检查 `logs/{nginx,mysql,php74,php86}/*.log`。单文件达到 `LOG_MAX_MB=20` MiB 时复制并截断原文件，再压缩副本。每个日志保留 `LOG_KEEP=5` 份归档。检查间隔内可能超出阈值，复制与截断之间写入的少量日志可能丢失。仅适合本地开发。修改 `.env` 的维护参数后运行 `docker compose up -d --wait maintenance`。

| 路径 | 内容 |
| --- | --- |
| `logs/nginx/demo1-access.log`、`demo2-access.log` | 演示站点 HTTP 访问日志 |
| `logs/nginx/demo1-error.log`、`demo2-error.log` | 演示站点 Nginx 错误日志 |
| `logs/nginx/error.log` | Nginx 全局日志 |
| `logs/php74/error.log`、`logs/php86/error.log` | PHP 应用错误 |
| 同目录 `fpm-error.log`、`access.log`、`slow.log` | FPM 进程、请求，以及超过 5 秒请求的堆栈 |
| `logs/mysql/error.log`、`slow.log` | MySQL 错误和超过 2 秒的慢查询 |

Redis 日志写入容器标准输出。启动过程和容器日志可通过以下命令查看：

```sh
docker compose logs --tail=100 nginx php74 php86 mysql redis
tail -f logs/php74/error.log logs/php86/error.log
tail -f logs/mysql/error.log
```

Docker 的 json-file 日志限制为每文件 10MB、保留 3 个文件；该限制不作用于 `logs/` 下的映射日志，映射日志由 `maintenance` 另行轮转。框架自身的日志仍写入框架配置目录。PHP 增加 `SYS_PTRACE` 能力供 FPM 抓取慢请求堆栈，仅用于本地诊断。

| 现象 | 排查方式 |
| --- | --- |
| 构建提示缺少或损坏的 resource | 检查资源是否完整克隆，按锁文件对应的 Git 版本恢复；不要删除锁文件绕过校验 |
| 基础镜像缺失 | 执行 `python3 scripts/offline.py prepare`，需要能够访问 Docker Hub |
| 提示基础镜像与锁不一致 | 检查本机 PHP 标签是否被替换；按锁文件找回正确镜像，或按资源升级流程更新整套依赖 |
| 页面返回 503 | 查看 PHP `error.log`，检查数据库账号、密码、表和服务状态；FPM 健康只代表端口就绪 |
| Nginx 返回 502 或配置检查失败 | 检查 PHP 服务、虚拟主机的 upstream、路径和 `docker compose logs nginx` |
| 改密码后仍无法连接 | MySQL 已有账号需执行 ALTER USER；同步 `.env`、应用配置并重新创建受影响的容器 |
| 域名无法访问、端口站点正常 | 检查访问端 hosts 文件、本机 80 端口映射和 `server_name` |
| 改了配置但没有生效 | Nginx 需检查后 reload；PHP 配置需重启对应服务；Compose 环境变量需执行 up 重建容器 |

## 11. Composer 与 Xdebug

两个 PHP 镜像都包含 [Composer 2.11.4](https://getcomposer.org/download/2.11.4/composer.phar)。在实际项目目录中运行，建议使用宿主机用户，避免生成 root 所有的文件。

```sh
docker compose exec php86 composer --version
# 将 my-project 替换为 www/ 下有 composer.json 的目录
docker compose exec -u "$(id -u):$(id -g)" -e COMPOSER_HOME=/tmp/composer -w /var/www/html/my-project php86 composer install
```

Composer 本体随仓库保存。业务项目首次安装第三方依赖仍可能联网。PHP 7.4 项目将命令中的 `php86` 换成 `php74`。

PHP 7.4 使用 [Xdebug 3.1.6](https://xdebug.org/files/xdebug-3.1.6.tgz)。PHP 8.6 使用 [Xdebug 3.6.0alpha2-dev 固定提交](https://github.com/xdebug/xdebug/commit/61a5212380bbd6f4f173ac4b869ba43fc8f5168f)，属于开发版本。升级工具时同步更新 `php/tools/SHA256SUMS` 和对应 Dockerfile，重新构建并测试。`prepare` 和 `verify` 校验工具，不自动下载替换。

### 开启 Xdebug 断点调试

PHP 7.4 和 8.6 共用一个开关，默认关闭。打开项目根目录的 `.env`，添加或修改以下配置。

```ini
XDEBUG_MODE=debug
```

保存后，在项目根目录执行以下命令，让两个 PHP 容器读取新配置。无需重新构建镜像。单独执行 `docker compose restart` 不会更新容器环境变量。

```sh
docker compose up -d --wait php74 php86
```

在 IDE 中监听 TCP 9003，将容器路径 `/var/www/html` 映射到本地 `www/`，在演示页 `index.php` 设置断点。访问以下任一地址触发调试。

- PHP 7.4 <http://localhost:8001/?XDEBUG_TRIGGER=1>
- PHP 8.6 <http://localhost:8002/?XDEBUG_TRIGGER=1>

容器主动连接 `host.docker.internal:9003`，无需发布 9003 端口。WSL 下请确认 IDE 在容器可达的地址监听，必要时检查防火墙和宿主机网关。

### 关闭 Xdebug（默认）

调试结束后，将 `.env` 中的开关改回以下值。省略该配置时也默认关闭。

```ini
XDEBUG_MODE=off
```

保存后执行以下命令。

```sh
docker compose up -d --wait php74 php86
```

### 检查 Xdebug 状态

```sh
docker compose exec -T php74 php -r 'echo json_encode(xdebug_info("mode")), PHP_EOL;'
docker compose exec -T php86 php -r 'echo json_encode(xdebug_info("mode")), PHP_EOL;'
```

输出 `["debug"]` 表示断点调试已开启，`[]` 表示所有 Xdebug 功能已关闭。关闭后扩展仍会加载，因此 `php -m` 中仍能看到 `xdebug`。

## 12. Gogs 与 Nginx 反向代理

在项目根目录运行 `docker compose up -d --wait` 即可同时启动 Gogs 和 PHP 环境。`docker compose down` 会一起关闭所有服务，保留宿主机上的 Gogs 数据。

| 入口 | 宿主机地址 | 转发方式 |
| --- | --- | --- |
| HTTPS（推荐） | <https://localhost:13000/> | Nginx 使用本地证书，在 Compose 默认网络内转发到 `http://gogs:3000` |
| HTTP | <http://localhost:3000/> | Nginx 转发到同一个 Gogs 服务 |
| Git SSH | `ssh://git@localhost:2222/用户名/仓库名.git` | 宿主机 2222 直连 Gogs 容器的 22 端口 |

远程部署时请把 Gogs 的应用 URL 和 SSH 域名改为实际访问地址。Nginx 通过 Compose 默认网络动态解析 `gogs`，无需手动创建网络。单独停止 Gogs 后，Web 和 SSH 入口不可用，两个 PHP 站点仍可访问。

### 首次安装

打开 <https://localhost:13000/> 创建管理员账号。应用 URL 填 `https://localhost:13000/`，内部 HTTP 端口保留 `3000`，SSH 端口填 `2222`，域名填 `localhost`。TLS 由 Nginx 处理。单机可选 SQLite3，数据库路径填 `/data/gogs/gogs.db`，仓库根目录填 `/data/git/gogs-repositories`。已有实例应同步修改应用外部 URL，使克隆链接使用新地址。

浏览器和 Git 默认可能不信任自签名证书。可在项目根目录为单次 Git 操作指定证书，替换示例中的用户名和仓库名。

```sh
git -c http.sslCAInfo="$PWD/nginx/certs/localhost.crt" clone https://localhost:13000/user/repo.git
docker compose ps gogs
docker compose stop gogs
docker compose up -d --wait gogs
```

### Gogs 自动备份与恢复

现有 `maintenance` 同时负责 MySQL、Gogs 和日志轮转。维护镜像使用项目已有的 PHP 8.6 基础镜像编译 [SQLite 3.55.0 源码](https://www.sqlite.org/2026/sqlite-autoconf-3550000.tar.gz)，再将静态工具复制到 MySQL 镜像。源码随仓库保存在 `maintenance/`，构建时校验 SHA256，无需在线安装软件包。

已有服务器同步代码后，先确认本机已有 `php:8.6.0-fpm` 和 `mysql:9.7.4.1`，再执行以下命令。全新安装已由 `init.sh` 处理。

```sh
mkdir -p backups/gogs
docker compose build maintenance
docker compose up -d --no-deps --wait maintenance
docker compose logs --tail=30 maintenance
ls -lht backups/gogs/
```

- 每 5 分钟检查一次。没有最近 24 小时的 Gogs 归档时自动执行，默认各自保留 `BACKUP_KEEP=7` 份 Gogs 和 MySQL 备份。全新环境尚未安装 Gogs 时自动跳过，完成安装后下一轮开始备份。
- 只读挂载 `gogs/data/`，无需 Docker Socket。从 `gogs/data/gogs/conf/app.ini` 的 `[database]` 读取 SQLite 路径，建议使用 `/data/gogs/gogs.db`。仅支持位于挂载目录内的 SQLite 数据库，其他数据库类型会报错。
- SQLite 使用在线快照并执行完整性检查。归档包含仓库、配置、SSH 密钥、附件、头像和数据库快照，排除 Gogs 日志及数据库临时文件。压缩与归档检查通过后才发布新文件并轮换。失败时保留旧备份，60 秒后重试。
- SQLite 与仓库文件不保证处于同一时刻。重要迁移前可先 `docker compose stop gogs`，手动备份成功后再 `docker compose start gogs`。归档含私钥和账号数据，未加密，请限制权限并加密保存异地副本。

手动备份（也参与轮换）和检查归档内容：

```sh
docker compose exec -T maintenance bash /maintenance.sh backup-gogs
ls -lht backups/gogs/
```

恢复时先选定归档，在空目录中验证。Linux 上使用 root 解压以保留文件所有者。不要直接覆盖运行中的数据目录。

```sh
file=backups/gogs/替换为实际文件名.tar.gz
check_dir=$(mktemp -d)
gzip -t "$file" && sudo tar --numeric-owner -xzf "$file" -C "$check_dir"
echo "$check_dir"
```

确认解压目录内有 `gogs/conf/app.ini`、SQLite 数据库、`git/` 和 `ssh/` 后，停止 Gogs 与维护服务，将现有 `gogs/data/` 完整移到安全位置。将验证过的目录作为新的 `gogs/data/`，检查文件属主和权限，先启动 Gogs 并验证登录和仓库，再启动维护服务。

## 13. 本地 HTTPS

执行 `docker compose up -d --wait` 后，同一个 Nginx 容器同时提供 HTTP 和 HTTPS。首次启动时，容器内的 OpenSSL 自动生成有效期 365 天的自签名证书，后续启动复用已有证书。证书覆盖 localhost 和 127.0.0.1。

| 演示站点 | PHP | HTTP | HTTPS |
| --- | --- | --- | --- |
| demo1 | 7.4 | <http://localhost:8001/> | <https://localhost:18001/> |
| demo2 | 8.6 | <http://localhost:8002/> | <https://localhost:18002/> |

证书和私钥位于 `nginx/certs/`，不提交 Git。脚本不会修改系统信任库，浏览器可能提示证书不受信任。可用以下命令直接验证。

```sh
curl --cacert nginx/certs/localhost.crt https://localhost:18001/
curl --cacert nginx/certs/localhost.crt https://localhost:18002/
```

证书到期时，将原证书和私钥一起移至安全位置，执行 `docker compose restart nginx` 重新生成。若只缺少其中一个文件，启动脚本会报错以保护已有文件。修改站点配置后，可执行 `docker compose exec nginx nginx -t && docker compose exec nginx nginx -s reload` 检查并应用配置。
