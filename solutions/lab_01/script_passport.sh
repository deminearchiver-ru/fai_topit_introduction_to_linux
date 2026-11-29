#!/bin/bash
set -euo pipefail

mkdir -p PASSPORT/log PASSPORT/tmp

# Дата и сетевое имя
date > PASSPORT/tmp/date.tmp
hostname > PASSPORT/tmp/hostname.tmp

# Кто я
whoami > PASSPORT/tmp/whoami.tmp
who > PASSPORT/tmp/who.tmp

# Текущая директория
pwd > PASSPORT/tmp/pwd.tmp
ls -la > PASSPORT/tmp/ls.tmp

REPORT_FILE="PASSPORT/passport.txt"

{
    echo "=== Информация о хосте ==="
    echo "Дата формирования отчёта: $(cat PASSPORT/tmp/date.tmp)"
    echo "Имя сетевого узла: $(cat PASSPORT/tmp/hostname.tmp)"
    echo "=== Информация о пользователе ==="
    echo "Текущий пользователь: $(cat PASSPORT/tmp/whoami.tmp)"
    echo "Активные сессии в системе:"
    cat PASSPORT/tmp/who.tmp
    echo "=== Информация о текущем каталоге и файлах ==="
    echo "Рабочая директория: $(cat PASSPORT/tmp/pwd.tmp)"
    echo "Содержимое директории:"
    cat PASSPORT/tmp/ls.tmp
} > "$REPORT_FILE"

# Дозапись времени запуска в лог
echo "Скрипт был запущен: $(date)" >> PASSPORT/log/report.log

# Удаление временных файлов
find PASSPORT -type f -name "*.tmp" -delete
