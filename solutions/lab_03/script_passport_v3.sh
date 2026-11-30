#!/bin/bash
# Практическая работа №3. Часть 6.
# Расширенный скрипт инвентаризации системы и аудита безопасности (формат отчёта v3).
set -euo pipefail

DEFAULT_REPORT_FILE="PASSPORT/inventory.txt"
REPORT_FILE="$DEFAULT_REPORT_FILE"
TMP_DIR="PASSPORT/tmp"
LOG_DIR="PASSPORT/log"
LOG_FILE="${LOG_DIR}/report.log"

USE_SUDO=0
PRIV_MODE="не определён"
HAS_LASTLOG2=1

usage() {
    cat <<EOF
Использование: $0 [ОПЦИИ] [ФАЙЛ_ОТЧЁТА]

Собирает системную информацию и аудит безопасности (формат v3).
Для работы требуются права root или членство в группе sudo с рабочим sudo.

Аргументы:
  ФАЙЛ_ОТЧЁТА    Путь к итоговому файлу отчёта (по умолчанию: ${DEFAULT_REPORT_FILE})

Опции:
  -h, --help     Показать эту справку и выйти
EOF
}

die() {
    local message="$1"
    local exit_code="${2:-1}"
    echo "Ошибка: ${message}" >&2
    exit "$exit_code"
}

cleanup() {
    if [ -d "$TMP_DIR" ]; then
        find "$TMP_DIR" -type f -name "*.tmp" -delete 2>/dev/null || true
    fi
}

on_interrupt() {
    echo "" >&2
    echo "Прерывание выполнения скрипта: очистка временных файлов..." >&2
    cleanup
    exit 130
}

check_privileges() {
    if [ "${EUID:-$(id -u)}" -eq 0 ]; then
        USE_SUDO=0
        PRIV_MODE="root"
        return 0
    fi

    if ! command -v sudo >/dev/null 2>&1; then
        die "скрипт должен запускаться от root (утилита sudo не найдена)."
    fi

    if ! id -nG | tr ' ' '\n' | grep -qx 'sudo'; then
        die "недостаточно прав: пользователь '$(whoami)' не является root и не состоит в группе sudo."
    fi

    if ! sudo -n true 2>/dev/null; then
        if ! sudo -v; then
            die "не удалось подтвердить права sudo для пользователя '$(whoami)'."
        fi
    fi

    USE_SUDO=1
    PRIV_MODE="sudo (пользователь: $(whoami))"
}

run_priv() {
    if [ "$USE_SUDO" -eq 1 ]; then
        sudo "$@"
    else
        "$@"
    fi
}

check_tool() {
    local tool="$1"
    local package="$2"
    local mode="${3:-required}"

    if command -v "$tool" >/dev/null 2>&1; then
        return 0
    fi

    if [ "$mode" = "optional" ]; then
        echo "Предупреждение: утилита '${tool}' не найдена (установите пакет '${package}'). Будет выведено «нет данных»." >&2
        return 1
    fi

    echo "Ошибка: необходимая утилита '${tool}' не найдена (установите пакет '${package}')." >&2
    return 1
}

write_section() {
    local title="$1"
    {
        echo "=== ${title} ==="
        cat
        echo ""
    } >> "$REPORT_FILE"
}

log_run() {
    echo "Скрипт инвентаризации (v3) был запущен: $(date '+%Y-%m-%d %H:%M:%S') (пользователь: $(whoami), режим: ${PRIV_MODE}, отчёт: ${REPORT_FILE})" >> "$LOG_FILE"
}

# ------------------------------------------------------------------------------
# Этап 0. Разбор аргументов, проверка прав и зависимостей
# ------------------------------------------------------------------------------

if [ "$#" -gt 0 ]; then
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "Ошибка: неизвестная опция '$1'." >&2
            usage >&2
            exit 1
            ;;
        *)
            if [ "$#" -gt 1 ]; then
                echo "Ошибка: передано слишком много параметров." >&2
                usage >&2
                exit 1
            fi
            if [ -z "$1" ]; then
                die "имя файла отчёта не может быть пустым."
            fi
            REPORT_FILE="$1"
            ;;
    esac
fi

export PATH="${PATH}:/usr/local/sbin:/usr/sbin:/sbin"

trap cleanup EXIT
trap on_interrupt INT TERM

check_privileges

missing_tools=0
check_tool uname coreutils required || missing_tools=1
check_tool lscpu util-linux required || missing_tools=1
check_tool lspci pciutils required || missing_tools=1
check_tool dmidecode dmidecode required || missing_tools=1
check_tool grep grep required || missing_tools=1
check_tool sed sed required || missing_tools=1
check_tool awk "mawk или gawk" required || missing_tools=1
check_tool find findutils required || missing_tools=1
check_tool date coreutils required || missing_tools=1
check_tool hostname hostname required || missing_tools=1
check_tool whoami coreutils required || missing_tools=1
check_tool who coreutils required || missing_tools=1
check_tool pwd coreutils required || missing_tools=1
check_tool ls coreutils required || missing_tools=1
check_tool getent libc-bin required || missing_tools=1
check_tool id coreutils required || missing_tools=1
check_tool chage passwd required || missing_tools=1
check_tool sshd openssh-server required || missing_tools=1
check_tool ps procps required || missing_tools=1

if ! check_tool lastlog2 lastlog2 optional; then
    HAS_LASTLOG2=0
fi

if [ "$missing_tools" -ne 0 ]; then
    die "установите недостающие пакеты и повторите запуск."
fi

mkdir -p "$LOG_DIR" "$TMP_DIR" "$(dirname "$REPORT_FILE")"
[ -w "$TMP_DIR" ] || die "каталог '${TMP_DIR}' недоступен для записи пользователю '$(whoami)'."
[ -w "$LOG_DIR" ] || die "каталог '${LOG_DIR}' недоступен для записи пользователю '$(whoami)'."

# ==============================================================================
# ЭТАП 1. Сбор сырых данных во временные файлы (PASSPORT/tmp/*.tmp)
# ==============================================================================

# Базовые данные из Практических работ №1 и №2
date > "$TMP_DIR/date.tmp"
hostname > "$TMP_DIR/hostname.tmp"
whoami > "$TMP_DIR/whoami.tmp"
who > "$TMP_DIR/who.tmp" || true
pwd > "$TMP_DIR/pwd.tmp"
ls -la > "$TMP_DIR/ls.tmp"

# Данные о ядре и операционной системе
uname -s -r -m -p -i > "$TMP_DIR/uname.tmp"
cat /etc/os-release > "$TMP_DIR/os_release.tmp"

# Данные о процессоре и памяти
LC_ALL=C lscpu > "$TMP_DIR/lscpu.tmp"
cat /proc/cpuinfo > "$TMP_DIR/cpuinfo.tmp"
cat /proc/meminfo > "$TMP_DIR/meminfo.tmp"

# Данные о материнской плате и BIOS (требуют прав root/sudo)
run_priv env LC_ALL=C dmidecode -t baseboard > "$TMP_DIR/dmi_board.tmp" 2>/dev/null || true
run_priv env LC_ALL=C dmidecode -t bios > "$TMP_DIR/dmi_bios.tmp" 2>/dev/null || true

# Перечень устройств на шине PCI
LC_ALL=C lspci > "$TMP_DIR/lspci.tmp"

# Новые данные для аудита безопасности (Практическая работа №3)
getent passwd > "$TMP_DIR/passwd.tmp"
awk -F: '$3 == 0 || ($3 >= 1000 && $3 < 65534) {print $1 ":" $3}' "$TMP_DIR/passwd.tmp" > "$TMP_DIR/target_users.tmp"

while IFS=: read -r target_user target_uid; do
    [ -z "$target_user" ] && continue
    id -nG "$target_user" > "$TMP_DIR/user_${target_user}_groups.tmp" 2>/dev/null || true
    run_priv env LC_ALL=C chage -l "$target_user" > "$TMP_DIR/user_${target_user}_chage.tmp" 2>/dev/null || true
    if [ "$HAS_LASTLOG2" -eq 1 ]; then
        LC_ALL=C lastlog2 -u "$target_user" > "$TMP_DIR/user_${target_user}_lastlog2.tmp" 2>/dev/null || true
    fi
done < "$TMP_DIR/target_users.tmp"

SSHD_BIN=$(command -v sshd)
run_priv "$SSHD_BIN" -T > "$TMP_DIR/sshd_t.tmp" 2>/dev/null || true
{
    for cfg in /etc/ssh/sshd_config.d/*.conf; do
        [ -f "$cfg" ] && grep -HnEv '^[[:space:]]*(#|$)' "$cfg" || true
    done
    if [ -f /etc/ssh/sshd_config ]; then
        grep -HnEv '^[[:space:]]*(#|$)' /etc/ssh/sshd_config || true
    fi
} > "$TMP_DIR/sshd_cfg.tmp"

ps -eo pid,ppid,user,%mem,cmd --sort=-%mem | head -n 6 > "$TMP_DIR/top_procs.tmp"

run_priv awk -F: '$2 == "" {print $1}' /etc/shadow > "$TMP_DIR/empty_pass.tmp"
awk -F: '$3 == 0 && $1 != "root" {print $1}' "$TMP_DIR/passwd.tmp" > "$TMP_DIR/extra_uid0.tmp"

find /usr/bin /usr/sbin -type f -perm -4000 2>/dev/null | sort > "$TMP_DIR/suid_paths.tmp"
if [ -s "$TMP_DIR/suid_paths.tmp" ]; then
    xargs -r ls -l < "$TMP_DIR/suid_paths.tmp" > "$TMP_DIR/suid_files.tmp"
else
    echo "Файлы с битом suid в /usr/bin и /usr/sbin не обнаружены." > "$TMP_DIR/suid_files.tmp"
fi

# ==============================================================================
# ЭТАП 2. Обработка сырых данных и сборка итогового отчёта (формат v3)
# ==============================================================================

os_pretty=$(grep '^PRETTY_NAME=' "$TMP_DIR/os_release.tmp" | sed 's/^PRETTY_NAME=//; s/"//g')
cpu_model=$(grep '^Model name:' "$TMP_DIR/lscpu.tmp" | sed 's/^Model name:[[:space:]]*//' || true)
cpu_freq=$(grep -E '^CPU (max )?MHz:' "$TMP_DIR/lscpu.tmp" | head -n 1 | sed -E 's/^CPU (max )?MHz:[[:space:]]*//' || true)
if [ -z "$cpu_freq" ]; then
    cpu_freq=$(grep -m 1 '^cpu MHz' "$TMP_DIR/cpuinfo.tmp" | sed 's/^cpu MHz[[:space:]]*:[[:space:]]*//' || true)
fi
cpu_cores=$(grep '^CPU(s):' "$TMP_DIR/lscpu.tmp" | sed 's/^CPU(s):[[:space:]]*//' || true)
cpu_caches=$(grep 'cache:' "$TMP_DIR/lscpu.tmp" | sed 's/^[[:space:]]*/  /' || true)
mem_total=$(grep '^MemTotal:' "$TMP_DIR/meminfo.tmp" | sed 's/^MemTotal:[[:space:]]*//' || true)

board_vendor=$(grep 'Manufacturer:' "$TMP_DIR/dmi_board.tmp" | head -n 1 | sed 's/^[[:space:]]*Manufacturer:[[:space:]]*//' || true)
board_name=$(grep 'Product Name:' "$TMP_DIR/dmi_board.tmp" | head -n 1 | sed 's/^[[:space:]]*Product Name:[[:space:]]*//' || true)
bios_version=$(grep 'Version:' "$TMP_DIR/dmi_bios.tmp" | head -n 1 | sed 's/^[[:space:]]*Version:[[:space:]]*//' || true)
bios_date=$(grep 'Release Date:' "$TMP_DIR/dmi_bios.tmp" | head -n 1 | sed 's/^[[:space:]]*Release Date:[[:space:]]*//' || true)

{
    echo "================================================================="
    echo "     ПАСПОРТ, ИНВЕНТАРИЗАЦИЯ И АУДИТ БЕЗОПАСНОСТИ СИСТЕМЫ (v3)   "
    echo "================================================================="
    echo "Примечание: для сбора защищённых данных (/etc/shadow, chage -l,"
    echo "sshd -T, dmidecode) скрипт требует запуска под root или с sudo."
    echo "Текущий режим запуска: ${PRIV_MODE}"
    echo ""
} > "$REPORT_FILE"

write_section "1. Информация о хосте" <<EOF
Дата формирования отчёта: $(cat "$TMP_DIR/date.tmp")
Имя сетевого узла:        $(cat "$TMP_DIR/hostname.tmp")
EOF

write_section "2. Информация о пользователе" <<EOF
Текущий пользователь:     $(cat "$TMP_DIR/whoami.tmp")
Активные сессии в системе:
$(cat "$TMP_DIR/who.tmp")
EOF

write_section "3. Ядро и операционная система" <<EOF
Название, версия ядра и разрядность: $(cat "$TMP_DIR/uname.tmp")
Версия операционной системы:         ${os_pretty:-Не определена}
EOF

write_section "4. Центральный процессор (CPU)" <<EOF
Модель процессора:         ${cpu_model:-Не определена}
Частота процессора (МГц):  ${cpu_freq:-Не определена}
Количество логических ядер: ${cpu_cores:-Не определена}
Размеры кэша процессора всех уровней:
${cpu_caches:-  Нет данных о кэше}
EOF

write_section "5. Оперативная память (RAM)" <<EOF
Объём физической памяти:   ${mem_total:-Не определён}
EOF

write_section "6. Материнская плата и BIOS (SMBIOS/DMI)" <<EOF
Модель материнской платы:  ${board_vendor:-Нет данных} ${board_name:-}
Версия BIOS:               ${bios_version:-Нет данных}
Дата выпуска BIOS:         ${bios_date:-Нет данных}
EOF

write_section "7. Перечень устройств на шине PCI" < "$TMP_DIR/lspci.tmp"

write_section "8. Информация о текущем каталоге и файлах" <<EOF
Рабочая директория: $(cat "$TMP_DIR/pwd.tmp")
Содержимое директории:
$(cat "$TMP_DIR/ls.tmp")
EOF

# Сборка раздела 9: Пользователи
{
    while IFS=: read -r target_user target_uid; do
        [ -z "$target_user" ] && continue
        u_groups=$(cat "$TMP_DIR/user_${target_user}_groups.tmp" || true)
        u_pass_change=$(grep '^Last password change' "$TMP_DIR/user_${target_user}_chage.tmp" | sed 's/^Last password change[[:space:]]*:[[:space:]]*//' || true)

        u_last_login="нет данных"
        if [ "$HAS_LASTLOG2" -eq 1 ] && [ -s "$TMP_DIR/user_${target_user}_lastlog2.tmp" ]; then
            raw_ll_line=$(sed -n '2p' "$TMP_DIR/user_${target_user}_lastlog2.tmp")
            if [ -n "$raw_ll_line" ] && ! echo "$raw_ll_line" | grep -q 'Never logged in'; then
                parsed_date=$(echo "$raw_ll_line" | grep -oE '(Mon|Tue|Wed|Thu|Fri|Sat|Sun)[[:space:]]+[A-Za-z]+[[:space:]]+[0-9]+[[:space:]]+[0-9:]+[[:space:]]+[+-][0-9]+[[:space:]]+[0-9]+' || true)
                if [ -n "$parsed_date" ]; then
                    u_last_login="$parsed_date"
                else
                    u_last_login=$(echo "$raw_ll_line" | sed -E 's/^[[:space:]]*[^[:space:]]+[[:space:]]+//')
                fi
            fi
        fi

        echo "Пользователь: ${target_user} (UID: ${target_uid})"
        echo "  Группы:                 ${u_groups:-нет данных}"
        echo "  Последний вход:         ${u_last_login}"
        echo "  Последняя смена пароля: ${u_pass_change:-нет данных}"
    done < "$TMP_DIR/target_users.tmp"
} | write_section "9. Пользователи"

# Сборка раздела 10: Параметры sshd
{
    if [ ! -s "$TMP_DIR/sshd_t.tmp" ]; then
        echo "Не удалось получить эффективную конфигурацию через sshd -T."
    else
        for param in permitrootlogin port logingracetime maxauthtries passwordauthentication pubkeyauthentication; do
            eff_val=$(grep -im 1 "^${param}[[:space:]]" "$TMP_DIR/sshd_t.tmp" | sed -E "s/^[^[:space:]]+[[:space:]]+//" || true)
            cfg_match=$(grep -iE "^[^:]+:[0-9]+:[[:space:]]*${param}[[:space:]]+" "$TMP_DIR/sshd_cfg.tmp" | head -n 1 || true)
            if [ -n "$cfg_match" ]; then
                source_info="явно задан (${cfg_match})"
            else
                source_info="по умолчанию"
            fi
            printf '%-24s = %-18s [%s]\n' "$param" "${eff_val:-не определено}" "$source_info"
        done
    fi
} | write_section "10. Параметры sshd"

# Раздел 11: Топ-5 процессов
write_section "11. Топ-5 процессов по потреблению памяти" < "$TMP_DIR/top_procs.tmp"

# Раздел 12: Подозрительные учётные записи
{
    echo "Пользователи с пустым паролем в /etc/shadow:"
    if [ -s "$TMP_DIR/empty_pass.tmp" ]; then
        sed 's/^/  - /' "$TMP_DIR/empty_pass.tmp"
    else
        echo "  Не обнаружено"
    fi
    echo "Пользователи с UID 0 (кроме root):"
    if [ -s "$TMP_DIR/extra_uid0.tmp" ]; then
        sed 's/^/  - /' "$TMP_DIR/extra_uid0.tmp"
    else
        echo "  Не обнаружено"
    fi
} | write_section "12. Подозрительные учётные записи"

# Раздел 13: Файлы с suid
write_section "13. Файлы с suid в /usr/bin и /usr/sbin" < "$TMP_DIR/suid_files.tmp"

# ==============================================================================
# ЭТАП 3. Логирование запуска (формат v3) и очистка временных файлов
# ==============================================================================

log_run
cleanup

echo "Отчёт успешно сформирован: ${REPORT_FILE}"
