"""Test the built maintenance image with isolated fixtures, never production data."""
import sqlite3
import subprocess
import tarfile
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
image = subprocess.check_output(
    ['docker', 'compose', 'images', '-q', 'maintenance'], cwd=root, text=True
).strip()
with tempfile.TemporaryDirectory() as tmp:
    base = Path(tmp)
    data, dest = base / 'data', base / 'backups'
    dest.mkdir()
    for folder in ['git/example.git', 'ssh', 'gogs/conf', 'gogs/log', 'gogs/data']:
        (data / folder).mkdir(parents=True)
    cmd = ['docker', 'run', '--rm', '--network', 'none', '--entrypoint', 'bash',
           '-e', 'BACKUP_KEEP=2', '-e', 'LOG_MAX_MB=1', '-e', 'LOG_KEEP=1',
           '-v', f'{data}:/data:ro', '-v', f'{dest}:/gogs-backups']
    for script in ['maintenance.sh', 'backup-gogs.sh']:
        cmd += ['-v', f'{root}/scripts/{script}:/{script}:ro']
    cmd += [image, '/maintenance.sh', 'backup-gogs']
    subprocess.run(cmd + ['scheduled'], check=True)
    assert not list(dest.iterdir())
    for name in ['git/example.git/HEAD', 'ssh/host_key', 'gogs/data/avatar', 'gogs/log/test.log']:
        (data / name).write_text('test')
    conf = data / 'gogs/conf/app.ini'
    conf.write_text('[database]\nTYPE = sqlite3\nPATH = /data/gogs/gogs.db\n')
    db = data / 'gogs/gogs.db'
    conn = sqlite3.connect(db)
    conn.execute('PRAGMA journal_mode=WAL')
    conn.execute('CREATE TABLE test (value INTEGER)')
    for i in range(3):
        conn.execute('INSERT INTO test VALUES (?)', (i,))
        conn.commit()
        assert Path(str(db) + '-wal').stat().st_size
        subprocess.run(cmd, check=True)
    conn.close()
    archives = sorted(dest.glob('*.tar.gz'))
    assert len(archives) == 2
    with tarfile.open(archives[-1]) as archive:
        names = [n.removeprefix('./') for n in archive.getnames()]
        assert names.count('gogs/gogs.db') == 1
        assert not any(n.endswith(('-wal', '-shm', '-journal', '.log')) for n in names)
        for name in ['git/example.git/HEAD', 'ssh/host_key', 'gogs/data/avatar', 'gogs/conf/app.ini']:
            assert archive.extractfile('./' + name).read() == (data / name).read_bytes()
        restored = base / 'restore.db'
        restored.write_bytes(archive.extractfile('gogs/gogs.db').read())
    with sqlite3.connect(restored) as check:
        assert check.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        assert check.execute('SELECT value FROM test ORDER BY value').fetchall() == [(0,), (1,), (2,)]
    before = {p: p.read_bytes() for p in archives}
    db.write_bytes(b'not a database')
    result = subprocess.run(cmd, capture_output=True)
    assert result.returncode != 0
    assert {p: p.read_bytes() for p in dest.iterdir()} == before
    print('Gogs: snapshot, restore, retention and failure checks OK')
