"""Prepare and verify local PHP build resources; build without online RUN steps.

Run in WSL from any directory. Only `prepare` accesses upstream services.
Dependency packages and extension sources are kept in Git. Images are not archived.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parent.parent
RESOURCES = ROOT / 'php' / 'resources'
LOCK = ROOT / 'php' / 'resources.lock.json'
RUNTIMES = {
    'php74': {'base': 'php:7.4.33-fpm', 'version': '7.4.33', 'sources': {
        'redis': 'https://pecl.php.net/get/redis-6.3.0.tgz',
        'apcu': 'https://pecl.php.net/get/apcu-5.1.28.tgz',
        'imagick': 'https://pecl.php.net/get/imagick-3.8.1.tgz'}},
    'php86': {'base': 'php:8.6.0-fpm', 'version': '8.6.0', 'sources': {
        'redis': 'https://codeload.github.com/phpredis/phpredis/tar.gz/a6ce1e60b3e81ce3b25174aa5aaefd5590dc64fd',
        'apcu': 'https://codeload.github.com/krakjoe/apcu/tar.gz/fb2c942552a3f5dab7f4dea4afb5cf0831222c57',
        'imagick': 'https://codeload.github.com/Imagick/imagick/tar.gz/55ed2e9fda264395636a2e27e51f31673f5566ab'}}}


def run(args, **kwargs):
    return subprocess.run(args, cwd=ROOT, check=True, **kwargs)


def capture(args):
    return run(args, capture_output=True, text=True).stdout


def info(image):
    return json.loads(capture(['docker', 'image', 'inspect', image]))[0]


def metadata(path):
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(4 * 1024 * 1024), b''):
            digest.update(chunk)
    return {'size': path.stat().st_size, 'sha256': digest.hexdigest()}


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + '.tmp')
    tmp.write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')
    tmp.replace(path)


def read_lock():
    if not LOCK.exists():
        raise RuntimeError('Missing resource lock; run prepare on a connected machine first.')
    return json.loads(LOCK.read_text())


def verify_runtime(name, record):
    directory = RESOURCES / name
    for relative, expected in record['files'].items():
        path = directory / relative
        if not path.is_file() or metadata(path) != expected:
            raise RuntimeError('Missing or damaged resource: ' + str(path))
    actual = {str(p.relative_to(directory)) for pattern in ['debs/*.deb', 'extensions/*.tgz']
              for p in directory.glob(pattern)}
    if actual != set(record['files']):
        raise RuntimeError('Unexpected resource files for ' + name)
    packages = (ROOT / 'php/build-packages.txt').read_text().split()
    if name == 'php86':
        packages.append('libonig-dev')
    if record['packages'] != packages or record['extension_sources'] != RUNTIMES[name]['sources']:
        raise RuntimeError('Dependency declarations changed; create and verify a new resource set: ' + name)
    base = info(record['base'])
    if base['Id'] != record['base_id'] or base['Architecture'] != record['architecture']:
        raise RuntimeError('Base image differs from locked image: ' + record['base'])
    print(name + ': resource checksums and base image OK', flush=True)



def ensure_base(record):
    try:
        base = info(record['base'])
    except subprocess.CalledProcessError:
        references = record.get('repo_digests', [])
        if not references:
            raise RuntimeError('No immutable reference recorded for ' + record['base'])
        reference = references[0]
        print('Pulling locked PHP base: ' + reference, flush=True)
        run(['docker', 'pull', reference])
        base = info(reference)
        if base['Id'] != record['base_id'] or base['Architecture'] != record['architecture']:
            raise RuntimeError('Downloaded base differs from the resource lock')
        run(['docker', 'tag', reference, record['base']])
    if base['Id'] != record['base_id'] or base['Architecture'] != record['architecture']:
        raise RuntimeError('Existing PHP base differs from resource lock; refusing to replace it')


def verify_tools():
    directory = ROOT / 'php' / 'tools'
    for line in (directory / 'SHA256SUMS').read_text().splitlines():
        expected, filename = line.split()
        if metadata(directory / filename)['sha256'] != expected:
            raise RuntimeError('Invalid development tool: ' + filename)
    print('Composer and Xdebug checksums OK')


def prepare():
    verify_tools()
    lock = json.loads(LOCK.read_text()) if LOCK.exists() else {'schema': 1, 'runtimes': {}}
    for name, spec in RUNTIMES.items():
        if name in lock['runtimes']:
            # Existing locks are immutable: never silently replace a missing old file
            # with whatever an upstream tag or repository provides today.
            ensure_base(lock['runtimes'][name])
            verify_runtime(name, lock['runtimes'][name])
            continue
        print('Preparing ' + name + ' from its clean official base', flush=True)
        try:
            base = info(spec['base'])
        except subprocess.CalledProcessError:
            run(['docker', 'pull', spec['base']])
            base = info(spec['base'])
        directory = RESOURCES / name
        debs = directory / 'debs'
        debs.mkdir(parents=True, exist_ok=True)
        extensions = directory / 'extensions'
        extensions.mkdir(exist_ok=True)
        packages = (ROOT / 'php/build-packages.txt').read_text().split()
        if name == 'php86':
            packages.append('libonig-dev')
        script = r'''
set -eu
export DEBIAN_FRONTEND=noninteractive
rm -f /etc/apt/apt.conf.d/docker-clean
if [ "$(php -r 'echo PHP_MAJOR_VERSION;')" = 7 ]; then
    sed -i 's|http://deb.debian.org|https://deb.debian.org|g' /etc/apt/sources.list
    sed -i 's|https://deb.debian.org/debian-security|https://snapshot.debian.org/archive/debian-security/20260831T000000Z|g; /debian-security/s/^deb /deb [check-valid-until=no] /' /etc/apt/sources.list
fi
apt-get -o Acquire::Retries=5 -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30 update
apt-get -o Acquire::Retries=5 -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30 -o Dir::Cache::archives=/out/debs --download-only --no-install-recommends -y install "$@"
rm -f /out/debs/lock
rmdir /out/debs/partial
dpkg-query -W > /out/base-packages.tsv
cat /etc/os-release > /out/os-release
php -v > /out/php-version.txt
'''
        run(['docker', 'run', '--rm', '--entrypoint', 'sh', '-v', str(directory) + ':/out',
             base['Id'], '-c', script, 'sh'] + packages)
        for extension, url in spec['sources'].items():
            target = extensions / (extension + '.tgz')
            if not target.exists():
                temporary = target.with_suffix('.part')
                run(['curl', '--fail', '--location', '--retry', '5', '--retry-delay', '2',
                     '--connect-timeout', '30', '--max-time', '600', '--output', str(temporary), url])
                # Validate archive structure now rather than during a long build.
                run(['tar', '-tzf', str(temporary)], stdout=subprocess.DEVNULL)
                temporary.replace(target)
        files = {str(p.relative_to(directory)): metadata(p)
                 for pattern in ['debs/*.deb', 'extensions/*.tgz'] for p in sorted(directory.glob(pattern))}
        if not list(debs.glob('*.deb')):
            raise RuntimeError('No Debian packages downloaded for ' + name)
        lock['runtimes'][name] = {
            'base': spec['base'], 'base_id': base['Id'], 'repo_digests': base.get('RepoDigests', []),
            'architecture': base['Architecture'], 'php_version': spec['version'],
            'base_packages_sha256': metadata(directory / 'base-packages.tsv')['sha256'],
            'packages': packages, 'extension_sources': spec['sources'], 'files': files}
        write_json(LOCK, lock)
        verify_runtime(name, lock['runtimes'][name])


def verify():
    verify_tools()
    lock = read_lock()
    for name in RUNTIMES:
        if name not in lock['runtimes']:
            raise RuntimeError('Incomplete lock: ' + name)
        verify_runtime(name, lock['runtimes'][name])


def build():
    verify()
    # Separate verification tags preserve current running images.
    for name in RUNTIMES:
        run(['docker', 'build', '--pull=false', '--no-cache', '--network=none',
             '--progress=plain', '-f', 'php/' + name + '/Dockerfile',
             '-t', 'local/' + name + '-offline:verified', 'php'])


def check_git_size():
    """Git ignore rules cannot filter by size; check all tracked/candidate files."""
    paths = set(run(['git', 'ls-files', '--cached', '--others', '--exclude-standard', '-z'],
                    capture_output=True).stdout.split(b'\0'))
    oversized = []
    for raw in paths:
        if not raw:
            continue
        relative = os.fsdecode(raw)
        path = ROOT / relative
        if path.is_file() and path.stat().st_size >= 100_000_000:
            oversized.append((relative, path.stat().st_size))
    for relative, size in oversized:
        print('%s: %.1f MB' % (relative, size / 1_000_000), file=sys.stderr)
    if oversized:
        raise RuntimeError('Files of 100 MB or more must be excluded from Git before committing.')
    print('All tracked and candidate files are below 100 MB.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=['prepare', 'verify', 'build', 'check-git-size'])
    args = parser.parse_args()
    try:
        globals()[args.command.replace('-', '_')]()
    except (RuntimeError, subprocess.CalledProcessError, OSError) as error:
        print('ERROR: ' + str(error), file=sys.stderr)
        sys.exit(1)
