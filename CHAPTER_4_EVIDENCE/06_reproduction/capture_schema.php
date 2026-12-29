<?php
// Schema metadata only. No application rows, Auth users or secrets are exported.
require '/Users/macbook/Developer/admin/vendor/autoload.php';
$app = require '/Users/macbook/Developer/admin/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
$connection = $app->make('db')->connection();
$config = $connection->getConfig();
if ($config['driver'] !== 'pgsql') {
    throw new RuntimeException('Expected the existing PostgreSQL connection.');
}
$root = dirname(__DIR__);
$storageOnly = in_array('--storage', $argv, true);
$prefix = $storageOnly ? 'storage_' : '';
$pdo = $connection->getPdo();
$pdo->exec('BEGIN READ ONLY');
try {
    $queries = [
        'server' => "select current_setting('server_version') version, current_setting('transaction_read_only') read_only",
        'tables' => "select n.nspname schema_name,c.relname table_name,c.relrowsecurity rls_enabled,c.relforcerowsecurity rls_forced from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname in ('public','khidma_private') and c.relkind in ('r','p') order by 1,2",
        'columns' => "select table_schema,table_name,column_name,data_type,is_nullable,column_default from information_schema.columns where table_schema in ('public','khidma_private') order by table_schema,table_name,ordinal_position",
        'foreign_keys' => "select n.nspname schema_name,c.relname table_name,k.conname,pg_get_constraintdef(k.oid) definition from pg_constraint k join pg_class c on c.oid=k.conrelid join pg_namespace n on n.oid=c.relnamespace where k.contype='f' and n.nspname in ('public','khidma_private') order by 1,2,3",
        'policies' => "select schemaname,tablename,policyname,permissive,roles,cmd,qual,with_check from pg_policies where schemaname in ('public','khidma_private') order by 1,2,3",
        'functions' => "select n.nspname schema_name,p.proname function_name,pg_get_function_identity_arguments(p.oid) arguments,p.prosecdef security_definer,p.proconfig configuration from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in ('public','khidma_private') order by 1,2,3",
        'role_metadata' => "select rolname,rolinherit,rolbypassrls from pg_roles where rolname not like 'pg_%' order by rolname",
        'auth_helpers' => "select p.proname,pg_get_functiondef(p.oid) definition from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='auth' and p.proname in ('uid','role','jwt') order by p.proname",
        'auth_triggers' => "select t.tgname,pg_get_triggerdef(t.oid) definition from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='auth' and c.relname='users' and not t.tgisinternal order by t.tgname",
    ];
    $metadata = ['captured_utc' => gmdate('c'), 'scope' => 'Read-only catalog metadata; zero application-data rows'];
    foreach ($queries as $name => $sql) {
        if ($storageOnly) {
            $sql = str_replace("'public','khidma_private'", "'storage'", $sql);
        }
        $metadata[$name] = $pdo->query($sql)->fetchAll(PDO::FETCH_ASSOC);
    }
    file_put_contents($root.'/01_environment/'.$prefix.'database_catalog.json', json_encode($metadata, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES));
} finally {
    $pdo->rollBack();
}
$schemas = $storageOnly ? ['--schema=storage'] : ['--schema=public', '--schema=khidma_private'];
$command = array_merge(['/opt/homebrew/opt/postgresql@17/bin/pg_dump', '--schema-only', '--no-owner'], $schemas,
    ['--host='.$config['host'], '--port='.($config['port'] ?? 5432),
    '--username='.$config['username'], '--dbname='.$config['database'], '--file='.$root.'/01_environment/'.$prefix.'supabase_schema.sql']);
$environment = getenv();
$environment['PGPASSWORD'] = $config['password'];
$environment['PGSSLMODE'] = $config['sslmode'] ?? 'require';
$environment['PGOPTIONS'] = '-c default_transaction_read_only=on';
$process = proc_open($command, [0 => ['pipe','r'],1 => ['pipe','w'],2 => ['pipe','w']], $pipes, null, $environment);
fclose($pipes[0]);
stream_get_contents($pipes[1]);
$errors = stream_get_contents($pipes[2]);
fclose($pipes[1]);
fclose($pipes[2]);
$exit = proc_close($process);
// The driver never logs its connection configuration or password.
file_put_contents($root.'/01_environment/'.$prefix.'schema_capture_status.json', json_encode([
    'captured_utc' => gmdate('c'), 'exit_code' => $exit, 'read_only' => true,
    'application_rows_exported' => 0, 'stderr_present' => trim($errors) !== '',
    'tables' => count($metadata['tables']), 'foreign_keys' => count($metadata['foreign_keys']),
    'policies' => count($metadata['policies']),
], JSON_PRETTY_PRINT));
echo json_encode(['schema_export_exit' => $exit, 'tables' => count($metadata['tables']), 'policies' => count($metadata['policies']), 'read_only' => true]), PHP_EOL;
exit($exit);
