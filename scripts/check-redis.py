"""Check Redis authentication, read/write and expiration from each PHP runtime."""
import subprocess
import sys
import uuid

password = subprocess.run(
    ["docker", "compose", "exec", "-T", "redis", "printenv", "REDIS_PASSWORD"],
    check=True, capture_output=True, text=True,
).stdout.removesuffix("\n")

for service in (sys.argv[1:] or ["php56", "php74", "php86"]):
    key = "environment-check:" + uuid.uuid4().hex
    php = r'''
$redis = new Redis();
if (!$redis->connect('redis', 6379, 3)) { throw new Exception('Connection failed'); }
$redis->setOption(Redis::OPT_READ_TIMEOUT, 3);
$denied = false;
try { $denied = ($redis->ping() === false); }
catch (Exception $e) { $denied = strpos($e->getMessage(), 'NOAUTH') !== false; }
if (!$denied) { throw new Exception('Unauthenticated access allowed'); }
if (!$redis->auth(stream_get_contents(STDIN))) { throw new Exception('Authentication failed'); }
$key = '%s';
try {
    if (!$redis->setex($key, 2, 'ok') || $redis->get($key) !== 'ok') {
        throw new Exception('Read/write failed');
    }
    if ($redis->ttl($key) < 1) { throw new Exception('TTL failed'); }
    sleep(3);
    if ($redis->exists($key)) { throw new Exception('Expiration failed'); }
} finally {
    $redis->del($key);
    $redis->close();
}
echo PHP_VERSION.' Redis authentication/read/write/expiration OK'.PHP_EOL;
''' % key
    subprocess.run(
        ["docker", "compose", "exec", "-T", service, "php", "-r", php],
        input=password, text=True, check=True,
    )
