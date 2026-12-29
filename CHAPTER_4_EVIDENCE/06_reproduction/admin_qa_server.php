<?php
// Local-only launcher; application controllers/views are unchanged.
$private = '/private/tmp/khidma-chapter4';
$config = json_decode(file_get_contents($private.'/admin_config.json'), true, flags: JSON_THROW_ON_ERROR);
foreach ($config['environment'] as $name => $value) {
    putenv($name.'='.$value);
    $_ENV[$name] = $value;
    $_SERVER[$name] = $value;
}
$path = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
$file = '/Users/macbook/Developer/admin/public'.$path;
if ($path !== '/' && is_file($file)) { return false; }
require '/Users/macbook/Developer/admin/public/index.php';
