#!/bin/bash
# Gera o config encriptado do plugin proxy-auth no SnappyMail.
# Executar se o container webmail for recriado com volume zerado.
# Usage: bash configure-proxyauth-plugin.sh

set -e

MASTER_USER="${1:-snappymaster}"
MASTER_PASS="${2:?Informe a senha do master user como 2o argumento (nao versionar)}"
HEADER_NAME="${3:-Remote-Email}"
MASTER_SEP="${4:-*}"

echo "Configurando plugin proxy-auth no container webmail..."

docker exec -u www-data webmail php -r "
namespace RainLoop {
    class Config { public function Get(\$s, \$k, \$d = null) { return \$d; } }
    class Api { public static function Config(): \RainLoop\Config { return new \RainLoop\Config(); } }
}
namespace {
define('APP_VERSION', '2.38.2');
define('APP_INDEX_ROOT_PATH', '/snappymail/');
define('APP_DATA_FOLDER_PATH', '/var/lib/snappymail/');
define('APP_PRIVATE_DATA_NAME', '_default_');
\\\$sSalt = is_file(APP_DATA_FOLDER_PATH.'SALT.php') ? trim(file_get_contents(APP_DATA_FOLDER_PATH.'SALT.php')) : '';
define('APP_SALT', md5(\\\$sSalt.APP_PRIVATE_DATA_NAME.\\\$sSalt));
require APP_INDEX_ROOT_PATH.'snappymail/v/'.APP_VERSION.'/app/libraries/snappymail/crypt.php';
function enc(\\\$val) { return \SnappyMail\Crypt::EncryptToJSON(\\\$val, APP_SALT); }
\\\$config = [
    'plugin' => [
        'master_separator' => enc('${MASTER_SEP}'),
        'master_user'      => enc('${MASTER_USER}'),
        'master_password'  => enc('${MASTER_PASS}'),
        'header_name'      => enc('${HEADER_NAME}'),
        'check_proxy'      => false,
        'proxy_ip'         => enc('172.16.0.0/12'),
        'auto_login'       => true,
    ]
];
\\\$json = json_encode(\\\$config, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES);
\\\$configFile = APP_DATA_FOLDER_PATH . '_data_/' . APP_PRIVATE_DATA_NAME . '/configs/plugin-proxy-auth.json';
file_put_contents(\\\$configFile, \\\$json);
chmod(\\\$configFile, 0640);
echo 'Plugin configurado: ' . \\\$configFile . PHP_EOL;
}
" 2>&1

# Garantir que o plugin está instalado
docker exec webmail ls /var/lib/snappymail/_data_/_default_/plugins/proxy-auth/index.php 2>/dev/null || {
    echo "Plugin não encontrado, copiando..."
    docker cp "$(dirname "$0")/../static/snappymail/proxy-auth" \
      webmail:/var/lib/snappymail/_data_/_default_/plugins/
    docker exec webmail chown -R www-data:www-data /var/lib/snappymail/_data_/_default_/plugins/proxy-auth
}

# Garantir que plugins estão habilitados no application.ini
docker exec webmail bash -c "
  sed -i '/^\[plugins\]/,/^\[/{
    s/^enable = Off/enable = On/
    s/^enabled_list = .*/enabled_list = \"proxy-auth\"/
  }' /var/lib/snappymail/_data_/_default_/configs/application.ini
"

# Limpar cache
docker exec webmail rm -rf /var/lib/snappymail/_data_/_default_/cache/* 2>/dev/null || true

echo "✅ Pronto! Teste com: curl -s https://mail.lohn.in/?ProxyAuth -H 'Remote-Email: hi@lumen.pink'"
