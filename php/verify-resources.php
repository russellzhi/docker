<?php
// Keep compatible with both PHP runtimes. Verify all inputs before installing.
$root = $argv[1];
$lock = json_decode(file_get_contents($argv[2]), true);
$runtime = 'php' . PHP_MAJOR_VERSION . PHP_MINOR_VERSION;
if (!isset($lock['runtimes'][$runtime])) {
    fwrite(STDERR, "Missing resource lock for $runtime\n");
    exit(1);
}
$expected = $lock['runtimes'][$runtime];
if (PHP_VERSION !== $expected['php_version']) {
    fwrite(STDERR, "PHP base version does not match resource lock\n");
    exit(1);
}
if (trim(shell_exec('dpkg --print-architecture')) !== $expected['architecture'] ||
    hash('sha256', shell_exec('dpkg-query -W')) !== $expected['base_packages_sha256']) {
    fwrite(STDERR, "Base system differs from the archived dependency set\n");
    exit(1);
}
foreach ($expected['files'] as $relative => $metadata) {
    $path = $root . '/' . $relative;
    if (!is_file($path) || filesize($path) !== $metadata['size'] ||
        hash_file('sha256', $path) !== $metadata['sha256']) {
        fwrite(STDERR, "Missing or damaged offline resource: $relative\n");
        exit(1);
    }
}
// Reject unrecorded archives, including packages left over from another release.
foreach (array('debs/*.deb', 'extensions/*.tgz') as $pattern) {
    foreach (glob($root . '/' . $pattern) as $path) {
        $relative = substr($path, strlen($root) + 1);
        if (!isset($expected['files'][$relative])) {
            fwrite(STDERR, "Unrecorded offline resource: $relative\n");
            exit(1);
        }
    }
}
echo "$runtime offline resources verified\n";
