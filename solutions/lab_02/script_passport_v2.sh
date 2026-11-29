#!/bin/bash
# Практическая работа №2. Часть 4.
# Расширенный скрипт инвентаризации системы, оборудования и ядра
set -euo pipefail

# 0. Проверка наличия необходимых утилит перед сбором данных
REQUIRED_TOOLS=(uname lscpu lspci dmidecode grep sed find date hostname whoami who pwd ls)
missing_tools=0
for tool in "${REQUIRED_TOOLS[@]}"; do
    if ! which "$tool" >/dev/null 2>&1; then
        echo "Ошибка: необходимая утилита '$tool' не найдена в системе." >&2
        missing_tools=1
    fi
done

if [ "$missing_tools" -ne 0 ]; then
    echo "Установите недостающие пакеты (pciutils, dmidecode, util-linux) и повторите запуск." >&2
    exit 1
fi

if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "Предупреждение: скрипт запущен без привилегий root (sudo)." >&2
    echo "Для чтения таблиц SMBIOS/DMI (dmidecode) рекомендуется запуск через: sudo $0" >&2
fi

mkdir -p PASSPORT/log PASSPORT/tmp

# ==============================================================================
# ЭТАП 1. Сбор сырых данных во временные файлы (PASSPORT/tmp/*.tmp)
# ==============================================================================

# Базовые данные из Практической работы №1
date > PASSPORT/tmp/date.tmp
hostname > PASSPORT/tmp/hostname.tmp
whoami > PASSPORT/tmp/whoami.tmp
who > PASSPORT/tmp/who.tmp
pwd > PASSPORT/tmp/pwd.tmp
ls -la > PASSPORT/tmp/ls.tmp

# Данные о ядре и операционной системе
uname -s -r -m -p -i > PASSPORT/tmp/uname.tmp
cat /etc/os-release > PASSPORT/tmp/os_release.tmp

# Данные о процессоре и памяти
LC_ALL=C lscpu > PASSPORT/tmp/lscpu.tmp
cat /proc/cpuinfo > PASSPORT/tmp/cpuinfo.tmp
cat /proc/meminfo > PASSPORT/tmp/meminfo.tmp

# Данные о материнской плате и BIOS (требуют прав root/sudo для доступа к таблицам DMI)
if [ "${EUID:-$(id -u)}" -eq 0 ]; then
    LC_ALL=C dmidecode -t baseboard > PASSPORT/tmp/dmi_board.tmp 2>/dev/null || true
    LC_ALL=C dmidecode -t bios > PASSPORT/tmp/dmi_bios.tmp 2>/dev/null || true
else
    sudo -n LC_ALL=C dmidecode -t baseboard > PASSPORT/tmp/dmi_board.tmp 2>/dev/null || true
    sudo -n LC_ALL=C dmidecode -t bios > PASSPORT/tmp/dmi_bios.tmp 2>/dev/null || true
fi

# Перечень всех устройств на шине PCI
LC_ALL=C lspci > PASSPORT/tmp/lspci.tmp

# ==============================================================================
# ЭТАП 2. Обработка сырых данных через grep и sed и сборка итогового отчёта
# ==============================================================================

REPORT_FILE="PASSPORT/inventory.txt"

os_pretty=$(grep '^PRETTY_NAME=' PASSPORT/tmp/os_release.tmp | sed 's/^PRETTY_NAME=//; s/"//g')
cpu_model=$(grep '^Model name:' PASSPORT/tmp/lscpu.tmp | sed 's/^Model name:[[:space:]]*//')
cpu_freq=$(grep -E '^CPU (max )?MHz:' PASSPORT/tmp/lscpu.tmp | head -n 1 | sed -E 's/^CPU (max )?MHz:[[:space:]]*//')
if [ -z "$cpu_freq" ]; then
    cpu_freq=$(grep -m 1 '^cpu MHz' PASSPORT/tmp/cpuinfo.tmp | sed 's/^cpu MHz[[:space:]]*:[[:space:]]*//')
fi
cpu_cores=$(grep '^CPU(s):' PASSPORT/tmp/lscpu.tmp | sed 's/^CPU(s):[[:space:]]*//')
cpu_caches=$(grep 'cache:' PASSPORT/tmp/lscpu.tmp | sed 's/^[[:space:]]*/  /')
mem_total=$(grep '^MemTotal:' PASSPORT/tmp/meminfo.tmp | sed 's/^MemTotal:[[:space:]]*//')

board_vendor=$(grep 'Manufacturer:' PASSPORT/tmp/dmi_board.tmp | head -n 1 | sed 's/^[[:space:]]*Manufacturer:[[:space:]]*//')
board_name=$(grep 'Product Name:' PASSPORT/tmp/dmi_board.tmp | head -n 1 | sed 's/^[[:space:]]*Product Name:[[:space:]]*//')
bios_version=$(grep 'Version:' PASSPORT/tmp/dmi_bios.tmp | head -n 1 | sed 's/^[[:space:]]*Version:[[:space:]]*//')
bios_date=$(grep 'Release Date:' PASSPORT/tmp/dmi_bios.tmp | head -n 1 | sed 's/^[[:space:]]*Release Date:[[:space:]]*//')

{
    echo "================================================================="
    echo "         ПАСПОРТ И ИНВЕНТАРИЗАЦИЯ ОБОРУДОВАНИЯ СИСТЕМЫ           "
    echo "================================================================="
    echo ""
    echo "=== 1. Информация о хосте ==="
    echo "Дата формирования отчёта: $(cat PASSPORT/tmp/date.tmp)"
    echo "Имя сетевого узла:        $(cat PASSPORT/tmp/hostname.tmp)"
    echo ""
    echo "=== 2. Информация о пользователе ==="
    echo "Текущий пользователь:     $(cat PASSPORT/tmp/whoami.tmp)"
    echo "Активные сессии в системе:"
    cat PASSPORT/tmp/who.tmp
    echo ""
    echo "=== 3. Ядро и операционная система ==="
    echo "Название, версия ядра и разрядность: $(cat PASSPORT/tmp/uname.tmp)"
    echo "Версия операционной системы:         ${os_pretty:-Не определена}"
    echo ""
    echo "=== 4. Центральный процессор (CPU) ==="
    echo "Модель процессора:         ${cpu_model:-Не определена}"
    echo "Частота процессора (МГц):  ${cpu_freq:-Не определена}"
    echo "Количество логических ядер: ${cpu_cores:-Не определено}"
    echo "Размеры кэша процессора всех уровней:"
    if [ -n "$cpu_caches" ]; then
        echo "$cpu_caches"
    else
        echo "  Нет данных о кэше"
    fi
    echo ""
    echo "=== 5. Оперативная память (RAM) ==="
    echo "Объём физической памяти:   ${mem_total:-Не определён}"
    echo ""
    echo "=== 6. Материнская плата и BIOS (SMBIOS/DMI) ==="
    echo "Модель материнской платы:  ${board_vendor:-Требуются права root} ${board_name:-}"
    echo "Версия BIOS:               ${bios_version:-Требуются права root}"
    echo "Дата выпуска BIOS:         ${bios_date:-Требуются права root}"
    echo ""
    echo "=== 7. Перечень устройств на шине PCI ==="
    cat PASSPORT/tmp/lspci.tmp
    echo ""
    echo "=== 8. Информация о текущем каталоге и файлах ==="
    echo "Рабочая директория: $(cat PASSPORT/tmp/pwd.tmp)"
    echo "Содержимое директории:"
    cat PASSPORT/tmp/ls.tmp
} > "$REPORT_FILE"

# ==============================================================================
# ЭТАП 3. Логирование запуска и очистка временных файлов
# ==============================================================================

echo "Скрипт инвентаризации был запущен: $(date '+%Y-%m-%d %H:%M:%S') (пользователь: $(whoami))" >> PASSPORT/log/report.log

find PASSPORT/tmp -type f -name "*.tmp" -delete
