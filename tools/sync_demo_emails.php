<?php
// Development-only: keep ignored demo login emails aligned after Google linking.
// Uses stable account IDs once seeded. Never resolves an account by display name.
$mobile = dirname(__DIR__);
$admin = getenv('KHIDMA_ADMIN_PATH') ?: dirname($mobile).'/admin';
$path = $mobile.'/dart_defines.json';
if (!is_file($admin.'/vendor/autoload.php') || !is_file($path)) {
    fwrite(STDERR, "Local admin connection and dart_defines.json are required.\n"); exit(1);
}
require $admin.'/vendor/autoload.php';
$app = require $admin.'/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
try {
    $config = json_decode(file_get_contents($path), true, 512, JSON_THROW_ON_ERROR);
    if (!filter_var($config['KHIDMA_DEMO_BUILD'] ?? false, FILTER_VALIDATE_BOOLEAN) || !filter_var($config['KHIDMA_QUICK_LOGIN_ENABLED'] ?? false, FILTER_VALIDATE_BOOLEAN)) {
        throw new RuntimeException('Quick login must be enabled in this local demo build.');
    }
    $labels = ['KHIDMA_DRIVER1'=>'Amin','KHIDMA_USER1'=>'Akif','KHIDMA_USER2'=>'Arep','KHIDMA_USER3'=>'Nini','KHIDMA_USER4'=>'Ain','KHIDMA_USER5'=>'Arin'];
    $changed = 0;
    foreach ($labels as $prefix=>$label) {
        $id = $config[$prefix.'_USER_ID'] ?? null;
        $db = Illuminate\Support\Facades\DB::class;
        $user = $id
            ? $db::selectOne('select id,email from auth.users where id=?', [$id])
            : $db::selectOne('select id,email from auth.users where lower(email)=lower(?)', [$config[$prefix.'_EMAIL'] ?? '']);
        if (!$user || !$user->email) throw new RuntimeException('Cannot resolve demo account '.$label.'. Seed its stable user ID locally.');
        if (($config[$prefix.'_EMAIL'] ?? '') !== $user->email) $changed++;
        $config[$prefix.'_USER_ID'] = $user->id;
        $config[$prefix.'_EMAIL'] = $user->email;
    }
    $temporary = tempnam(dirname($path), '.demo-emails-');
    chmod($temporary, 0600);
    file_put_contents($temporary, json_encode($config, JSON_PRETTY_PRINT|JSON_UNESCAPED_SLASHES).PHP_EOL);
    rename($temporary, $path);
    echo "Demo emails synchronized: $changed updated. Passwords unchanged.\n";
} catch (Throwable $error) {
    fwrite(STDERR, $error instanceof RuntimeException && !($error instanceof Illuminate\Database\QueryException)
        ? $error->getMessage()."\n" : "Could not synchronize local demo emails.\n"); exit(1);
}
