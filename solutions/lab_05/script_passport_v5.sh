#!/bin/bash
# Скрипт инвентаризации системы, аудита безопасности, дисковой подсистемы и Docker.
set -euo pipefail

SCRIPT_VERSION="v5"
DEFAULT_REPORT_FILE="PASSPORT/inventory.txt"
REPORT_FILE="$DEFAULT_REPORT_FILE"
TMP_DIR="PASSPORT/tmp"
LOG_DIR="PASSPORT/log"
LOG_FILE="${LOG_DIR}/report.log"

USE_SUDO=0
PRIV_MODE="не определён"
HAS_LASTLOG2=1
HAS_LVM_TOOLS=1
HAS_DOCKER=1

usage() {
    cat <<EOF
Использование: $0 [ОПЦИИ] [ФАЙЛ_ОТЧЁТА]

Собирает системную информацию, аудит безопасности, сведения о дисках и Docker (формат ${SCRIPT_VERSION}).
Для работы требуются права root или членство в группе sudo/wheel с рабочим sudo.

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

    if ! id -nG | tr ' ' '\n' | grep -Eqx 'sudo|wheel'; then
        die "недостаточно прав: пользователь '$(whoami)' не является root и не состоит в группе sudo/wheel."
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
        echo "Предупреждение: утилита '${tool}' не найдена (установите пакет '${package}'). Будет использовано значение по умолчанию." >&2
        return 1
    fi

    echo "Ошибка: необходимая утилита '${tool}' не найдена (установите пакет '${package}')." >&2
    return 1
}

extract_kv() {
    local line="$1"
    local key="$2"
    printf '%s\n' "$line" | sed -nE "s/.*(^|[[:space:]])${key}=\"([^\"]*)\".*/\2/p"
}

format_table() {
    if command -v column >/dev/null 2>&1; then
        column -t -s '|' -o ' | ' | sed 's/[[:space:]]*$//'
    else
        sed 's/|/ | /g; s/[[:space:]]*$//'
    fi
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
    echo "Скрипт инвентаризации (${SCRIPT_VERSION}) был запущен: $(date '+%Y-%m-%d %H:%M:%S') (пользователь: $(whoami), режим: ${PRIV_MODE}, отчёт: ${REPORT_FILE})" >> "$LOG_FILE"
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

for sbin_dir in /usr/local/sbin /usr/sbin /sbin; do
    if [ -d "$sbin_dir" ] && [ ! -L "$sbin_dir" ]; then
        case ":${PATH}:" in
            *":${sbin_dir}:"*) ;;
            *) PATH="${PATH}:${sbin_dir}" ;;
        esac
    fi
done
export PATH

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
check_tool lsblk util-linux required || missing_tools=1
check_tool blockdev util-linux required || missing_tools=1
check_tool blkid util-linux required || missing_tools=1
check_tool findmnt util-linux required || missing_tools=1
check_tool df coreutils required || missing_tools=1

if ! check_tool lastlog2 lastlog2 optional; then
    HAS_LASTLOG2=0
fi

if ! check_tool pvs lvm2 optional || ! check_tool vgs lvm2 optional || ! check_tool lvs lvm2 optional; then
    HAS_LVM_TOOLS=0
fi

if ! check_tool docker docker-ce optional; then
    HAS_DOCKER=0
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

# Базовые данные о системе и рабочей среде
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

# Данные для аудита безопасности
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

# Данные о дисковой подсистеме, файловых системах, точках монтирования и LVM
LC_ALL=C lsblk -dn -e7 -P -o NAME,PATH,SIZE,PTTYPE,MODEL > "$TMP_DIR/disks_lsblk.tmp"
: > "$TMP_DIR/disks_blockdev.tmp"
while IFS= read -r disk_line; do
    [ -z "$disk_line" ] && continue
    d_name=$(extract_kv "$disk_line" "NAME")
    d_path=$(extract_kv "$disk_line" "PATH")
    d_size=$(extract_kv "$disk_line" "SIZE")
    d_pttype=$(extract_kv "$disk_line" "PTTYPE")
    d_model=$(extract_kv "$disk_line" "MODEL")
    d_ss=$(run_priv blockdev --getss "$d_path" 2>/dev/null || echo "—")
    d_sz=$(run_priv blockdev --getsz "$d_path" 2>/dev/null || echo "—")
    printf '%s|%s|%s|%s|%s|%s\n' \
        "${d_name:-—}" "${d_size:-—}" "${d_ss:-—}" "${d_sz:-—}" "${d_model:-—}" "${d_pttype:-—}" \
        >> "$TMP_DIR/disks_blockdev.tmp"
done < "$TMP_DIR/disks_lsblk.tmp"

LC_ALL=C lsblk -n -e7 -P -o NAME,PATH,PKNAME,TYPE,SIZE,PTTYPE,PARTUUID,FSTYPE,UUID,LABEL,MOUNTPOINT | awk '
{
    if (match($0, /PATH="[^"]*"/)) {
        key = substr($0, RSTART, RLENGTH)
        if (!seen[key]++) print
    }
}' > "$TMP_DIR/lsblk_all.tmp"
run_priv env LC_ALL=C blkid > "$TMP_DIR/blkid.tmp" 2>/dev/null || true
LC_ALL=C df -hTP > "$TMP_DIR/df_ht.tmp" 2>/dev/null || true
LC_ALL=C findmnt --real -rn -o SOURCE,TARGET,FSTYPE,OPTIONS > "$TMP_DIR/findmnt_real.tmp" 2>/dev/null || true
LC_ALL=C findmnt -rn -o TARGET > "$TMP_DIR/findmnt_targets.tmp" 2>/dev/null || true
cat /etc/fstab > "$TMP_DIR/fstab.tmp" 2>/dev/null || true
if [ -r /proc/swaps ]; then
    awk 'NR > 1 {print $1}' /proc/swaps > "$TMP_DIR/swapon.tmp"
else
    : > "$TMP_DIR/swapon.tmp"
fi

: > "$TMP_DIR/lvm_pvs.tmp"
: > "$TMP_DIR/lvm_vgs.tmp"
: > "$TMP_DIR/lvm_lvs.tmp"
: > "$TMP_DIR/lvm_lvs_all.tmp"
if [ "$HAS_LVM_TOOLS" -eq 1 ]; then
    run_priv env LC_ALL=C pvs --noheadings --separator '|' -o pv_name,vg_name,pv_fmt,pv_attr,pv_size,pv_free > "$TMP_DIR/lvm_pvs.tmp" 2>/dev/null || true
    run_priv env LC_ALL=C vgs --noheadings --separator '|' -o vg_name,pv_count,lv_count,vg_attr,vg_size,vg_free > "$TMP_DIR/lvm_vgs.tmp" 2>/dev/null || true
    run_priv env LC_ALL=C lvs --noheadings --separator '|' -o lv_name,vg_name,lv_size,lv_layout,lv_attr,copy_percent,devices > "$TMP_DIR/lvm_lvs.tmp" 2>/dev/null || true
    run_priv env LC_ALL=C lvs -a --noheadings --separator '|' -o lv_name,vg_name,lv_size,lv_layout,lv_attr,copy_percent,devices > "$TMP_DIR/lvm_lvs_all.tmp" 2>/dev/null || true
fi

# Данные о Docker (состояние службы, версии, образы и запущенные контейнеры)
: > "$TMP_DIR/docker_active.tmp"
: > "$TMP_DIR/docker_ver.tmp"
: > "$TMP_DIR/docker_images.tmp"
: > "$TMP_DIR/docker_ps.tmp"
if [ "$HAS_DOCKER" -eq 1 ]; then
    if command -v systemctl >/dev/null 2>&1; then
        systemctl is-active docker > "$TMP_DIR/docker_active.tmp" 2>/dev/null || true
    else
        echo "unknown" > "$TMP_DIR/docker_active.tmp"
    fi

    if [ "$(cat "$TMP_DIR/docker_active.tmp")" = "active" ]; then
        d_cli_ver=$(run_priv docker version --format '{{.Client.Version}}' 2>/dev/null || true)
        d_srv_ver=$(run_priv docker version --format '{{.Server.Version}}' 2>/dev/null || true)
        printf '%s|%s\n' "${d_cli_ver:-—}" "${d_srv_ver:-—}" > "$TMP_DIR/docker_ver.tmp"
        run_priv docker images --format '{{.Repository}}|{{.Tag}}|{{.ID}}|{{.Size}}' > "$TMP_DIR/docker_images.tmp" 2>/dev/null || true
        run_priv docker ps --format '{{.ID}}|{{.Names}}|{{.Image}}|{{.Status}}|{{.Ports}}' > "$TMP_DIR/docker_ps.tmp" 2>/dev/null || true
    fi
fi

# ==============================================================================
# ЭТАП 2. Обработка сырых данных и сборка итогового отчёта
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
    echo "     ПАСПОРТ, ИНВЕНТАРИЗАЦИЯ И АУДИТ СИСТЕМЫ (${SCRIPT_VERSION})"
    echo "================================================================="
    echo "Примечание: для сбора защищённых данных (/etc/shadow, chage -l,"
    echo "sshd -T, dmidecode, blockdev, blkid, pvs/vgs/lvs, docker) скрипт"
    echo "требует запуска под root или с sudo."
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
Модель материнской платы:  ${board_vendor:-Нет данных}${board_name:+ ${board_name}}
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

# Раздел 14: Диски
{
    if [ -s "$TMP_DIR/disks_blockdev.tmp" ]; then
        {
            echo "Диск|Объём|Сектор(Б)|Секторов|Модель"
            while IFS='|' read -r d_name d_size d_ss d_sz d_model _d_pttype; do
                printf '%s|%s|%s|%s|%s\n' \
                    "$d_name" "$d_size" "$d_ss" "$d_sz" "$d_model"
            done < "$TMP_DIR/disks_blockdev.tmp"
        } | format_table
    else
        echo "Физические диски не обнаружены."
    fi
} | write_section "14. Диски"

# Раздел 15: Разделы
{
    : > "$TMP_DIR/disks_with_parts.tmp"
    {
        echo "Раздел|Диск|Размер|Таблица|PARTUUID"
        while IFS= read -r b_line; do
            [ -z "$b_line" ] && continue
            b_type=$(extract_kv "$b_line" "TYPE")
            [ "$b_type" != "part" ] && continue
            p_name=$(extract_kv "$b_line" "NAME")
            p_path=$(extract_kv "$b_line" "PATH")
            p_pkname=$(extract_kv "$b_line" "PKNAME")
            p_size=$(extract_kv "$b_line" "SIZE")
            p_pttype=$(extract_kv "$b_line" "PTTYPE")
            p_partuuid=$(extract_kv "$b_line" "PARTUUID")
            if [ -z "$p_partuuid" ] && [ -s "$TMP_DIR/blkid.tmp" ]; then
                blkid_line=$(grep -F "${p_path}:" "$TMP_DIR/blkid.tmp" | head -n 1 || true)
                p_partuuid=$(extract_kv "$blkid_line" "PARTUUID")
            fi
            printf '%s\n' "$p_pkname" >> "$TMP_DIR/disks_with_parts.tmp"
            printf '%s|%s|%s|%s|%s\n' \
                "${p_name:-—}" "${p_pkname:-—}" "${p_size:-—}" "${p_pttype:-—}" "${p_partuuid:-—}"
        done < "$TMP_DIR/lsblk_all.tmp"

        while IFS='|' read -r d_name d_size _d_ss _d_sz _d_model d_pttype; do
            [ -z "$d_name" ] && continue
            if ! grep -Fxq "$d_name" "$TMP_DIR/disks_with_parts.tmp"; then
                printf '%s|%s|%s|%s|%s\n' \
                    "—" "$d_name" "${d_size:-—}" "${d_pttype:-—}" "—"
            fi
        done < "$TMP_DIR/disks_blockdev.tmp"
    } | format_table
} | write_section "15. Разделы"

# Раздел 16: Файловые системы
{
    {
        echo "Устройство|Тип ФС|UUID|Метка|Размер|Занято|Исп.%"
        while IFS= read -r b_line; do
            [ -z "$b_line" ] && continue
            b_type=$(extract_kv "$b_line" "TYPE")
            b_path=$(extract_kv "$b_line" "PATH")
            b_fstype=$(extract_kv "$b_line" "FSTYPE")
            b_uuid=$(extract_kv "$b_line" "UUID")
            b_label=$(extract_kv "$b_line" "LABEL")
            b_size=$(extract_kv "$b_line" "SIZE")
            b_mp=$(extract_kv "$b_line" "MOUNTPOINT")

            case "$b_type" in
                part)
                    ;;
                lvm)
                    [ -z "$b_fstype" ] && continue
                    ;;
                disk)
                    [ -z "$b_fstype" ] && continue
                    ;;
                *)
                    continue
                    ;;
            esac

            if [ -s "$TMP_DIR/blkid.tmp" ]; then
                blkid_line=$(grep -F "${b_path}:" "$TMP_DIR/blkid.tmp" | head -n 1 || true)
                if [ -n "$blkid_line" ]; then
                    [ -z "$b_fstype" ] && b_fstype=$(extract_kv "$blkid_line" "TYPE")
                    [ -z "$b_uuid" ] && b_uuid=$(extract_kv "$blkid_line" "UUID")
                    [ -z "$b_label" ] && b_label=$(extract_kv "$blkid_line" "LABEL")
                fi
            fi

            df_size="$b_size"
            df_used="—"
            df_pct="—"
            if [ -n "$b_mp" ] && [ "$b_mp" != "[SWAP]" ] && [ -s "$TMP_DIR/df_ht.tmp" ]; then
                df_row=$(awk -v mp="$b_mp" 'NR > 1 && $7 == mp {print $3 "|" $4 "|" $6; exit}' "$TMP_DIR/df_ht.tmp" || true)
                if [ -n "$df_row" ]; then
                    IFS='|' read -r df_size df_used df_pct <<< "$df_row"
                fi
            fi

            printf '%s|%s|%s|%s|%s|%s|%s\n' \
                "${b_path:-—}" "${b_fstype:-—}" "${b_uuid:-—}" "${b_label:-—}" "${df_size:-—}" "${df_used:-—}" "${df_pct:-—}"
        done < "$TMP_DIR/lsblk_all.tmp"
    } | format_table
} | write_section "16. Файловые системы"

# Раздел 17: Точки монтирования и сверка с /etc/fstab
{
    {
        echo "Источник|Точка монтирования|Тип ФС|Опции"
        while IFS= read -r m_line; do
            [ -z "$m_line" ] && continue
            read -r m_src m_tgt m_fstype m_opts <<< "$m_line"
            case "$m_src" in
                /dev/*)
                    printf '%s|%s|%s|%s\n' \
                        "${m_src:-—}" "${m_tgt:-—}" "${m_fstype:-—}" "${m_opts:-—}"
                    ;;
            esac
        done < "$TMP_DIR/findmnt_real.tmp"
    } | format_table

    echo ""
    echo "Сверка с /etc/fstab:"
    unmounted_count=0
    while IFS= read -r f_line; do
        f_trimmed=$(printf '%s\n' "$f_line" | sed 's/^[[:space:]]*//')
        [ -z "$f_trimmed" ] && continue
        case "$f_trimmed" in
            \#*) continue ;;
        esac
        read -r f_spec f_mp f_type f_opts _rest <<< "$f_trimmed"
        [ -z "${f_mp:-}" ] && continue

        if [ "$f_type" = "swap" ] || [ "$f_mp" = "swap" ] || [ "$f_mp" = "none" ]; then
            if [ ! -s "$TMP_DIR/swapon.tmp" ]; then
                echo "  [НЕ АКТИВИРОВАНО] ${f_spec} -> ${f_mp} (${f_type}, ${f_opts})"
                unmounted_count=$((unmounted_count + 1))
            fi
            continue
        fi

        if ! grep -Fxq "$f_mp" "$TMP_DIR/findmnt_targets.tmp"; then
            echo "  [НЕ СМОНТИРОВАНО] ${f_spec} -> ${f_mp} (${f_type}, ${f_opts})"
            unmounted_count=$((unmounted_count + 1))
        fi
    done < "$TMP_DIR/fstab.tmp"

    if [ "$unmounted_count" -eq 0 ]; then
        echo "  Все записи /etc/fstab смонтированы (несмонтированных записей не обнаружено)."
    fi
} | write_section "17. Точки монтирования"

# Раздел 18: LVM
{
    has_lvm_data=0
    if [ "$HAS_LVM_TOOLS" -eq 1 ]; then
        if grep -q '[^[:space:]]' "$TMP_DIR/lvm_pvs.tmp" 2>/dev/null \
            || grep -q '[^[:space:]]' "$TMP_DIR/lvm_vgs.tmp" 2>/dev/null \
            || grep -q '[^[:space:]]' "$TMP_DIR/lvm_lvs.tmp" 2>/dev/null; then
            has_lvm_data=1
        fi
    fi

    if [ "$has_lvm_data" -eq 0 ]; then
        echo "LVM не используется"
    else
        echo "Физические тома (PV):"
        {
            echo "PV|VG|Формат|Атрибуты|Размер|Свободно"
            while IFS='|' read -r pv_name pv_vg pv_fmt pv_attr pv_size pv_free; do
                pv_name=$(printf '%s' "$pv_name" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
                pv_free=$(printf '%s' "$pv_free" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
                [ -z "$pv_name" ] && continue
                printf '%s|%s|%s|%s|%s|%s\n' \
                    "$pv_name" "${pv_vg:-—}" "${pv_fmt:-—}" "${pv_attr:-—}" "${pv_size:-—}" "${pv_free:-—}"
            done < "$TMP_DIR/lvm_pvs.tmp"
        } | format_table | sed 's/^/  /'

        echo ""
        echo "Группы томов (VG):"
        {
            echo "VG|#PV|#LV|Атрибуты|Размер|Свободно"
            while IFS='|' read -r vg_name vg_pvs vg_lvs vg_attr vg_size vg_free; do
                vg_name=$(printf '%s' "$vg_name" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
                vg_free=$(printf '%s' "$vg_free" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
                [ -z "$vg_name" ] && continue
                printf '%s|%s|%s|%s|%s|%s\n' \
                    "$vg_name" "${vg_pvs:-—}" "${vg_lvs:-—}" "${vg_attr:-—}" "${vg_size:-—}" "${vg_free:-—}"
            done < "$TMP_DIR/lvm_vgs.tmp"
        } | format_table | sed 's/^/  /'

        echo ""
        echo "Логические тома (LV — тип отображения и устройства, lvs -a):"
        {
            echo "LV|VG|Размер|Тип отображения|Атрибуты|Синхр.%|Устройства"
            while IFS='|' read -r lv_name lv_vg lv_size lv_layout lv_attr lv_cpy lv_devs; do
                lv_name=$(printf '%s' "$lv_name" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
                lv_devs=$(printf '%s' "$lv_devs" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
                [ -z "$lv_name" ] && continue
                printf '%s|%s|%s|%s|%s|%s|%s\n' \
                    "$lv_name" "${lv_vg:-—}" "${lv_size:-—}" "${lv_layout:-—}" "${lv_attr:-—}" "${lv_cpy:-—}" "${lv_devs:-—}"
            done < "$TMP_DIR/lvm_lvs_all.tmp"
        } | format_table | sed 's/^/  /'
    fi
} | write_section "18. LVM"

# Раздел 19: Docker
{
    if [ "$HAS_DOCKER" -eq 0 ]; then
        echo "Docker не установлен"
    elif [ "$(cat "$TMP_DIR/docker_active.tmp")" != "active" ]; then
        echo "Docker установлен, служба не запущена"
    else
        IFS='|' read -r d_cli_ver d_srv_ver < "$TMP_DIR/docker_ver.tmp"
        echo "Версия клиента: ${d_cli_ver:-—}"
        echo "Версия сервера: ${d_srv_ver:-—}"

        echo ""
        echo "Образы:"
        if [ -s "$TMP_DIR/docker_images.tmp" ]; then
            {
                echo "Репозиторий|Тег|ID|Размер"
                while IFS='|' read -r img_repo img_tag img_id img_size; do
                    [ -z "$img_id" ] && continue
                    printf '%s|%s|%s|%s\n' \
                        "${img_repo:-—}" "${img_tag:-—}" "${img_id:-—}" "${img_size:-—}"
                done < "$TMP_DIR/docker_images.tmp"
            } | format_table | sed 's/^/  /'
        else
            echo "  Образов нет"
        fi

        echo ""
        echo "Запущенные контейнеры:"
        if [ -s "$TMP_DIR/docker_ps.tmp" ]; then
            {
                echo "ID|Имя|Образ|Статус|Порты"
                while IFS='|' read -r c_id c_name c_img c_status c_ports; do
                    [ -z "$c_id" ] && continue
                    printf '%s|%s|%s|%s|%s\n' \
                        "${c_id:-—}" "${c_name:-—}" "${c_img:-—}" "${c_status:-—}" "${c_ports:-—}"
                done < "$TMP_DIR/docker_ps.tmp"
            } | format_table | sed 's/^/  /'
        else
            echo "  Запущенных контейнеров нет"
        fi
    fi
} | write_section "19. Docker"

# ==============================================================================
# ЭТАП 3. Логирование запуска и очистка временных файлов
# ==============================================================================

log_run
cleanup

echo "Отчёт успешно сформирован: ${REPORT_FILE}"
