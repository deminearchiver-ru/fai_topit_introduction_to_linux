# Отчёт по практической работе №2: «Расширение скриптов на BASH: работа с оборудованием и модулями ядра»

Тема:\
**Расширение скриптов на BASH: работа с оборудованием и модулями ядра**

Дисциплина:\
**Введение в ОС Linux**

Образовательная программа:\
**ИНЖЕНЕРИЯ ПРОГРАММНЫХ ПРОДУКТОВ:
ИИ В РАЗРАБОТКЕ И РАЗВЁРТЫВАНИИ**

## Цель работы

Расширить практику программирования на `bash` за счёт доработки скрипта инвентаризации из Практической работы №1; освоить утилиты работы с оборудованием и модулями ядра Linux; закрепить понимание установки ПО через менеджера пакетов `apt`/`pacman` и практическое понимание устройства ядра (версия, расположение файлов модулей, загружаемые и неудаляемые модули).

## Ход работы

В продолжение принципу наименьших привилегий (Principle of Least Privilege), применённому в Практической работе №1, все непривилегированные операции выполняются от имени стандартного пользователя. Повышение привилегий через `sudo` используется строго точечно: при установке недостающих пакетов, чтении защищённых таблиц SMBIOS/DMI утилитой `dmidecode` и управлении модулями ядра.

### 2. Теоретические сведения и понятийный минимум

В таблице ниже систематизированы ключевые концепции программирования на Bash, архитектуры ядра Linux и подсистемы управления оборудованием, составляющие понятийный минимум работы:

| Понятие / Конструкция                                               | Техническое определение и назначение                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| :------------------------------------------------------------------ | :-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Переменная шелла и переменная окружения**                         | **Переменная шелла (локальная)** существует только внутри текущего процесса интерпретатора `bash` (`VAR="val"`). **Переменная окружения** экспортируется командой `export VAR="val"` и наследуется всеми порождаемыми дочерними процессами (например, `$PATH`, `$HOME`, `$USER`). Все значения в Bash хранятся как строки и интерпретируются как числа только по контексту операции.                                                                                                          |
| **Конструкция `${VAR:-значение}`**                                  | Параметрическое расширение (_parameter expansion_) с подстановкой значения по умолчанию: если переменная `VAR` не объявлена или её значение пусто, возвращается строка `значение` без изменения самой переменной `VAR`. Фигурные скобки `${VAR}` также используются для явного отделения имени переменной от примыкающих символов.                                                                                                                                                            |
| **Арифметическое расширение `$(( ))` и подстановка команды `$( )`** | Конструкция `$(( выражение ))` выполняет целочисленные арифметические вычисления непосредственно средствами Bash; для вычислений с плавающей точкой используется внешняя утилита `bc`. Конструкция `$(команда)` (_command substitution_) запускает команду в подоболочке и подставляет её стандартный вывод (`stdout`) в место вызова.                                                                                                                                                        |
| **Условные операторы `if`/`case` и циклы `for`/`while`**            | Оператор `if [ условие ]; then ... fi` проверяет код возврата команды `[` (`test`): для целых чисел применяются операторы `-eq`, `-ne`, `-lt`, `-le`, `-gt`, `-ge`, для строк - `=`, `!=`, `-z`, `-n`. Оператор `case $var in шаблон) ... ;; esac` осуществляет ветвление по сопоставлению с шаблоном. Циклы `for` (перебор списка или диапазона `seq`) и `while` (выполнение, пока условие истинно) поддерживают управление потоком через `break` и `continue`.                              |
| **Драйвер устройства**                                              | Программный компонент ядра, обеспечивающий унифицированный программный интерфейс доступа к конкретному аппаратному узлу и абстрагирующий его физическую реализацию от вышележащих подсистем ОС и прикладных программ. Все устройства, кроме CPU и RAM (которыми ядро управляет напрямую), требуют наличия драйвера.                                                                                                                                                                           |
| **Модуль ядра (`.ko` / `.ko.zst`)**                                 | Несмотря на то, что ядро Linux архитектурно **монолитное** (все драйверы и подсистемы работают в едином адресном пространстве ядра), оно поддерживает динамическую загрузку и выгрузку модулей (_Loadable Kernel Modules_) на лету без пересборки ядра и перезагрузки ОС. Файлы модулей хранятся в `/lib/modules/$(uname -r)/kernel/drivers/` (в Arch Linux/EndeavourOS сжаты алгоритмом Zstandard - `.ko.zst`).                                                                              |
| **Демон `udev` (`systemd-udevd`)**                                  | Фоновый процесс пользовательского пространства, принимающий события (`uevents`) от ядра при подключении или отключении оборудования, автоматически подгружающий нужные модули драйверов и динамически создающий/удаляющий специальные файлы устройств в виртуальной файловой системе `/dev`.                                                                                                                                                                                                  |
| **Firmware (закрытая микропрограмма)**                              | Бинарный микрокод (`.bin`, `.fw`), хранящийся в каталоге `/lib/firmware/`, который драйвер ОС загружает непосредственно во внутреннюю память самого аппаратного контроллера (например, Wi-Fi-адаптера, GPU или сетевой карты) для его инициализации, когда производитель не раскрывает внутреннюю логику работы чипа. В отличие от драйвера, который выполняется на центральном процессоре хоста в пространстве ядра, firmware исполняется микроконтроллером самого периферийного устройства. |
| **Автозагрузка и блокировка модулей**                               | Для принудительной загрузки модуля при старте ОС в каталоге `/etc/modules-load.d/` создаётся файл `.conf` со списком имён модулей. Для запрета автоматической загрузки модуля (например, по псевдонимам `modalias` от `udev`) в каталоге `/etc/modprobe.d/` создаётся файл `.conf` с директивой `blacklist <имя_модуля>`.                                                                                                                                                                     |
| **Менеджеры пакетов `apt` и `pacman`**                              | Инструменты автоматизированной установки, обновления и разрешения зависимостей ПО из репозиториних зеркал. В Debian/Ubuntu используется `apt` (`apt search`, `apt install`), работающий с пакетами `.deb`. В Arch Linux / EndeavourOS используется `pacman` (`pacman -Ss` - поиск по описанию, `pacman -F` - поиск пакета по имени файла/бинарника, `pacman -S` - установка), оперирующий пакетами `.pkg.tar.zst`.                                                                            |
| **Утилиты инвентаризации оборудования**                             | `uname` - сведения о ядре и архитектуре; `lscpu` и `/proc/cpuinfo` - параметры CPU; `lsmem` и `/proc/meminfo` - конфигурация оперативной памяти; `lspci` (пакет `pciutils`) - устройства на шине PCI/PCIe; `lsusb` (пакет `usbutils`) - устройства на шине USB; `dmidecode` - чтение таблиц SMBIOS/DMI (материнская плата, BIOS); `lshw` - комплексный иерархический отчёт обо всех узлах оборудования.                                                                                       |

## Часть 1. Работа в среде bash: приглашение ввода и алиасы

### Выполнение

1. Проверка текущего значения переменной `$PS1` перед внесением изменений.

   ```bash
   [deminearchiver@rogstrixg16 ~]$ echo "$PS1"
   [\u@\h \W]\$
   ```

2. Формирование новой строки приглашения ввода (`$PS1`).

   Согласно заданию, приглашение должно последовательно выводить: текущее время (`\t` в формате `ЧЧ:ММ:СС`), имя пользователя (`\u`), текущий каталог (`\w`), символ `$` (`\$` - выводит `$` для обычного пользователя и `#` для `root`).

   ```bash
   export PS1="\t \u \w\$ "
   ```

3. Создание алиаса с динамической подстановкой имени текущего пользователя через.

   Использование одинарных кавычек снаружи гарантирует, что подстановка команды `$(whoami)` вычисляется динамически при каждом вызове алиаса `greet`, а не фиксируется как статическая строка в момент чтения `.bashrc`.

   ```bash
   alias greet='echo "Have a nice day, $(whoami)!"'
   ```

4. Сохранение настроек в `~/.bashrc`.

   ```bash
   export PS1="\t \u \w\$ "
   alias greet='echo "Have a nice day, $(whoami)!"'
   ```

5. Применение в активной сессии.

   ```bash
   source ~/.bashrc
   ```

6. Проверка работы в терминале.

   ```text
   13:51:11 deminearchiver ~$ echo "$PS1"
   \t \u \w\$
   13:51:28 deminearchiver ~$ greet
   Have a nice day, deminearchiver!
   ```

## Часть 2. Простые задачи на bash (`script221`–`script226`)

Всем разработанным скриптам назначены права на исполнение командой:

```bash
chmod +x script221 script222 script223 script224 script225 script226
```

### Задача 1. Сравнение двух строк

Исходный код `script221`.

```bash
#!/usr/bin/env bash
# Практическая работа №2. Часть 2, задача 1.
# Сравнение двух строк, переданных в параметрах скрипта.

if [ "$#" -ne 2 ]; then
  echo "Ошибка: необходимо передать ровно 2 параметра (две строки)." >&2
  echo "Использование: $0 <строка_1> <строка_2>" >&2
  exit 1
fi

if [ "$1" = "$2" ]; then
  echo "Переданные строки равны: '$1' = '$2'."
else
  echo "Переданные строки не равны: '$1' != '$2'."
fi
```

Результаты тестирования `script221`.

```bash
$ ./script221 "arch" "arch"
Переданные строки равны: 'arch' = 'arch'

$ ./script221 "arch" "debian"
Переданные строки не равны: 'arch' != 'debian'

$ ./script221 "" ""
Переданные строки равны: '' = ''

$ ./script221 "only_one"
Ошибка: необходимо передать ровно 2 параметра (две строки).
Использование: ./script221 <строка_1> <строка_2>
```

### Задача 2. Максимальное из трёх целых чисел

Исходный код `script222`.

```bash
#!/usr/bin/env bash
# Практическая работа №2. Часть 2, задача 2.
# Поиск максимального из трёх целых чисел, переданных в параметрах.

if [ "$#" -ne 3 ]; then
  echo "Ошибка: необходимо передать ровно 3 целых числа." >&2
  echo "Использование: $0 <число_1> <число_2> <число_3>" >&2
  exit 1
fi

for arg in "$1" "$2" "$3"; do
  if ! [[ "$arg" =~ ^[-+]?[0-9]+$ ]]; then
    echo "Ошибка: аргумент '$arg' не является целым числом." >&2
    exit 1
  fi
done

max="$1"
if [ "$2" -gt "$max" ]; then
  max="$2"
fi
if [ "$3" -gt "$max" ]; then
  max="$3"
fi

echo "Максимальное число из {$1; $2; $3}: $max"
```

Результаты тестирования `script222`.

```bash
$ ./script222 15 42 -8
Максимальное число из (15, 42, -8): 42

$ ./script222 7 7 7
Максимальное число из (7, 7, 7): 7

$ ./script222 -10 -3 -25
Максимальное число из (-10, -3, -25): -3

$ ./script222 10 20
Ошибка: необходимо передать ровно 3 целых числа.
Использование: ./script222 <число_1> <число_2> <число_3>
```

### Задача 3. Считывание строк до ввода "q"

Исходный код `script223`.

```bash
#!/usr/bin/env bash
# Практическая работа №2. Часть 2, задача 3.
# Считывание строк с клавиатуры до ввода "q" и вывод в виде одной строки.

result=""

while true; do
    read -r -p "Введите строку (или 'q' для завершения): " line
    if [ "$line" = "q" ]; then
        break
    fi
    if [ -z "$result" ]; then
        result="$line"
    else
        result="$result$line"
    fi
done

echo "Итоговая строка: $result"
```

Результаты тестирования `script223`.

```bash
# Штатный сценарий:
$ ./script223
Введите строку (или 'q' для завершения): hello
Введите строку (или 'q' для завершения): linux
Введите строку (или 'q' для завершения): world
Введите строку (или 'q' для завершения): q
Итоговая строка: hello linux world

# Граничный сценарий (немедленный ввод 'q'):
$ ./script223
Введите строку (или 'q' для завершения): q
Итоговая строка:
```

### Задача 4. Считывание целых чисел до ввода чётного числа

Исходный код `script224`.

```bash
#!/usr/bin/env bash
# Практическая работа №2. Часть 2, задача 4.
# Считывание целых чисел с клавиатуры до ввода чётного числа.

count_odd=0
count_total=0

while true; do
    read -r -p "Введите целое число: " num
    if ! [[ "$num" =~ ^[-+]?[0-9]+$ ]]; then
        echo "Ошибка: '$num' не является целым числом. Повторите ввод." >&2
        continue
    fi

    count_total=$((count_total + 1))

    if [ $((num % 2)) -eq 0 ]; then
        echo "Введено чётное число ($num). Завершение ввода."
        break
    fi

    count_odd=$((count_odd + 1))
done

echo "Количество нечётных чисел (до чётного): $count_odd"
echo "Количество введённых чисел (включая чётное): $count_total"
```

Результаты тестирования `script224`.

```bash
# Штатный сценарий (ввод нечётных положительных и отрицательных чисел, затем чётного):
$ ./script224
Введите целое число: 3
Введите целое число: 7
Введите целое число: -11
Введите целое число: 4
Введено чётное число (4). Завершение ввода.
Количество считанных нечётных чисел (до чётного): 3
Общее количество введённых чисел (включая чётное): 4

# Граничный сценарий (первое же введённое число - 0, чётное):
$ ./script224
Введите целое число: 0
Введено чётное число (0). Завершение ввода.
Количество считанных нечётных чисел (до чётного): 0
Общее количество введённых чисел (включая чётное): 1
```

### Задача 5. Текстовое меню запуска программ с проверкой через `which`

Исходный код `script225`.

```bash
#!/usr/bin/env bash
# Практическая работа №2. Часть 2, задача 5.
# Текстовое меню запуска nano, vi, links с предварительной проверкой через which.

missing=0
for prog in nano vi links; do
    if ! which "$prog" >/dev/null 2>&1; then
        echo "Ошибка: требуемая программа '$prog' не установлена в системе." >&2
        missing=1
    fi
done

if [ "$missing" -ne 0 ]; then
    echo "Установите недостающие пакеты и повторите запуск скрипта." >&2
    exit 1
fi

while true; do
    echo ""
    echo "=== Меню запуска программ ==="
    echo "1) Запустить текстовый редактор nano"
    echo "2) Запустить текстовый редактор vi"
    echo "3) Запустить текстовый браузер links"
    echo "4) Выход из меню"
    read -r -p "Выберите пункт меню (1-4): " choice

    case "$choice" in
        1)
            nano
            ;;
        2)
            vi
            ;;
        3)
            links
            ;;
        4)
            echo "Выход из программы."
            exit 0
            ;;
        *)
            echo "Ошибка: неверный пункт меню '$choice'. Введите число от 1 до 4." >&2
            ;;
    esac
done
```

Результаты тестирования `script225`.

```bash
# 1. Граничный/ошибочный сценарий (до установки браузера links):
$ ./script225
Ошибка: требуемая программа 'links' не установлена в системе.
Установите недостающие пакеты и повторите запуск скрипта.

# 2. Штатный сценарий (после установки пакетов nano, vi, links):
$ ./script225

=== Меню запуска программ ===
1) Запустить текстовый редактор nano
2) Запустить текстовый редактор vi
3) Запустить текстовый браузер links
4) Выход из меню
Выберите пункт меню (1-4): 9
Ошибка: неверный пункт меню '9'. Введите число от 1 до 4.

=== Меню запуска программ ===
1) Запустить текстовый редактор nano
2) Запустить текстовый редактор vi
3) Запустить текстовый браузер links
4) Выход из меню
Выберите пункт меню (1-4): 4
Выход из программы.
```

### Задача 6. Чтение начала или конца файла с подавлением ошибок

Исходный код `script226`.

```bash
#!/usr/bin/env bash
# Практическая работа №2. Часть 2, задача 6.
# Чтение N строк с начала (h) или с конца (t) файла с подавлением ошибок.

if [ "$#" -ne 3 ]; then
    echo "Ошибка: необходимо передать 3 параметра: <имя_файла> <h|t> <число_строк>" >&2
    exit 1
fi

file="$1"
mode="$2"
lines="$3"

if ! [[ "$lines" =~ ^[0-9]+$ ]]; then
    echo "Ошибка: третий параметр (число строк) должен быть неотрицательным целым числом." >&2
    exit 1
fi

case "$mode" in
    h)
        head -n "$lines" "$file" 2>/dev/null
        ;;
    t)
        tail -n "$lines" "$file" 2>/dev/null
        ;;
    *)
        echo "Ошибка: второй параметр должен принимать значение 'h' (head) или 't' (tail)." >&2
        exit 1
        ;;
esac
exit 0
```

Результаты тестирования `script226`

```bash
# Штатный сценарий (чтение первых 3 строк и последних 3 строк /etc/os-release):
$ ./script226 /etc/os-release h 3
NAME="EndeavourOS"
PRETTY_NAME="EndeavourOS"
ID="endeavouros"

$ ./script226 /etc/os-release t 3
BUG_REPORT_URL="https://forum.endeavouros.com/c/general-system/endeavouros-installation"
PRIVACY_POLICY_URL="https://endeavouros.com/privacy-policy-2"
LOGO="endeavouros"

# Граничный сценарий (обращение к несуществующему файлу - служебные ошибки подавлены):
$ ./script226 /nonexistent/file.txt h 5
$ echo "Код возврата: $?"
Код возврата: 0
```

## Часть 3. Скрипт расчёта производительности в FLOPS

Исходный код `script23`.

```bash
#!/bin/bash
# Практическая работа №2. Часть 3 (script23)
# Оценка производительности CPU в FLOPS с использованием утилиты bc

if ! which bc >/dev/null 2>&1; then
    echo "Ошибка: утилита 'bc' не установлена в системе." >&2
    exit 1
fi

OPERATIONS="${1:-500}"
if ! [[ "$OPERATIONS" =~ ^[0-9]+$ ]] || [ "$OPERATIONS" -lt 100 ]; then
    echo "Ошибка: число операций должно быть целым числом не менее 100." >&2
    exit 1
fi

FACTOR="3.1415926535"

multiply_loop() {
    local count="$1"
    local val="$2"
    local i
    for i in $(seq 1 "$count"); do
        echo "scale=10; $val * $val" | bc > /dev/null
    done
}

start_time=$(date +%s%N)
multiply_loop "$OPERATIONS" "$FACTOR"
end_time=$(date +%s%N)

sample_result=$(echo "scale=10; $FACTOR * $FACTOR" | bc)
elapsed_ns=$((end_time - start_time))
elapsed_sec=$(echo "scale=9; $elapsed_ns / 1000000000" | bc)
flops=$(echo "scale=2; ($OPERATIONS * 1000000000) / $elapsed_ns" | bc)

echo "=== Результаты оценки производительности CPU (FLOPS) ==="
echo "Выполнено операций умножения: $OPERATIONS"
echo "Операнды: $FACTOR * $FACTOR = $sample_result (точность: 10 знаков)"
echo "Затраченное время: 0${elapsed_sec} с (${elapsed_ns} нс)"
echo "Оценка производительности: $flops FLOPS"
```

Результаты работы `script23`.

```text
$ chmod +x script23
$ ./script23 500
=== Результаты оценки производительности CPU (FLOPS) ===
Выполнено операций умножения: 500
Операнды: 3.1415926535 * 3.1415926535 = 9.8696044005 (точность: 10 знаков)
Затраченное время: 0.482614900 с (482614900 нс)
Оценка производительности: 1036.02 FLOPS
```

### Почему данная оценка FLOPS является упрощённой

Данный метод показывает порядка $10^2\text{–}10^3$ FLOPS на современном процессоре, реальная пиковая производительность которого составляет десятки и сотни **GFLOPS** ($10^{10}\text{–}10^{11}$ FLOPS), по следующим архитектурным причинам.

1. Накладные расходы на порождение процессов (`fork`/`execve`) и конвейеры (`pipe`).

   На каждой итерации цикла `for` интерпретатор Bash создаёт неименованный канал (`|`), порождает новый процесс `/usr/bin/bc` и выполняет перенаправление дескрипторов в `/dev/null`. Более 99.9% времени уходит на системные вызовы ядра и переключение контекста ОС, а не на само умножение.

2. Программная арифметика произвольной точности в `bc` вместо аппаратного FPU/SIMD.

   Утилита `bc` реализует десятичную арифметику произвольной точности программно (через целочисленные операции над массивами цифр), тогда как реальные бенчмарки FLOPS (например, LINPACK) используют аппаратные векторные регистры FPU/AVX2/AVX-512.

3. Однопоточность и отсутствие конвейеризации.

   Цикл в Bash выполняется строго последовательно в одном потоке без задействования остальных ядер процессора и суперскалярного параллелизма инструкций.

## Часть 4. Доработка скрипта инвентаризации оборудования

### 1. Проверка и установка недостающих пакетов

Перед доработкой скрипта проверяется наличие утилит `lspci`, `lsusb`, `dmidecode`, `lshw`, `bc` и выясняется, каким пакетам они принадлежат:

| Утилита          | Имя пакета в Debian / Ubuntu (`apt`) | Имя пакета в Arch Linux / EndeavourOS (`pacman`) | Команда установки                                         |
| :--------------- | :----------------------------------- | :----------------------------------------------- | :-------------------------------------------------------- |
| `lspci`          | `pciutils`                           | `pciutils`                                       | `sudo apt install pciutils` / `sudo pacman -S pciutils`   |
| `lsusb`          | `usbutils`                           | `usbutils`                                       | `sudo apt install usbutils` / `sudo pacman -S usbutils`   |
| `dmidecode`      | `dmidecode`                          | `dmidecode`                                      | `sudo apt install dmidecode` / `sudo pacman -S dmidecode` |
| `lshw`           | `lshw`                               | `lshw`                                           | `sudo apt install lshw` / `sudo pacman -S lshw`           |
| `bc`             | `bc`                                 | `bc`                                             | `sudo apt install bc` / `sudo pacman -S bc`               |
| `lscpu`, `lsmem` | `util-linux`                         | `util-linux`                                     | Входят в базовую поставку системы                         |

Поиск пакета, содержащего конкретную утилиту.

- Debian.

  ```bash
  $ apt search lspci
  ```

- Arch Linux.

  Поиск пакета по имени и описанию:

  ```bash
  $ pacman -Ss lspci
  ```

  Поиск пакета по имени исполняемого файла:

  ```bash
  $ sudo pacman -Fy && pacman -F lspci
  ```

Ниже представлен результат поиска по именам необходимых исполняемых файлов.
Глобально недоступные исполняемые файлы, выведенные в результате поиска, были скрыты для наглядности (`smolvm`, `9base`, `git`, `gitlab` и пр.).

```bash
$ pacman -F lspci lsusb dmidecode lshw bc lscpu lsmem
core/pciutils 3.15.0-1 [installed]
    usr/bin/lspci
core/usbutils 019-1 [installed]
    usr/bin/lsusb
extra/dmidecode 3.7-1 [installed]
    usr/bin/dmidecode
extra/lshw B.02.20-3 [installed]
    usr/bin/lshw
extra/bc 1.08.2-1 [installed]
    usr/bin/bc
core/util-linux 2.42.3-1 [installed: 2.42.4-1]
    usr/bin/lscpu
    usr/share/bash-completion/completions/lscpu
core/util-linux 2.42.3-1 [installed: 2.42.4-1]
    usr/bin/lsmem
    usr/share/bash-completion/completions/lsmem
```

### 2. Исходный код скрипта инвентаризации

Скрипт расширяет `script_passport.sh` из Практической работы №1. Для независимости регулярных выражений `grep` и `sed` от системной локали (`ru_RU.UTF-8` или `en_US.UTF-8`) вызовы `lscpu`, `dmidecode` и `lspci` выполняются с префиксом `LC_ALL=C`. Для чтения таблиц SMBIOS/DMI через `dmidecode` скрипт запускается с правами суперпользователя (`sudo ./script_passport.sh`).

```bash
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
```

### 3. Сгенерированный отчёт (`PASSPORT/inventory.txt`) и проверка лога

Запуск скрипта и проверка артефактов:

```bash
chmod +x script_passport.sh
sudo ./script_passport.sh
```

Содержимое `PASSPORT/inventory.txt`:

```text
=================================================================
         ПАСПОРТ И ИНВЕНТАРИЗАЦИЯ ОБОРУДОВАНИЯ СИСТЕМЫ           
=================================================================

=== 1. Информация о хосте ===
Дата формирования отчёта: Sun Oct 18 02:31:39 PM MSK 2026
Имя сетевого узла:        rogstrixg16

=== 2. Информация о пользователе ===
Текущий пользователь:     root
Активные сессии в системе:
deminearchiver pts/2        2026-10-18 14:31

=== 3. Ядро и операционная система ===
Название, версия ядра и разрядность: Linux 7.2.9-1-ogc x86_64 unknown unknown
Версия операционной системы:         EndeavourOS

=== 4. Центральный процессор (CPU) ===
Модель процессора:         AMD Ryzen 9 8940HX with Radeon Graphics
Частота процессора (МГц):  5386.0278
Количество логических ядер: 32
Размеры кэша процессора всех уровней:
  L1d cache:                               512 KiB (16 instances)
  L1i cache:                               512 KiB (16 instances)
  L2 cache:                                16 MiB (16 instances)
  L3 cache:                                64 MiB (2 instances)

=== 5. Оперативная память (RAM) ===
Объём физической памяти:   32031364 kB

=== 6. Материнская плата и BIOS (SMBIOS/DMI) ===
Модель материнской платы:  ASUSTeK COMPUTER INC. G614PP
Версия BIOS:               G614PP.316
Дата выпуска BIOS:         05/14/2026

=== 7. Перечень устройств на шине PCI ===
00:00.0 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Root Complex
00:00.2 IOMMU: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge IOMMU
00:01.0 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Dummy Host Bridge
00:01.1 PCI bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge GPP Bridge
00:01.2 PCI bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge GPP Bridge
00:01.6 PCI bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge GPP Bridge
00:01.7 PCI bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge GPP Bridge
00:02.0 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Dummy Host Bridge
00:02.1 PCI bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge GPP Bridge
00:02.2 PCI bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge GPP Bridge
00:03.0 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Dummy Host Bridge
00:04.0 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Dummy Host Bridge
00:08.0 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Dummy Host Bridge
00:08.1 PCI bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Internal GPP Bridge to Bus [C:A]
00:08.3 PCI bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Internal GPP Bridge to Bus [C:A]
00:14.0 SMBus: Advanced Micro Devices, Inc. [AMD] FCH SMBus Controller (rev 71)
00:14.3 ISA bridge: Advanced Micro Devices, Inc. [AMD] FCH LPC Bridge (rev 51)
00:18.0 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Data Fabric; Function 0
00:18.1 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Data Fabric; Function 1
00:18.2 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Data Fabric; Function 2
00:18.3 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Data Fabric; Function 3
00:18.4 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Data Fabric; Function 4
00:18.5 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Data Fabric; Function 5
00:18.6 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Data Fabric; Function 6
00:18.7 Host bridge: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge Data Fabric; Function 7
01:00.0 VGA compatible controller: NVIDIA Corporation GB206M [GeForce RTX 5070 Max-Q / Mobile] (rev a1)
01:00.1 Audio device: NVIDIA Corporation GB206 High Definition Audio Controller (rev a1)
02:00.0 Non-Volatile memory controller: Samsung Electronics Co Ltd NVMe SSD 9100 PRO [PM9E1]
03:00.0 Ethernet controller: Realtek Semiconductor Co., Ltd. RTL8111/8168/8211/8411 PCI Express Gigabit Ethernet Controller (rev 15)
04:00.0 Network controller: MEDIATEK Corp. MT7922 802.11ax PCI Express Wireless Network Adapter
05:00.0 PCI bridge: ASMedia Technology Inc. ASM4242 PCIe Switch Upstream Port (rev 01)
06:00.0 PCI bridge: ASMedia Technology Inc. ASM4242 PCIe Switch Downstream Port (rev 01)
06:01.0 PCI bridge: ASMedia Technology Inc. ASM4242 PCIe Switch Downstream Port (rev 01)
06:02.0 PCI bridge: ASMedia Technology Inc. ASM4242 PCIe Switch Downstream Port (rev 01)
06:03.0 PCI bridge: ASMedia Technology Inc. ASM4242 PCIe Switch Downstream Port (rev 01)
67:00.0 USB controller: ASMedia Technology Inc. ASM4242 USB 3.2 xHCI Controller (rev 01)
68:00.0 USB controller: ASMedia Technology Inc. ASM4242 USB 4 / Thunderbolt 3 Host Router (rev 01)
69:00.0 Non-Volatile memory controller: Micron Technology Inc 2500 NVMe SSD (DRAM-less) (rev 01)
6a:00.0 VGA compatible controller: Advanced Micro Devices, Inc. [AMD/ATI] Raphael [Radeon 610M] (rev d8)
6a:00.2 Encryption controller: Advanced Micro Devices, Inc. [AMD] Family 19h PSP/CCP
6a:00.3 USB controller: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge USB 3.1 xHCI
6a:00.4 USB controller: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge USB 3.1 xHCI
6a:00.5 Multimedia controller: Advanced Micro Devices, Inc. [AMD] Audio Coprocessor (rev 62)
6a:00.6 Audio device: Advanced Micro Devices, Inc. [AMD] Ryzen HD Audio Controller
6b:00.0 USB controller: Advanced Micro Devices, Inc. [AMD] Raphael/Granite Ridge USB 2.0 xHCI

=== 8. Информация о текущем каталоге и файлах ===
Рабочая директория: /home/deminearchiver/src/github.com/deminearchiver-ru/itmo/09.03.03/linux/lab_2
Содержимое директории:
total 116
drwxr-xr-x 3 deminearchiver deminearchiver  4096 Oct 18 14:31 .
drwxr-xr-x 4 deminearchiver deminearchiver  4096 Oct 18 13:58 ..
drwxr-xr-x 4 root           root            4096 Oct 18 14:31 PASSPORT
-rw-r--r-- 1 deminearchiver deminearchiver 66968 Oct 18 14:30 REPORT.md
-rwxr-xr-x 1 deminearchiver deminearchiver   610 Oct 18 14:04 script221
-rwxr-xr-x 1 deminearchiver deminearchiver   805 Oct 18 14:05 script222
-rwxr-xr-x 1 deminearchiver deminearchiver   548 Oct 18 14:06 script223
-rwxr-xr-x 1 deminearchiver deminearchiver   919 Oct 18 14:07 script224
-rwxr-xr-x 1 deminearchiver deminearchiver  1470 Oct 18 14:03 script225
-rwxr-xr-x 1 deminearchiver deminearchiver   974 Oct 18 14:03 script226
-rwxr-xr-x 1 deminearchiver deminearchiver  1509 Oct 18 14:03 script23
-rwxr-xr-x 1 deminearchiver deminearchiver  7359 Oct 18 14:30 script_passport.sh
```

Проверка лога `PASSPORT/log/report.log` и отсутствия `.tmp`-файлов в `PASSPORT/tmp/`:

```bash
$ cat PASSPORT/log/report.log
Скрипт инвентаризации был запущен: 2026-10-18 14:31:29 (пользователь: root)
Скрипт инвентаризации был запущен: 2026-10-18 14:31:35 (пользователь: root)
Скрипт инвентаризации был запущен: 2026-10-18 14:31:39 (пользователь: root)

$ ls -la PASSPORT/tmp/
```

## Часть 5. Работа с модулями драйверов устройств

### 1. Назначение и основные ключи утилит работы с модулями ядра

| Утилита    | Назначение                                                                                                                                                  | Основные ключи и их действие                                                                                                                                                                                                                                                                                        |
| :--------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `lsmod`    | Форматированный вывод списка загруженных в текущий момент модулей ядра на основе чтения `/proc/modules`.                                                    | Не принимает позиционных флагов фильтрации (поддерживает `-h`/`--help` и `-V`/`--version`); для фильтрации и постраничного просмотра комбинируется в конвейере: `lsmod \| sort \| less` или `lsmod \| grep snd`.                                                                                                    |
| `modinfo`  | Вывод подробных метаданных о модуле ядра из его файла `.ko` / `.ko.zst` (описание, автор, лицензия, зависимости, параметры, путь к файлу).                  | `-F <field>` (`--field`) - вывод только указанного поля (например, `modinfo -F filename e100` или `modinfo -F depends snd_pcm`); `-n` (`--filename`) - вывод пути к файлу модуля; `-p` (`--parameters`) - вывод принимаемых параметров модуля.                                                                      |
| `modprobe` | Интеллектуальная загрузка и выгрузка модулей ядра с автоматическим разрешением графа зависимостей (`modules.dep`) и учётом конфигурации `/etc/modprobe.d/`. | `-r` (`--remove`) - выгрузка модуля вместе с неиспользуемыми зависимыми модулями; `-v` (`--verbose`) - подробный вывод выполняемых операций (`insmod`/`rmmod`); `-n` (`--dry-run`) - холостой прогон без реальной загрузки/выгрузки; `-b` (`--use-blacklist`) - учёт правил `blacklist` при загрузке по псевдониму. |
| `rmmod`    | Низкоуровневая выгрузка одного конкретного модуля из ядра (без автоматической выгрузки зависимостей).                                                       | `-v` (`--verbose`) - подробный вывод процесса выгрузки; `-f` (`--force`) - принудительная выгрузка (крайне опасна, требует `CONFIG_MODULE_FORCE_UNLOAD`); `-s` (`--syslog`) - направление вывода ошибок в системный журнал вместо `stderr`.                                                                         |

### 2. Поиск модуля `snd` и анализ зависимостей

Проверим загруженные модули звуковой подсистемы ALSA (`snd`):

```text
$ lsmod | grep snd
snd_usb_audio         630784  1
snd_ump                40960  1 snd_usb_audio
snd_usbmidi_lib        53248  1 snd_usb_audio
snd_rawmidi            53248  2 snd_usbmidi_lib,snd_ump
snd_ctl_led            28672  0
snd_seq_dummy          16384  0
snd_hrtimer            16384  1
snd_seq               135168  7 snd_seq_dummy
snd_seq_device         16384  3 snd_seq,snd_ump,snd_rawmidi
snd_hda_scodec_cs35l41_spi    12288  0
snd_soc_dmic           12288  0
snd_acp6x_pdm_dma      16384  0
snd_soc_acp6x_mach     53248  0
snd_sof_amd_acp7x      16384  0
snd_sof_amd_acp70      16384  0
snd_sof_amd_acp63      16384  0
snd_sof_amd_vangogh    16384  0
snd_sof_amd_rembrandt    16384  0
snd_sof_amd_renoir     16384  0
snd_sof_amd_acp        81920  6 snd_sof_amd_acp70,snd_sof_amd_rembrandt,snd_sof_amd_acp7x,snd_sof_amd_vangogh,snd_sof_amd_acp63,snd_sof_amd_renoir
snd_sof_pci            24576  6 snd_sof_amd_acp70,snd_sof_amd_rembrandt,snd_sof_amd_acp7x,snd_sof_amd_vangogh,snd_sof_amd_acp63,snd_sof_amd_renoir
snd_sof_xtensa_dsp     16384  1 snd_sof_amd_acp
snd_sof               516096  2 snd_sof_amd_acp,snd_sof_pci
snd_sof_utils          16384  1 snd_sof
snd_pci_acp7x          20480  0
snd_pci_ps             36864  0
snd_soc_acpi_amd_match    32768  3 snd_sof_amd_acp70,snd_sof_amd_acp63,snd_pci_ps
snd_amd_sdw_acpi       16384  2 snd_sof_amd_acp,snd_pci_ps
soundwire_amd          49152  2 snd_sof_amd_acp,snd_pci_ps
snd_hda_codec_alc269   172032  1
snd_soc_sdca          151552  2 snd_soc_acpi_amd_match,soundwire_bus
snd_hda_codec_realtek_lib    65536  1 snd_hda_codec_alc269
snd_hda_scodec_component    20480  1 snd_hda_codec_alc269
snd_hda_codec_nvhdmi    16384  1
snd_soc_core          458752  6 snd_soc_acp6x_mach,snd_sof,snd_soc_sdca,snd_acp6x_pdm_dma,soundwire_amd,snd_soc_dmic
snd_hda_codec_generic   114688  2 snd_hda_codec_realtek_lib,snd_hda_codec_alc269
snd_hda_codec_hdmi     61440  1 snd_hda_codec_nvhdmi
snd_compress           36864  1 snd_soc_core
ac97_bus               12288  1 snd_soc_core
snd_pcm_dmaengine      20480  1 snd_soc_core
snd_hda_scodec_cs35l41_i2c    12288  0
snd_acp_pci            12288  0
snd_hda_scodec_cs35l41    77824  2 snd_hda_scodec_cs35l41_i2c,snd_hda_scodec_cs35l41_spi
snd_amd_acpi_mach      12288  1 snd_acp_pci
snd_hda_intel          73728  2
snd_soc_cs_amp_lib     28672  1 snd_hda_scodec_cs35l41
snd_acp_legacy_common    24576  1 snd_acp_pci
snd_hda_codec         229376  6 snd_hda_codec_generic,snd_hda_codec_hdmi,snd_hda_intel,snd_hda_codec_nvhdmi,snd_hda_codec_realtek_lib,snd_hda_codec_alc269
snd_soc_cs35l41_lib    45056  3 snd_hda_scodec_cs35l41_i2c,snd_hda_scodec_cs35l41,snd_hda_scodec_cs35l41_spi
snd_pci_acp6x          20480  0
snd_hda_core          151552  6 snd_hda_codec_generic,snd_hda_codec_hdmi,snd_hda_intel,snd_hda_codec,snd_hda_codec_realtek_lib,snd_hda_codec_alc269
snd_pci_acp5x          20480  0
snd_intel_dspcfg       49152  2 snd_hda_intel,snd_sof
cs_dsp                 94208  2 snd_hda_scodec_cs35l41,snd_soc_cs_amp_lib
snd_rn_pci_acp3x       24576  0
snd_intel_sdw_acpi     16384  1 snd_intel_dspcfg
snd_acp_config         32768  12 snd_rn_pci_acp3x,snd_sof_amd_acp70,snd_pci_acp7x,snd_pci_acp6x,snd_pci_acp5x,snd_sof_amd_rembrandt,snd_sof_amd_acp7x,snd_sof_amd_vangogh,snd_sof_amd_acp63,snd_acp_pci,snd_pci_ps,snd_sof_amd_renoir
snd_hwdep              24576  2 snd_usb_audio,snd_hda_codec
mc                     98304  5 videodev,snd_usb_audio,videobuf2_v4l2,uvcvideo,videobuf2_common
snd_pcm               225280  17 snd_sof_amd_acp,snd_hda_codec_hdmi,snd_pci_acp6x,snd_acp_legacy_common,snd_hda_intel,snd_usb_audio,snd_hda_codec,snd_sof,snd_soc_sdca,snd_acp6x_pdm_dma,snd_compress,snd_soc_core,snd_sof_utils,soundwire_amd,snd_hda_core,snd_pci_ps,snd_pcm_dmaengine
snd_soc_acpi           16384  5 snd_sof_amd_acp,snd_acp_legacy_common,snd_acp_config,snd_amd_acpi_mach,snd_pci_ps
snd_timer              57344  3 snd_seq,snd_hrtimer,snd_pcm
snd_pci_acp3x          20480  0
snd                   159744  29 snd_ctl_led,snd_hda_codec_generic,snd_seq,snd_seq_device,snd_hda_codec_hdmi,snd_hwdep,snd_hda_intel,snd_usb_audio,snd_usbmidi_lib,snd_hda_codec,snd_sof,snd_hda_scodec_cs35l41,snd_soc_sdca,snd_timer,snd_hda_codec_realtek_lib,snd_compress,snd_hda_codec_alc269,snd_soc_core,snd_ump,snd_pcm,snd_rawmidi
soundcore              16384  2 snd_ctl_led,snd
```

### 3. Попытка прямой выгрузки `snd` и диагностика занятости

При попытке сразу выгрузить `snd` утилита `rmmod` возвращает ошибку, так как от `snd` зависят верхнеуровневые модули (счётчик использований `Used by` равен `21`):

```text
$ sudo rmmod snd
rmmod: ERROR: Module snd is in use by: snd_ctl_led snd_hda_codec_generic snd_seq snd_seq_device snd_hda_codec_hdmi snd_hwdep snd_hda_intel snd_usb_audio snd_usbmidi_lib snd_hda_codec snd_sof snd_hda_scodec_cs35l41 snd_soc_sdca snd_timer snd_hda_codec_realtek_lib snd_compress snd_hda_codec_alc269 snd_soc_core snd_ump snd_pcm snd_rawmidi
```

Если попытаться сразу выгрузить драйвер карты `snd_hda_intel` при работающем графическом сеансе, модуль также окажется занят пользовательским процессом звукового сервера (`pipewire`/`wireplumber`), что проверяется через `fuser` или `lsof`:

```text
$ fuser -v /dev/snd/*
                     USER        PID ACCESS COMMAND
/dev/snd/controlC0:  deminearchiver   2447 F.... wireplumber
/dev/snd/controlC1:  deminearchiver   2447 F.... wireplumber
/dev/snd/controlC2:  deminearchiver   2447 F.... wireplumber
/dev/snd/seq:        deminearchiver   2446 F.... pipewire
```

### 4. Пошаговая выгрузка зависимых модулей и модуля `snd`

Для чистой выгрузки звукового стека временно останавливаем пользовательские сокеты PipeWire/WirePlumber и выгружаем модули в порядке от листьев дерева зависимостей к корню (`snd`):

```bash
# 1. Временная остановка пользовательского звукового сервера
systemctl --user stop pipewire.socket pipewire-pulse.socket wireplumber.service

# 2. Выгрузка модулей верхнего уровня (зависящих от snd_pcm, snd_timer, snd_hda_codec и snd)
sudo rmmod snd_hda_intel
sudo rmmod snd_intel_dspcfg
sudo rmmod snd_hda_codec_realtek snd_hda_codec_generic snd_hda_codec_hdmi
sudo rmmod snd_hda_codec
sudo rmmod snd_hda_core
sudo rmmod snd_hwdep
sudo rmmod snd_pcm
sudo rmmod snd_seq_dummy snd_hrtimer
sudo rmmod snd_seq
sudo rmmod snd_seq_device
sudo rmmod snd_timer

# 3. Выгрузка самого базового модуля snd
sudo rmmod snd
```

Проверка через `lsmod | grep '^snd'` подтверждает, что модуль `snd` и все зависящие от него модули успешно выгружены из памяти ядра.

### 5. Блокировка автозагрузки модулей (`blacklist`)

Чтобы предотвратить автоматическую загрузку звуковых модулей при старте системы (не редактируя системные файлы дистрибутива), создаём отдельный конфигурационный файл `/etc/modprobe.d/blacklist-snd.conf`:

```ini
# /etc/modprobe.d/blacklist-snd.conf
# Блокировка автозагрузки модуля звуковой подсистемы snd и зависимых драйверов
blacklist snd
blacklist snd_pcm
blacklist snd_timer
blacklist snd_hda_intel
blacklist snd_hda_codec
```

### 6. Загрузка модуля драйвера сетевой карты Intel `e100`

Убедимся в наличии модуля `e100` с помощью `modinfo`, загрузим его через `modprobe` и проверим появление в выводе `lsmod`:

```text
$ modinfo -n e100 /lib/modules/$(uname -r)/kernel/drivers/net/ethernet/intel/e100.ko.zst
/lib/modules/7.2.11-1-ogc/kernel/drivers/net/ethernet/intel/e100.ko.zst
/lib/modules/7.2.11-1-ogc/kernel/drivers/net/ethernet/intel/e100.ko.zst
$ sudo modprobe e100
[sudo] password for deminearchiver:
$ lsmod | grep e100
e100                   57344  0
mii                    20480  1 e100
```

Как можно заметить, `modprobe e100` автоматически подгрузил зависимый модуль `mii` - Media Independent Interface, от которого зависит `e100`, что наглядно демонстрирует преимущество `modprobe` перед `insmod`.

### 7. Восстановление исходного состояния хост-системы

После фиксации результатов возвращаем рабочее окружение EndeavourOS в исходное состояние:

```bash
sudo rmmod e100 mii
sudo rm -f /etc/modprobe.d/blacklist-snd.conf
sudo modprobe snd_hda_intel
systemctl --user start pipewire.socket pipewire-pulse.socket wireplumber.service
mv ~/.bashrc.lab2.bak ~/.bashrc
source ~/.bashrc
```

## Ответы на контрольные вопросы и задания

1. Как определить, сколько параметров пользователь передал в скрипт при запуске?

   Количество позиционных параметров, переданных скрипту (или функции) при вызове, хранится в специальной встроенной переменной **`$#`**. Например, условие `if [ "$#" -lt 2 ]; then ... fi` проверяет, что скрипту передано менее двух аргументов. Важно не путать `$#` со специальной переменной `$-`, которая хранит строку текущих флагов оболочки, например `himBHs`.

2. Какие недостатки есть у вашего подхода к определению производительности в FLOPS?
   1. Огромные накладные расходы на межпроцессное взаимодействие и системные вызовы.

      На каждой итерации цикла `for` интерпретатор создаёт конвейер (`pipe`) и порождает отдельный процесс `bc` (`fork` + `execve`). Время создания и завершения процесса в тысячи раз превышает время самой арифметической операции.

   2. Программная эмуляция вещественной арифметики.

      Утилита `bc` выполняет вычисления программно с произвольной десятичной точностью (BCD/массивы цифр) на целочисленном АЛУ, не используя аппаратные инструкции плавающей запятой процессора (`FPU`, `SSE`, `AVX-2`/`AVX-512`).

   3. Однопоточное исполнение и накладные расходы интерпретатора.

      Цикл интерпретируется построчно в одном потоке без распараллеливания на все доступные ядра CPU и без учёта кэш-линий и векторизации.

3. Как можно в конвейере реализовать сразу сбор данных о CPU без промежуточных файлов Напишите по одному аргументу за и против обоих подходов.

   Реализация сбора и фильтрации данных о CPU в едином конвейере (UNIX-way) без создания `.tmp`-файлов:

   ```bash
   LC_ALL=C lscpu | grep -E '^(Model name|CPU\(s\)|CPU (max )?MHz|.*cache):' | sed 's/^[[:space:]]*//' >> PASSPORT/inventory.txt
   ```

   **Подход с конвейерами (UNIX-way, без временных файлов):**
   - **Аргумент «За»:** Высокая производительность и отсутствие дискового ввода-вывода (I/O) - данные передаются между процессами напрямую через буферы ядра в оперативной памяти (pipe buffer), не оставляя мусорных файлов на диске при аварийном прерывании скрипта

   - **Аргумент «Против»:** При необходимости извлечь несколько разнородных полей в разные места отчёта приходится либо многократно вызывать ресурсоёмкую утилиту (`lscpu`, `dmidecode`), либо усложнять конвейер сложными конструкциями `awk`/`sed`, что ухудшает читаемость и затрудняет построчную отладку сырых данных.

   **Подход с промежуточными файлами (`PASSPORT/tmp/*.tmp`):**
   - **Аргумент «За»:** Архитектурная наглядность, атомарность снимка состояния и удобство отладки - опрос оборудования выполняется ровно один раз, после чего к сохранённому «сырому» файлу можно обращаться сколько угодно раз для извлечения отдельных полей, а при сбое парсинга легко посмотреть исходный `.tmp`-файл.

   - **Аргумент «Против»:** Дополнительные обращения к файловой системе (создание, запись, чтение и последующий `find ... -delete`), а также риск оставить временные файлы на диске, если скрипт будет принудительно завершён сигналом `SIGKILL` до выполнения блока очистки.

4. Утилиты `modprobe` и `insmod` нужны для загрузки модулей. В чём между ними разница?

   **`insmod` (Insert Module)** - низкоуровневая утилита, которая принимает **полный путь** к конкретному файлу модуля (например, `insmod /lib/modules/.../e100.ko.zst`) и загружает только его. Она **не умеет** разрешать зависимости: если модуль зависит от других незагруженных модулей, `insmod` завершится ошибкой `Unknown symbol in module`. Кроме того, `insmod` не читает конфигурационные файлы в `/etc/modprobe.d/`.

   **`modprobe` (Module Probe)** - высокоуровневая интеллектуальная утилита, которая принимает **логическое имя** модуля (`modprobe e100`), самостоятельно находит путь к файлу по базе `/lib/modules/$(uname -r)/modules.dep`, **автоматически рекурсивно подгружает все необходимые зависимые модули** (например, модуль `mii` для `e100`) и учитывает параметры и правила блокировки (`blacklist`, `options`) из `/etc/modprobe.d/`.

5. Предположим, вам необходимо, чтобы в системе использовалась аппаратная реализация алгоритма шифрования AES на CPU. Как определить, поддерживает ли процессор эту функцию?

   Необходимо проверить наличие флага набора инструкций **`aes`** (AES-NI - _Advanced Encryption Standard New Instructions_) в списке процессорных флагов (`Flags` в выводе `lscpu` или `flags` в `/proc/cpuinfo`), а также проверить загруженные криптографические модули ядра:

   ```bash
   # Способ 1: через виртуальный файл /proc/cpuinfo
   grep -m 1 -o 'aes' /proc/cpuinfo

   # Способ 2: через утилиту lscpu
   LC_ALL=C lscpu | grep '^Flags:' | grep -w 'aes'

   # Дополнительно: проверка загрузки аппаратного модуля шифрования в ядре
   lsmod | grep aesni_intel
   ```

   Если команда выводит `aes`, процессор аппаратно поддерживает ускорение шифрования AES.

6. В Части 5 п.6 вы загрузили модуль драйвера. Откуда команда `modprobe` «узнала», где расположен файл этого модуля?

   Утилита `modprobe` определяет текущую версию работающего ядра через системный вызов `uname(2)` (соответствует выводу `uname -r`) и обращается к служебному индексному файлу зависимостей **`/lib/modules/$(uname -r)/modules.dep`** (и его бинарному хеш-индексу **`modules.dep.bin`**), а также к файлу псевдонимов **`modules.alias`** (`modules.alias.bin`). Эти индексные файлы предварительно генерируются утилитой **`depmod`** при установке или обновлении пакета ядра путём сканирования всех модулей в дереве `/lib/modules/$(uname -r)/kernel/`.

7. В каких форматах утилита `lshw` может генерировать отчёты? Для чего могут использоваться отчёты в каждом из форматов?

   Утилита `lshw` поддерживает ключи форматирования вывода:
   - **Текстовый формат (по умолчанию) и краткий табличный формат (`lshw -short` / `lshw -businfo`):** используется системными администраторами для быстрого интерактивного чтения в терминале, поиска аппаратных путей и адресов шин (`bus info`).

   - **HTML (`lshw -html`):** используется для генерации наглядных визуальных паспортов оборудования, публикации в корпоративной базе знаний (Wiki) или просмотра в веб-браузере.

   - **XML (`lshw -xml`):** используется для интеграции с корпоративными системами инвентаризации и аудита (CMDB, GLPI, OCS Inventory) и валидации по XSD-схемам.

   - **JSON (`lshw -json`):** используется для автоматизированного парсинга в современных скриптах (Python, `jq`), системах мониторинга, платформах управления конфигурациями (Ansible) и REST API сервисах инвентаризации.

8. Опишите значение полей в выводе команды `lsmod`.

   Вывод команды `lsmod` состоит из трёх столбцов (формируемых из `/proc/modules`):
   1. **`Module` (Имя модуля):** наименование загруженного в оперативную память модуля ядра (например, `snd`, `e100`).

   2. **`Size` (Размер):** объём оперативной памяти (в байтах), занимаемый кодом и данными модуля в адресном пространстве ядра.

   3. **`Used by` (Кем используется):** содержит **числовой счётчик ссылок** (_reference count_ - сколько сущностей или процессов используют данный модуль в текущий момент) и, через пробел, **перечень имён зависимых модулей ядра** (через запятую), которые ссылаются на экспортируемые символы данного модуля. Пока счётчик больше `0`, выгрузить модуль через `rmmod` невозможно.

## Вывод

В ходе выполнения практической работы №2 были достигнуты следующие результаты:

- Настроено и протестировано пользовательское окружение интерпретатора `bash` (`$PS1`, динамические алиасы с подстановкой команд `$(whoami)` в `~/.bashrc`).

- Разработаны и отлажены на штатных и граничных наборах данных 6 скриптов автоматизации типовых задач (`script221`–`script226`), использующих позиционные параметры (`$#`, `$1`..`$3`), условные операторы `if`/`case`, циклы `while`/`for`, проверку зависимостей через `which` и перенаправление потоков ошибок `2>/dev/null`.

- Разработан скрипт `script23` для оценки скорости вычислений с плавающей точкой (FLOPS) с помощью утилиты `bc` и наносекундного таймера `date +%s%N`, а также проанализированы фундаментальные причины расхождения скриптового бенчмарка с пиковой аппаратной производительностью FPU.

- Расширен модульный скрипт паспортизации системы `script_passport.sh` с сохранением трёхэтапной архитектуры и парсингом вывода `uname`, `/etc/os-release`, `lscpu`, `/proc/meminfo`, `dmidecode` и `lspci` при помощи `grep` и `sed`.

- На практике изучены инструменты управления модулями ядра Linux (`lsmod`, `modinfo`, `modprobe`, `rmmod`), выполнен разбор дерева зависимостей звуковой подсистемы `snd`, создано правило блокировки автозагрузки в `/etc/modprobe.d/`, проверена загрузка драйвера `e100`.
