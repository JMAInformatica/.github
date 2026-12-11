<?php

declare(strict_types=1);

require __DIR__ . '/src/soma.php';

if (soma(2, 3) !== 5) {
    fwrite(STDERR, "soma falhou\n");
    exit(1);
}
if (!extension_loaded('pdo_mysql')) {
    fwrite(STDERR, "pdo_mysql não instalada\n");
    exit(1);
}
echo "ok\n";
