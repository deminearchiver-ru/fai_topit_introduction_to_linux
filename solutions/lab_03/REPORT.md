# Отчёт по практической работе №3: "Подсистема безопасности Linux: пользователи, права, SSH, процессы"

## Цель работы

Освоить базовые механизмы безопасности Linux: учётные записи и группы, права на файлы и каталоги, удалённый доступ по SSH (по паролю и по ключам), повышение привилегий через `su` и `sudo`; научиться наблюдать за процессами (`PID`, `PPID`, `htop`) и запускать их в фоне; развить навыки программирования на `bash`, доработав скрипт инвентаризации с оформлением повторяющихся фрагментов в виде функций.

## Ход работы

### Часть 1. Стенд и подключение по паролю

#### Выполнение

1. Проверка статуса и прослушиваемых портов SSH-сервера (`systemctl status ssh ssh.socket` и `ss -ltnp`). Пакет `openssh-server` установлен, порт `22` прослушивается сокетом `ssh.socket` с передачей службе `ssh.service`:

   ```text
   $ systemctl status ssh ssh.socket --no-pager
   ● ssh.service - OpenBSD Secure Shell server
        Loaded: loaded (/usr/lib/systemd/system/ssh.service; disabled; preset: enabled)
        Active: active (running) since Mon 2026-11-30 14:14:00 MSK; 13min ago
   TriggeredBy: ● ssh.socket
      Main PID: 3692 (sshd)
        CGroup: /system.slice/ssh.service
                └─3692 "sshd: /usr/sbin/sshd -D [listener] 0 of 10-100 startups"

   ● ssh.socket - OpenBSD Secure Shell server socket
        Loaded: loaded (/usr/lib/systemd/system/ssh.socket; enabled; preset: enabled)
        Active: active (running) since Mon 2026-11-30 14:12:57 MSK; 14min ago
        Listen: 0.0.0.0:22 (Stream)
                [::]:22 (Stream)

   $ ss -ltnp | grep -E 'State|:22\b'
   State  Recv-Q Send-Q Local Address:Port Peer Address:PortProcess
   LISTEN 0      4096         0.0.0.0:22        0.0.0.0:*    users:(("sshd",pid=3692,fd=3),("systemd",pid=1,fd=476))
   LISTEN 0      4096            [::]:22           [::]:*    users:(("sshd",pid=3692,fd=4),("systemd",pid=1,fd=477))
   ```

2. Создание учётной записи студента `svv-1` командой `adduser svv-1` (а также задание пароля учётной записи `root` для последующей проверки входа по паролю):

   ```text
   $ sudo adduser svv-1
   New password:
   Retype new password:
   passwd: password updated successfully
   Changing the user information for svv-1
   Enter the new value, or press ENTER for the default
           Full Name []:
           Room Number []:
           Work Phone []:
           Home Phone []:
           Other []:
   Is the information correct? [Y/n] y

   $ id svv-1 && getent passwd svv-1
   uid=1001(svv-1) gid=1001(svv-1) groups=1001(svv-1),100(users)
   svv-1:x:1001:1001:,,,:/home/svv-1:/bin/bash
   ```

3. Настройка проброса порта виртуальной машины: `127.0.0.1:2221` (основная ОС) -> `22` (гостевая ОС).

4. Редактирование `/etc/ssh/sshd_config` (каталог `/etc/ssh/sshd_config.d/` пуст) для задания параметров `PermitRootLogin yes`, `MaxAuthTries 2` и `LoginGraceTime 30`:

   ```diff
   --- /root/sshd_config.orig
   +++ /etc/ssh/sshd_config
   @@ -50,10 +50,10 @@

    # Authentication:

   -#LoginGraceTime 2m
   -#PermitRootLogin prohibit-password
   +LoginGraceTime 30
   +PermitRootLogin yes
    #StrictModes yes
   -#MaxAuthTries 6
   +MaxAuthTries 2
    #MaxSessions 10
   ```

5. Проверка синтаксиса (`sshd -t`), эффективной конфигурации (`sshd -T`) и перезапуск службы `ssh`:

   ```text
   # sshd -t
   # sshd -T | grep -E '^(permitrootlogin|maxauthtries|logingracetime) '
   logingracetime 30
   maxauthtries 2
   permitrootlogin yes

   # systemctl daemon-reload && systemctl restart ssh
   # systemctl status ssh --no-pager | head -n 16
   ● ssh.service - OpenBSD Secure Shell server
        Loaded: loaded (/usr/lib/systemd/system/ssh.service; disabled; preset: enabled)
        Active: active (running) since Mon 2026-11-30 14:27:34 MSK; 16ms ago
   TriggeredBy: ● ssh.socket
       Process: 17660 ExecStartPre=/usr/sbin/sshd -t (code=exited, status=0/SUCCESS)
      Main PID: 17662 (sshd)
   ...

   # ss -ltnp | grep -E 'State|:22\b'
   State  Recv-Q Send-Q Local Address:Port Peer Address:PortProcess
   LISTEN 0      4096         0.0.0.0:22        0.0.0.0:*    users:(("sshd",pid=17662,fd=3),("systemd",pid=1,fd=497))
   LISTEN 0      4096            [::]:22           [::]:*    users:(("sshd",pid=17662,fd=4),("systemd",pid=1,fd=498))
   ```

6. Одновременное подключение с хоста в двух сессиях (под `root` и под `svv-1` по паролю) и фиксация отпечатка ключа сервера при первом подключении:

   ```text
   $ ssh -p 2221 root@127.0.0.1
   The authenticity of host '[127.0.0.1]:2221 ([127.0.0.1]:2221)' can't be established.
   ED25519 key fingerprint is: SHA256:2r6UbwzWH/TcHzJCHqxxfJD/5S97WOlt3Z+OJikRUlE
   This key is not known by any other names.
   Are you sure you want to continue connecting (yes/no/[fingerprint])? yes
   Warning: Permanently added '[127.0.0.1]:2221' (ED25519) to the list of known hosts.
   root@127.0.0.1's password:
   Welcome to Ubuntu 26.04.1 LTS (GNU/Linux 7.0.0-38-generic x86_64)
   root@vm:~#

   $ ssh -p 2221 svv-1@127.0.0.1
   svv-1@127.0.0.1's password:
   svv-1@vm:~$ tty && whoami
   /dev/pts/3
   svv-1
   ```

7. Проверка терминалов и сетевых соединений обеих активных SSH-сессий на ВМ (`who`, `w` и `ss -tnp`):

   ```text
   root@vm:~# who
   1000     seat0        2026-11-30 14:12
   1000     tty2         2026-11-30 14:12

   root@vm:~# w
    14:29:08 up 16 min,  4 users,  load average: 0.09, 0.07, 0.03
   USER     TTY      FROM             LOGIN@   IDLE   JCPU   PCPU  WHAT
   svv-1    pts/3    10.0.2.2         14:29    1.00s  0.01s  0.01s -bash
   root     pts/2    10.0.2.2         14:29    2.00s  0.02s  0.01s w
   vm       pts/1    10.0.2.2         14:15    5:48   0.06s  0.06s /bin/bash --login --posix
   vm       tty2     -                14:12   16:12   0.02s  0.02s /usr/libexec/gnome-session-init-worker ubuntu

   root@vm:~# ss -tnp | grep ':22'
   ESTAB 0      0          10.0.2.15:22       10.0.2.2:38602 users:(("sshd-session",pid=19517,fd=9),("sshd-session",pid=19406,fd=9))
   ESTAB 0      0          10.0.2.15:22       10.0.2.2:38606 users:(("sshd-session",pid=19843,fd=9),("sshd-session",pid=19697,fd=9))
   ESTAB 0      0          10.0.2.15:22       10.0.2.2:37836 users:(("sshd-session",pid=4488,fd=9),("sshd-session",pid=4426,fd=9))
   ```

   *(Примечание: при отсутствии legacy-учёта `/var/run/utmp` команда `who` отображает только сессии с привязанным локальным `TTY`, тогда как активные SSH-сессии на псевдотерминалах `pts/2` (`root`) и `pts/3` (`svv-1`) фиксируются в `w` и `ss -tnp`.)*

8. Двустороннее копирование файлов по `scp`:

   ```text
   $ scp -P 2221 host_sample.txt svv-1@127.0.0.1:~/from_host.txt
   svv-1@127.0.0.1's password:
   host_sample.txt                               100%   32   144.8KB/s   00:00

   $ scp -P 2221 svv-1@127.0.0.1:~/from_host.txt ./from_vm.txt
   svv-1@127.0.0.1's password:
   from_host.txt                                 100%   32    72.9KB/s   00:00

   $ cat ./from_vm.txt
   Lab 3 Part 1 SCP transfer check
   ```

### Часть 2. Пользователи и группы

#### Исходный код `script31`

Файл: [script31](script31)

```bash
#!/usr/bin/env bash
# Практическая работа №3. Часть 2.
# Создание пользователей uN с паролями DerParolN.
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "Ошибка: необходимо передать ровно 2 параметра: <количество> <начальный_номер>." >&2
  echo "Использование: $0 <количество> <начальный_номер>" >&2
  exit 1
fi

count="$1"
start="$2"

if ! [[ "$count" =~ ^[1-9][0-9]*$ ]] || ! [[ "$start" =~ ^[0-9]+$ ]]; then
  echo "Ошибка: параметры должны быть целыми числами (количество >= 1, начальный номер >= 0)." >&2
  exit 1
fi

if [ "${EUID:-$(id -u)}" -ne 0 ]; then
  echo "Ошибка: для создания пользователей требуются права root." >&2
  exit 1
fi

for ((i = 0; i < count; i++)); do
  num=$((start + i))
  username="u${num}"
  password="DerParol${num}"

  set +e
  id "$username" >/dev/null 2>&1
  user_exists=$?
  set -e

  if [ "$user_exists" -eq 0 ]; then
    echo "Предупреждение: пользователь '$username' уже существует, пропуск." >&2
    continue
  fi

  useradd -m -s /bin/bash "$username"
  printf '%s:%s\n' "$username" "$password" | chpasswd
  echo "Создан пользователь '$username' (UID: $(id -u "$username"))."
done
```

#### Выполнение

1. Назначение прав на исполнение, проверка отказа при ошибке параметров/прав и создание пользователей `u1`–`u5` с повторным запуском:

   ```text
   # chmod 0755 /home/svv-1/script31
   # /home/svv-1/script31
   Ошибка: необходимо передать ровно 2 параметра: <количество> <начальный_номер>.
   Использование: /home/svv-1/script31 <количество> <начальный_номер>
   exit=1

   # su - svv-1 -c '/home/svv-1/script31 5 1'
   Ошибка: для создания пользователей требуются права root.
   exit=1

   # /home/svv-1/script31 5 1
   Создан пользователь 'u1' (UID: 1002).
   Создан пользователь 'u2' (UID: 1003).
   Создан пользователь 'u3' (UID: 1004).
   Создан пользователь 'u4' (UID: 1005).
   Создан пользователь 'u5' (UID: 1006).

   # /home/svv-1/script31 5 1
   Предупреждение: пользователь 'u1' уже существует, пропуск.
   Предупреждение: пользователь 'u2' уже существует, пропуск.
   Предупреждение: пользователь 'u3' уже существует, пропуск.
   Предупреждение: пользователь 'u4' уже существует, пропуск.
   Предупреждение: пользователь 'u5' уже существует, пропуск.
   ```

2. Создание группы `project`, включение `u1` и `u2` и вывод UID, GID и всех групп обоих пользователей одной командой:

   ```text
   # groupadd project
   # usermod -aG project u1
   # usermod -aG project u2
   # for u in u1 u2; do id "$u"; done
   uid=1002(u1) gid=1002(u1) groups=1002(u1),1007(project)
   uid=1003(u2) gid=1003(u2) groups=1003(u2),1007(project)
   ```

3. Поиск записей в базах через `getent` и сравнение хешей паролей в `/etc/shadow`:

   ```text
   # getent passwd u1 u2 u3 u4 u5
   u1:x:1002:1002::/home/u1:/bin/bash
   u2:x:1003:1003::/home/u2:/bin/bash
   u3:x:1004:1004::/home/u3:/bin/bash
   u4:x:1005:1005::/home/u4:/bin/bash
   u5:x:1006:1006::/home/u5:/bin/bash

   # getent group project u1 u2
   project:x:1007:u1,u2
   u1:x:1002:
   u2:x:1003:

   # grep -E '^u[12]:' /etc/shadow
   u1:$y$j9T$gZf21c4pmW/W1J0aFRqnT1$Bjf09qnQNI5jvYIg9J0xiOwf8ima4FhJzQhsuJE4qdA:20787:0:99999:7:::
   u2:$y$j9T$GAsC2GejMUWA6QUEgO76h.$CJvCrADHSmibsDo0C5XWXvC29CZjswKumGjOdRCr4C2:20787:0:99999:7:::
   ```

   В обоих полях `/etc/shadow` используется префикс `$y$` (`yescrypt`), за которым следуют параметры алгоритма (`j9T`), индивидуальная случайная соль (`gZf21c4pmW/W1J0aFRqnT1` у `u1` и `GAsC2GejMUWA6QUEgO76h.` у `u2`) и итоговый хеш пароля.

   **Назначение полей записи `/etc/passwd` (разделитель `:`):**
   1. **Имя пользователя (логин)** — символьное имя, преобразуемое через NSS в числовой `UID` (например, `u1`).
   2. **Заглушка пароля (`x`)** — указывает, что хеш пароля вынесен в защищённый файл `/etc/shadow`.
   3. **`UID`** — числовой идентификатор пользователя в ядре (обычные пользователи начиная с `1000`).
   4. **`GID`** — числовой идентификатор основной группы пользователя.
   5. **`GECOS`** — справочная информация (полное имя, контактные поля).
   6. **Домашний каталог** — путь к личному каталогу пользователя (`/home/u1`).
   7. **Командная оболочка** — программа, запускаемая при входе в систему (`/bin/bash` или `/usr/sbin/nologin` для служб).

4. Проверка обновления членства в группе на консольном терминале ВМ (`/dev/ttyS0`) под `u3`:

   ```text
   Ubuntu 26.04.1 LTS vm ttyS0

   vm login: u3
   Password:
   u3@vm:~$ tty && id && groups
   /dev/ttyS0
   uid=1004(u3) gid=1004(u3) groups=1004(u3)
   u3

   # Во второй сессии: проверка u1 и добавление u3 в project
   # su - u1 -c 'id'
   uid=1002(u1) gid=1002(u1) groups=1002(u1),1007(project)
   # usermod -aG project u3 && getent group project
   project:x:1007:u1,u2,u3

   # В прежней уже открытой сессии u3 на ttyS0 (БЕЗ перелогина):
   u3@vm:~$ id && groups
   uid=1004(u3) gid=1004(u3) groups=1004(u3)
   u3

   # Выход (exit) и повторный вход под u3 на ttyS0:
   u3@vm:~$ exit
   vm login: u3
   Password:
   u3@vm:~$ tty && id && groups
   /dev/ttyS0
   uid=1004(u3) gid=1004(u3) groups=1004(u3),1007(project)
   u3 project
   ```

   **Причина поведения:** образ пользователя (`UID`, основной `GID` и список дополнительных `GID`) формируется библиотекой NSS в момент аутентификации и инициализации сессии (при `login`/`sshd`), после чего сохраняется в учётных данных процесса в ядре и передаётся потомкам по наследству. Изменения в `/etc/group` не обновляют уже существующие процессы до повторного входа или запуска новой сессии (`su - u3`, `newgrp`).

### Часть 3. Права на файлы и каталоги

#### Настроенная конфигурация каталогов и прав

| Объект | Владелец:Группа | Восьмеричный режим | Символьный режим | Обоснование прав |
| :--- | :--- | :--- | :--- | :--- |
| `/DATA` | `root:project` | `2775` | `drwxrwsr-x` | Владелец `root` и группа `project` имеют `rwx` (создание, изменение, переименование и удаление любых файлов в каталоге); бит `setgid` (`2`) наследует группу `project` для новых файлов (в сочетании с `umask 0002` даёт `rw-rw-r--`); остальные (`o`) имеют `r-x` (чтение и вход без записи). |
| `/DATA/sec1` | `root:root` | `1777` | `drwxrwxrwt` | Запись открыта всем (`rwx` для `u/g/o`), но `sticky bit` (`1`) разрешает удаление и переименование файлов только их владельцу, владельцу каталога или `root` (унаследованный от `/DATA` бит `sgid` явно снят флагом `g-s`). |
| `/DATA/sec2` | `u1:sec2read` | `0750` | `drwxr-x---` | Владелец `u1` имеет полные права `rwx`; группа `sec2read` (`u4`, `u5`) имеет `r-x` (только чтение и проход); все остальные (`---`) не могут даже просмотреть содержимое каталога. Бит `setgid` здесь намеренно **не** ставится (`g-s`), так как при `umask 0002` новые файлы `u1` получали бы группу `sec2read` с правом записи `rw-` для `u4`/`u5`; без `setgid` файлы принадлежат `u1:u1` и `u4`/`u5` читают их через `other` (`r--`) без права изменения. |
| `/DATA/sec3` | `root:root` | `0755` | `drwxr-xr-x` | Разрешает всем пользователям заходить в каталог и запускать расположенный в нём исполняемый файл. |
| `/DATA/sec3/nano` | `u1:root` | `4755` | `-rwsr-xr-x` | Копия ELF-бинарника `/usr/bin/nano` с `suid` (`4`) и владельцем `u1`: процесс получает `EUID=u1` и право изменять файлы в `/DATA/sec2` при запуске любым пользователем (например, `u3`). |

#### Команды настройки и результаты проверок

```bash
# 1. Каталог /DATA
mkdir -p /DATA
chown root:project /DATA
chmod 2775 /DATA

# 2. Каталог /DATA/sec1 (явно снимаем унаследованный от /DATA бит g-s)
mkdir /DATA/sec1
chown root:root /DATA/sec1
chmod g-s,a=rwx,+t /DATA/sec1

# 3. Каталог /DATA/sec2
groupadd sec2read
usermod -aG sec2read u4
usermod -aG sec2read u5
mkdir /DATA/sec2
chown u1:sec2read /DATA/sec2
chmod g-s,u=rwx,g=rx,o= /DATA/sec2

# 4. Каталог /DATA/sec3 и копия nano с SUID (владелец u1)
mkdir /DATA/sec3
chown root:root /DATA/sec3
chmod g-s,u=rwx,go=rx /DATA/sec3
cp -L /usr/bin/nano /DATA/sec3/nano
chown u1:root /DATA/sec3/nano
chmod 4755 /DATA/sec3/nano
```

Результаты проверок разрешённых и запрещённых действий:

```text
# 1. Проверки /DATA (u1, u2 — в project; u4 — вне project)
$ su - u1 -c 'echo "created by u1" > /DATA/f_u1.txt && ls -l /DATA/f_u1.txt'
-rw-rw-r-- 1 u1 project 14 Nov 30 14:31 /DATA/f_u1.txt
$ su - u2 -c 'echo "created by u2" > /DATA/f_u2.txt && echo "u2 edited u1" >> /DATA/f_u1.txt'
$ su - u1 -c 'cat /DATA/f_u1.txt && rm /DATA/f_u2.txt && echo "u1 успешно удалил файл u2 в /DATA"'
created by u1
u2 edited u1
u1 успешно удалил файл u2 в /DATA
$ su - u4 -c 'cat /DATA/f_u1.txt'
created by u1
u2 edited u1
$ su - u4 -c 'touch /DATA/f_u4.txt'
touch: cannot touch '/DATA/f_u4.txt': Permission denied
$ su - u4 -c 'echo "hack" >> /DATA/f_u1.txt'
-bash: line 1: /DATA/f_u1.txt: Permission denied
$ su - u4 -c 'rm /DATA/f_u1.txt'
rm: cannot remove '/DATA/f_u1.txt': Permission denied

# 2. Проверки /DATA/sec1 (sticky bit 1777)
$ su - u1 -c 'echo "secret u1" > /DATA/sec1/u1_file.txt'
$ su - u3 -c 'echo "secret u3" > /DATA/sec1/u3_file.txt'
$ su - u3 -c 'rm /DATA/sec1/u1_file.txt'
rm: cannot remove '/DATA/sec1/u1_file.txt': Operation not permitted
$ su - u3 -c 'mv /DATA/sec1/u1_file.txt /DATA/sec1/renamed.txt'
mv: cannot move '/DATA/sec1/u1_file.txt' to '/DATA/sec1/renamed.txt': Operation not permitted
$ su - u3 -c 'rm /DATA/sec1/u3_file.txt && echo "u3 успешно удалил собственный файл в /DATA/sec1"'
u3 успешно удалил собственный файл в /DATA/sec1

# 3. Проверки /DATA/sec2 (u1 — владелец; u4, u5 — только чтение через sec2read; u3 — нет доступа)
$ su - u1 -c 'echo "initial text in sec2" > /DATA/sec2/note.txt && touch /DATA/sec2/tmp.txt && rm /DATA/sec2/tmp.txt && echo "u1: создание/чтение/удаление успешно"'
u1: создание/чтение/удаление успешно
$ su - u4 -c 'ls -la /DATA/sec2 && cat /DATA/sec2/note.txt'
total 12
drwxr-x--- 2 u1   sec2read 4096 Nov 30 14:31 .
drwxrwsr-x 4 root project  4096 Nov 30 14:31 ..
-rw-rw-r-- 1 u1   u1         21 Nov 30 14:31 note.txt
initial text in sec2
$ su - u4 -c 'touch /DATA/sec2/u4_try.txt'
touch: cannot touch '/DATA/sec2/u4_try.txt': Permission denied
$ su - u5 -c 'cat /DATA/sec2/note.txt'
initial text in sec2
$ su - u5 -c 'echo "fail" >> /DATA/sec2/note.txt'
-bash: line 1: /DATA/sec2/note.txt: Permission denied
$ su - u5 -c 'rm /DATA/sec2/note.txt'
rm: cannot remove '/DATA/sec2/note.txt': Permission denied
$ su - u3 -c 'ls /DATA/sec2'
ls: cannot open directory '/DATA/sec2': Permission denied
$ su - u3 -c 'cat /DATA/sec2/note.txt'
cat: /DATA/sec2/note.txt: Permission denied

# 4. Проверка редактирования /DATA/sec2/note.txt под u3 через /DATA/sec3/nano (SUID u1)
$ su - u3 -c '/DATA/sec3/nano /DATA/sec2/note.txt'
# (в редакторе добавлена строка "added by u3 via suid nano", сохранено Ctrl+O -> Enter -> Ctrl+X)
$ su - u1 -c 'cat /DATA/sec2/note.txt'
initial text in sec2
added by u3 via suid nano
```

Системные файлы с битом `suid` (`find /usr/bin -perm -4000 -ls` и `/usr/bin/passwd`):

```text
# find /usr/bin -perm -4000 -ls | sort
   520369     32 -rwsr-xr-x   1 root     root        31024 Sep 11 20:30 /usr/bin/pkexec
   520684     72 -rwsr-xr-x   1 root     root        72840 Feb  2  2026 /usr/bin/chfn
   520688     48 -rwsr-xr-x   1 root     root        48936 Feb  2  2026 /usr/bin/chsh
   520829     40 -rwsr-xr-x   1 root     root        39376 Mar 21  2026 /usr/bin/fusermount3
   520985     76 -rwsr-xr-x   1 root     root        76328 Feb  2  2026 /usr/bin/gpasswd
   521271    164 -rwsr-xr-x   1 root     root       167000 Jul 11 18:55 /usr/bin/ntfs-3g
   521306     92 -rwsr-xr-x   1 root     root        93640 Feb  2  2026 /usr/bin/passwd
   521811     52 -rwsr-xr-x   1 root     root        51664 Aug 19 17:23 /usr/bin/mount
   521812     40 -rwsr-xr-x   1 root     root        39376 Aug 19 17:23 /usr/bin/umount
   521845     56 -rwsr-xr-x   1 root     root        55760 Aug 19 17:23 /usr/bin/su
   523600    276 -rwsr-xr-x   1 root     root       282080 Oct  6 16:13 /usr/bin/sudo.ws

# ls -l /usr/bin/passwd
-rwsr-xr-x 1 root root 93640 Feb  2  2026 /usr/bin/passwd
```

Итоговый вывод прав и владельцев всех созданных каталогов и файлов:

```text
# ls -ld /DATA /DATA/sec1 /DATA/sec2 /DATA/sec3
drwxrwsr-x 5 root project  4096 Nov 30 14:31 /DATA
drwxrwxrwt 2 root root     4096 Nov 30 14:31 /DATA/sec1
drwxr-x--- 2 u1   sec2read 4096 Nov 30 14:31 /DATA/sec2
drwxr-xr-x 2 root root     4096 Nov 30 14:31 /DATA/sec3

# ls -la /DATA /DATA/sec1 /DATA/sec2 /DATA/sec3
/DATA:
total 24
drwxrwsr-x  5 root project  4096 Nov 30 14:31 .
drwxr-xr-x 21 root root     4096 Nov 30 14:31 ..
-rw-rw-r--  1 u1   project    27 Nov 30 14:31 f_u1.txt
drwxrwxrwt  2 root root     4096 Nov 30 14:31 sec1
drwxr-x---  2 u1   sec2read 4096 Nov 30 14:31 sec2
drwxr-xr-x  2 root root     4096 Nov 30 14:31 sec3

/DATA/sec1:
total 12
drwxrwxrwt 2 root root    4096 Nov 30 14:31 .
drwxrwsr-x 5 root project 4096 Nov 30 14:31 ..
-rw-rw-r-- 1 u1   root      10 Nov 30 14:31 u1_file.txt

/DATA/sec2:
total 12
drwxr-x--- 2 u1   sec2read 4096 Nov 30 14:31 .
drwxrwsr-x 5 root project  4096 Nov 30 14:31 ..
-rw-rw-r-- 1 u1   u1         47 Nov 30 14:31 note.txt

/DATA/sec3:
total 292
drwxr-xr-x 2 root root      4096 Nov 30 14:31 .
drwxrwsr-x 5 root project   4096 Nov 30 14:31 ..
-rwsr-xr-x 1 u1   root    289616 Nov 30 14:31 nano

# stat -c '%n | %a (%A) | owner=%U:%G' /DATA /DATA/sec1 /DATA/sec2 /DATA/sec3 /DATA/sec3/nano
/DATA | 2775 (drwxrwsr-x) | owner=root:project
/DATA/sec1 | 1777 (drwxrwxrwt) | owner=root:root
/DATA/sec2 | 750 (drwxr-x---) | owner=u1:sec2read
/DATA/sec3 | 755 (drwxr-xr-x) | owner=root:root
/DATA/sec3/nano | 4755 (-rwsr-xr-x) | owner=u1:root
```

**Риск при назначении владельцем `/DATA/sec3/nano` пользователя `root`:** любой локальный пользователь при запуске этого `nano` получил бы `EUID=0` (`root`), что позволило бы модифицировать критические системные файлы (`/etc/shadow`, `/etc/sudoers`, `/root/.ssh/authorized_keys`) или запустить командную оболочку с правами суперпользователя прямо из редактора (полная компрометация системы).

### Часть 4. Аутентификация по ключам SSH

#### Выполнение

1. Генерация ключевой пары `ed25519` с парольной фразой (файл ключа `svv1_ed25519`):

   ```text
   $ ssh-keygen -t ed25519 -f svv1_ed25519 -C "svv-1@lab3"
   Generating public/private ed25519 key pair.
   Enter passphrase for "svv1_ed25519" (empty for no passphrase):
   Enter same passphrase again:
   Your identification has been saved in svv1_ed25519
   Your public key has been saved in svv1_ed25519.pub
   The key fingerprint is:
   SHA256:XJKpTWyTKKngJx2G0igb82ZxMIMmTwWwHlcaLjctXac svv-1@lab3

   $ ls -l svv1_ed25519 svv1_ed25519.pub
   -rw------- 1 deminearchiver deminearchiver 444 Nov 30 14:32 svv1_ed25519
   -rw-r--r-- 1 deminearchiver deminearchiver  92 Nov 30 14:32 svv1_ed25519.pub

   $ cat svv1_ed25519.pub
   ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOW1dWbjz6B+5PELetbcQMD7vy/0FSxqgF6hx9bGL6vk svv-1@lab3
   ```

2. Передача открытого ключа на ВМ через `ssh-copy-id` и проверка прав на `~/.ssh` и `~/.ssh/authorized_keys`:

   ```text
   $ ssh-copy-id -i svv1_ed25519.pub -p 2221 svv-1@127.0.0.1
   /usr/bin/ssh-copy-id: INFO: 1 key(s) remain to be installed -- if you are prompted now it is to install the new keys
   svv-1@127.0.0.1's password:
   Number of key(s) added: 1

   $ ssh -i svv1_ed25519 -p 2221 svv-1@127.0.0.1 'ls -ld ~/.ssh; ls -l ~/.ssh/authorized_keys'
   Enter passphrase for key 'svv1_ed25519':
   drwx------ 2 svv-1 svv-1 4096 Nov 30 14:32 /home/svv-1/.ssh
   -rw------- 1 svv-1 svv-1 92 Nov 30 14:32 /home/svv-1/.ssh/authorized_keys
   ```

   **Объяснение прав:** `sshd` (при `StrictModes yes`) требует `700` (`drwx------`) на `~/.ssh` и `600` (`-rw-------`) на `authorized_keys`, чтобы никто, кроме самого владельца, не мог читать или дописывать посторонние открытые ключи в файл авторизации. При более широких правах (например, с записью для группы/остальных) `sshd` отклонит аутентификацию по ключу.

3. Изменение конфигурации `/etc/ssh/sshd_config` (`PermitRootLogin no`, `PubkeyAuthentication yes`, `AuthorizedKeysFile .ssh/authorized_keys`, `PasswordAuthentication no`), проверка `sshd -t` / `sshd -T` и перезапуск `ssh`:

   ```diff
   --- /root/sshd_config.orig
   +++ /etc/ssh/sshd_config
   @@ -50,16 +50,16 @@

    # Authentication:

   -#LoginGraceTime 2m
   -#PermitRootLogin prohibit-password
   +LoginGraceTime 30
   +PermitRootLogin no
    #StrictModes yes
   -#MaxAuthTries 6
   +MaxAuthTries 2
    #MaxSessions 10

   -#PubkeyAuthentication yes
   +PubkeyAuthentication yes

    # Expect .ssh/authorized_keys2 to be disregarded by default in future.
   -#AuthorizedKeysFile .ssh/authorized_keys .ssh/authorized_keys2
   +AuthorizedKeysFile .ssh/authorized_keys

   @@ -75,7 +75,7 @@
    #IgnoreRhosts yes

    # To disable tunneled clear text passwords, change to "no" here!
   -#PasswordAuthentication yes
   +PasswordAuthentication no
   ```

   ```text
   # sshd -t
   # sshd -T | grep -E '^(permitrootlogin|pubkeyauthentication|authorizedkeysfile|passwordauthentication|kbdinteractiveauthentication|maxauthtries|logingracetime) '
   logingracetime 30
   maxauthtries 2
   permitrootlogin no
   pubkeyauthentication yes
   passwordauthentication no
   kbdinteractiveauthentication no
   authorizedkeysfile .ssh/authorized_keys
   # systemctl restart ssh
   ```

4. Проверка входа `svv-1` по ключу, отказа для `root` и отказа входа по паролю (`-o PubkeyAuthentication=no`):

   ```text
   $ ssh -i svv1_ed25519 -p 2221 svv-1@127.0.0.1 'whoami && id'
   Enter passphrase for key 'svv1_ed25519':
   svv-1
   uid=1001(svv-1) gid=1001(svv-1) groups=1001(svv-1),100(users)

   $ ssh -p 2221 root@127.0.0.1 'whoami'
   root@127.0.0.1: Permission denied (publickey).   # rc=255

   $ ssh -o PubkeyAuthentication=no -p 2221 svv-1@127.0.0.1 'whoami'
   svv-1@127.0.0.1: Permission denied (publickey).  # rc=255
   ```

5. Копирование файла `script31` с ВМ на основной компьютер по `scp` с аутентификацией по ключу:

   ```text
   $ scp -i svv1_ed25519 -P 2221 svv-1@127.0.0.1:~/script31 ./solutions/lab_03/script31
   Enter passphrase for key 'svv1_ed25519':
   script31                                      100% 1448     3.3MB/s   00:00
   ```

### Часть 5. `su`, `sudo`, процессы и фоновый запуск

#### Настройка `sudo` и файла `/etc/sudoers.d/u1`

1. Проверка `which sudo` (`/usr/bin/sudo`) и добавление `svv-1` в группу `sudo`:

   ```text
   # which sudo
   /usr/bin/sudo
   # usermod -aG sudo svv-1 && id svv-1
   uid=1001(svv-1) gid=1001(svv-1) groups=1001(svv-1),27(sudo),100(users)
   ```

2. Проверка `sudo -l` и `sudo id` под `svv-1` и сравнение окружения `sudo`, `su` и `su -`:

   ```text
   svv-1@vm:~$ sudo -l
   User svv-1 may run the following commands on vm:
       (ALL : ALL) ALL

   svv-1@vm:~$ sudo id
   uid=0(root) gid=0(root) groups=0(root)

   # Сравнение pwd, HOME и env | head:
   [sudo]:
   /home/svv-1
   HOME=/root
   SHELL=/bin/bash
   SUDO_GID=1001
   SUDO_COMMAND=/usr/bin/bash -c pwd; echo "HOME=$HOME"; env | head -n 8
   SUDO_USER=svv-1
   PWD=/home/svv-1
   LOGNAME=root
   SUDO_HOME=/home/svv-1
   HOME=/root

   [su без дефиса]:
   /home/svv-1
   HOME=/root
   SHELL=/bin/bash
   PWD=/home/svv-1
   LOGNAME=svv-1
   XDG_SESSION_TYPE=tty
   HOME=/root
   LANG=en_US.UTF-8
   SSH_CONNECTION=10.0.2.2 40924 10.0.2.15 22
   XDG_SESSION_CLASS=user

   [su -]:
   /root
   HOME=/root
   SHELL=/bin/bash
   PWD=/root
   LOGNAME=root
   HOME=/root
   LANG=en_US.UTF-8
   TERM=dumb
   USER=root
   SHLVL=1
   ```

   Видно, что `su` без дефиса сохраняет рабочий каталог (`/home/svv-1`) и переменные сессии исходного пользователя (`LOGNAME=svv-1`, `SSH_CONNECTION`), тогда как `su -` переходит в `/root` и инициализирует чистое окружение целевого пользователя (`LOGNAME=root`, `USER=root`, сбрасывается `SSH_CONNECTION`).

3. Настройка `/etc/sudoers.d/u1` через `visudo -f /etc/sudoers.d/u1` с явным исключением пустого вызова `""` и `root`:

   ```sudoers
   u1 ALL=(root) /usr/bin/passwd, !/usr/bin/passwd "", !/usr/bin/passwd root
   ```

   Проверка синтаксиса и прав:

   ```text
   # visudo -c
   /etc/sudoers: parsed OK

   # ls -l /etc/sudoers.d/u1
   -r--r----- 1 root root 74 Nov 30 14:35 /etc/sudoers.d/u1
   ```

4. Проверка ограничений под `u1`:

   ```text
   u1@vm:~$ sudo -l
   User u1 may run the following commands on vm:
       (root) /usr/bin/passwd, !/usr/bin/passwd "", !/usr/bin/passwd root

   u1@vm:~$ sudo passwd u2
   [sudo: authenticate] Password:
   New password:
   Retype new password:
   passwd: password updated successfully   # rc=0 (после теста пароль u2 возвращён на DerParol2)

   u1@vm:~$ sudo passwd root
   [sudo: authenticate] Password:
   sudo: I'm sorry u1. I'm afraid I can't do that   # rc=1

   u1@vm:~$ sudo passwd
   [sudo: authenticate] Password:
   sudo: I'm sorry u1. I'm afraid I can't do that   # rc=1

   u1@vm:~$ sudo ls /root
   [sudo: authenticate] Password:
   sudo: I'm sorry u1. I'm afraid I can't do that   # rc=1
   ```

#### Наблюдение за процессами и сигналы (`htop`, `ps`, `pstree`, `sleep 600`)

1. Установка и проверка `htop` (`apt install -y htop`), сортировка по памяти (`M` / `F6` -> `PERCENT_MEM`) и древовидный режим (`F5`) с нахождением процесса `sshd` текущей сессии (`svv-1@pts/3`).

2. Вывод процессов командой `ps -eo pid,ppid,user,stat,cmd` и построение цепочки `PID -> PPID` от `bash` (`32863`) до `PID 1` (`systemd`) со сверкой по `pstree -sp $$`:

   ```text
   svv-1@vm:~$ echo MY_BASH_PID=$$
   MY_BASH_PID=32863

   svv-1@vm:~$ pstree -sp $$
   systemd(1)───sshd(26075)───sshd-session(32706)───sshd-session(32862)───bash(32863)───pstree(33044)

   svv-1@vm:~$ ps -eo pid,ppid,user,stat,cmd | grep -E 'PID|systemd|sshd|bash|ps '
       PID    PPID USER     STAT CMD
         1       0 root     Ss   /usr/lib/systemd/systemd --switched-root --system --deserialize=56 splash
     26075       1 root     Ss   sshd: /usr/sbin/sshd -D [listener] 0 of 10-100 startups
     32706   26075 root     Ss   sshd-session: svv-1 [priv]
     32862   32706 svv-1    S    sshd-session: svv-1@pts/3
     32863   32862 svv-1    Ss   -bash
     33045   32863 svv-1    R+   ps -eo pid,ppid,user,stat,cmd
   ```

   Цепочка `PID <- PPID`: `32863 (-bash)` <- `32862 (sshd-session: svv-1@pts/3)` <- `32706 (sshd-session: svv-1 [priv])` <- `26075 (sshd listener)` <- `1 (systemd)`. Непосредственным родителем интерактивной оболочки `bash` является непривилегированный процесс-обработчик пользовательской SSH-сессии `sshd-session: svv-1@pts/3` (PID `32862`).

3. Эксперимент с `sleep 600` (`SIGTERM` и `SIGKILL`) и `SIGSTOP` / `SIGCONT`:

   ```text
   # Во 2-й сессии: sleep 600
   # В 1-й сессии (SIGTERM):
   $ ps -eo pid,ppid,user,stat,cmd | grep '[s]leep 600'
     33069   32972 svv-1    S+   sleep 600
   $ kill 33069
   # Во 2-й сессии:
   Terminated                 sleep 600

   # Повторный запуск во 2-й сессии: sleep 600
   # В 1-й сессии (SIGKILL):
   $ ps -eo pid,ppid,user,stat,cmd | grep '[s]leep 600'
     33072   32972 svv-1    S+   sleep 600
   $ kill -9 33072
   # Во 2-й сессии:
   Killed                     sleep 600

   # Повторный запуск sleep 600 и проверка SIGSTOP / SIGCONT:
   $ ps -o pid,ppid,user,stat,cmd -p 33075
       PID    PPID USER     STAT CMD
     33075   32972 svv-1    S+   sleep 600
   $ kill -STOP 33075 && ps -o pid,ppid,user,stat,cmd -p 33075
       PID    PPID USER     STAT CMD
     33075   32972 svv-1    T    sleep 600
   $ kill -CONT 33075 && ps -o pid,ppid,user,stat,cmd -p 33075
       PID    PPID USER     STAT CMD
     33075   32972 svv-1    S    sleep 600
   $ kill 33075
   ```

   `SIGTERM` (15) — запрос корректного завершения (`Terminated`), который процесс вправе перехватить; `SIGKILL` (9) — принудительное снятие процесса ядром (`Killed`) без возможности перехвата. `SIGSTOP` переводит процесс в состояние остановки `T`, а `SIGCONT` возвращает его в рабочее состояние `S` (уже без `+`, т.к. он продолжает выполнение как фоновый процесс относительно терминала).

#### Исходный код `script32`

Файл: [script32](script32)

```bash
#!/usr/bin/env bash
# Практическая работа №3. Часть 5.
# В бесконечном цикле раз в 2 секунды дописывает в ~/script32.log время, PID и PPID.
set -euo pipefail

LOG_FILE="${HOME}/script32.log"

while true; do
  current_ppid=$(sed -n 's/^PPid:[[:space:]]*//p' "/proc/$$/status")
  printf '%s PID=%s PPID=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$$" "${current_ppid:-$PPID}" >> "$LOG_FILE"
  sleep 2
done
```

*(Примечание к реализации: для чтения актуального `PPID` в реальном времени используется `/proc/$$/status`, поскольку встроенная переменная `$PPID` в `bash` кэшируется при старте оболочки и не обновляется после усыновления процесса при выходе родителя.)*

#### Эксперименты с фоновым запуском и `SIGHUP`

1. Проверка управления заданиями (`&`, `jobs`, `$!`, `fg`, `Ctrl+Z`, `bg`, `kill`):

   ```text
   svv-1@vm:~$ chmod +x ~/script32
   svv-1@vm:~$ ./script32 &
   [1] 33872
   svv-1@vm:~$ echo BG_PID=$!; jobs
   BG_PID=33872
   [1]+  Running                    ./script32 &
   svv-1@vm:~$ fg
   ./script32
   ^Z
   [1]+  Stopped                    ./script32
   svv-1@vm:~$ bg; jobs
   [1]+ ./script32 &
   [1]+  Running                    ./script32 &
   svv-1@vm:~$ kill %1; sleep 0.5; jobs
   [1]+  Terminated                 ./script32
   ```

2. Эксперимент с `SIGHUP` (`&` против `nohup`):

   *(Примечание: по умолчанию опция `shopt huponexit` в `bash` отключена (`off`), поэтому при обычном выходе через `exit` оболочка не отправляет `SIGHUP` фоновым процессам; чтобы воспроизвести обрыв терминала в интерактивной login-сессии, перед выходом включено `shopt -s huponexit`.)*

   ```text
   # А. Запуск ./script32 & при получении SIGHUP на выходе (shopt -s huponexit):
   svv-1@vm:~$ rm -f ~/script32.log; shopt -s huponexit; echo LOGIN_BASH=$$
   LOGIN_BASH=34059
   svv-1@vm:~$ ./script32 &
   [1] 34131
   svv-1@vm:~$ ps -eo pid,ppid,user,stat,cmd | grep '[s]cript32'
     34131   34059 svv-1    S    bash ./script32
   svv-1@vm:~$ exit

   # Проверка во 2-й сессии после закрытия 1-й:
   svv-1@vm:~$ ps -eo pid,ppid,user,stat,cmd | grep '[s]cript32' || echo 'Процесс script32 завершён по SIGHUP'
   Процесс script32 завершён по SIGHUP
   svv-1@vm:~$ cat ~/script32.log && sleep 2.5 && wc -l ~/script32.log
   2026-11-30 14:39:39 PID=34131 PPID=34059
   2026-11-30 14:39:41 PID=34131 PPID=34059
   2026-11-30 14:39:43 PID=34131 PPID=34059
   3 /home/svv-1/script32.log   # запись прекратилась

   # Б. Запуск nohup ./script32 & и закрытие сессии:
   svv-1@vm:~$ rm -f ~/script32.log ~/nohup.out; shopt -s huponexit; echo OLD_BASH_PID=$$
   OLD_BASH_PID=34206
   svv-1@vm:~$ nohup ./script32 &
   [1] 34278
   nohup: ignoring input and appending output to 'nohup.out'
   svv-1@vm:~$ exit

   # Проверка во 2-й сессии после закрытия 1-й:
   svv-1@vm:~$ ps -eo pid,ppid,user,stat,cmd | grep '[s]cript32'
     34278       1 svv-1    S    bash ./script32
   svv-1@vm:~$ cat ~/script32.log
   2026-11-30 14:39:51 PID=34278 PPID=34206
   2026-11-30 14:39:53 PID=34278 PPID=34206
   2026-11-30 14:39:55 PID=34278 PPID=34206
   2026-11-30 14:39:57 PID=34278 PPID=1
   2026-11-30 14:39:59 PID=34278 PPID=1
   svv-1@vm:~$ pstree -sp 34278
   systemd(1)───bash(34278)───sleep(34299)

   # Очистка оставшихся процессов:
   svv-1@vm:~$ pkill -f script32
   svv-1@vm:~$ pgrep -af script32 || echo 'Все процессы script32 завершены'
   Все процессы script32 завершены
   ```

   **Причина смены `PPID`:** пока родительская оболочка `bash` (`34206`) была жива, в лог записывался `PPID=34206`; после выхода из SSH-сессии процесс `bash` (`34206`) завершился, а выживший за счёт игнорирования `SIGHUP` процесс `script32` (`34278`) остался сиротой и был усыновлён процессом инициализации `systemd` (`PID 1`), поэтому его `PPID` стал равен `1`.

### Часть 6. Аудит безопасности в скрипте инвентаризации (`script_passport_v3.sh`)

#### Архитектура и реализованные функции

Скрипт [script_passport_v3.sh](script_passport_v3.sh) реализует трёхэтапную архитектуру:

1. **Этап 0:** разбор опций (`-h`/`--help`, опциональный путь файла отчёта, по умолчанию `PASSPORT/inventory.txt`), `check_privileges`, `check_tool`, настройка обработчиков `trap cleanup EXIT` и `trap on_interrupt INT TERM`.
2. **Этап 1:** сбор сырых данных в `PASSPORT/tmp/*.tmp` (базовые сведения о системе и оборудовании, учётные записи, `chage -l`, `lastlog2`, `sshd -T`, конфиги SSH, `ps`, `/etc/shadow`, `find -perm -4000`). Привилегированные команды вызываются через `run_priv` только при `EUID != 0`.
3. **Этап 2:** обработка через `grep`, `sed`, `awk` и запись структурированных секций через `write_section`.
4. **Этап 3:** запись в журнал `PASSPORT/log/report.log` через `log_run` (с пометкой `v3`) и удаление временных файлов в `cleanup`.

**Функции (8):**

- `usage` — вывод справки по `-h` / `--help`;
- `die` — вывод сообщения об ошибке в `stderr` и завершение с ненулевым кодом;
- `cleanup` — удаление `PASSPORT/tmp/*.tmp` (вызывается по `EXIT` и в `on_interrupt` при `SIGINT`/`SIGTERM`);
- `check_privileges` — проверка запуска от `root` либо пользователем из группы `sudo` с рабочим `sudo`, отказ с ненулевым кодом при отсутствии прав;
- `run_priv` — вызов с `sudo` только при `EUID != 0`;
- `check_tool` — проверка наличия утилиты с подсказкой имени пакета (режим `optional` для `lastlog2`);
- `write_section` — единое форматирование заголовков и содержимого разделов в файле отчёта;
- `log_run` — дозапись строки о запуске в `PASSPORT/log/report.log` с версией формата `v3`.

#### Исходный код `script_passport_v3.sh`

Файл: [script_passport_v3.sh](script_passport_v3.sh)

```bash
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
```

#### Сравнение утилит `lastlog2` и `lslogins`

| Критерий | `lastlog2` | `lslogins` |
| :--- | :--- | :--- |
| **Наличие в системе** | Отдельный пакет `lastlog2` (устанавливается через `apt`, требует перезагрузки/новых входов для записи в SQLite-БД `/var/lib/lastlog/lastlog2.db` через `pam_lastlog2`; при отсутствии в системе `script_passport_v3.sh` выводит "нет данных"). | Входит в состав пакета `util-linux` (`util-linux-extra`). |
| **Формат вывода времени** | Полная временная метка с днём недели, годом, временем до секунд и часовым поясом (плюс столбцы `Port` и `From`). | Сокращённый табличный формат (месяц/день и `ЧЧ:ММ`, без года и секунд). |
| **Дополнительные поля** | Фокус на событиях последнего входа (`Port`, `From`, `Latest`, опционально PAM-сервис `-s`). | Универсальная сводка по учётным записям (`UID`, `USER`, `GROUP`, `SUPP-GROUPS`, `LAST-LOGIN`, `PWD-CHANGE`), но без детализации `From` и с ограниченным выводом без прав `root`. |

#### Результаты работы `script_passport_v3.sh` (`PASSPORT/inventory.txt` и `PASSPORT/log/report.log`)

1. Установка `lastlog2` (`apt install -y lastlog2`, подключающего `libpam-lastlog2` и `pam_lastlog2.so` в `/etc/pam.d/common-session`), перезагрузка системы и проверка записей после входа:

   ```text
   $ LC_ALL=C lastlog2
   Username         Port     From                                       Latest
   root             pts/1                                               Mon Nov 30 14:40:32 +0300 2026
   svv-1            ssh      10.0.2.2                                   Mon Nov 30 14:40:46 +0300 2026
   vm               ssh      10.0.2.2                                   Mon Nov 30 14:40:45 +0300 2026
   ```

2. Проверка справки (`-h`), трёх режимов прав запуска, передачи пути к файлу и очистки при прерывании `Ctrl+C` (`SIGINT`):

   ```text
   # 0) Справка (-h):
   svv-1@vm:~$ ./script_passport_v3.sh -h
   Использование: ./script_passport_v3.sh [ОПЦИИ] [ФАЙЛ_ОТЧЁТА]

   Собирает системную информацию и аудит безопасности (формат v3).
   Для работы требуются права root или членство в группе sudo с рабочим sudo.

   Аргументы:
     ФАЙЛ_ОТЧЁТА    Путь к итоговому файлу отчёта (по умолчанию: PASSPORT/inventory.txt)

   Опции:
     -h, --help     Показать эту справку и выйти

   # 1) Обычный пользователь без прав (u3):
   $ su - u3 -c 'cd /tmp && /tmp/test_priv.sh /tmp/u3_out.txt'; echo "u3_exit=$?"
   Ошибка: недостаточно прав: пользователь 'u3' не является root и не состоит в группе sudo.
   u3_exit=1

   # 2) Пользователь из группы sudo (svv-1): запуск по умолчанию и с явным параметром имени файла:
   svv-1@vm:~$ ./script_passport_v3.sh
   [sudo: authenticate] Password:
   Отчёт успешно сформирован: PASSPORT/inventory.txt
   svv-1@vm:~$ ./script_passport_v3.sh PASSPORT/custom_inventory.txt
   Отчёт успешно сформирован: PASSPORT/custom_inventory.txt

   # 3) Запуск от имени root:
   root@vm:/home/svv-1# ./script_passport_v3.sh
   Отчёт успешно сформирован: PASSPORT/inventory.txt

   # 4) Проверка очистки PASSPORT/tmp/ при прерывании Ctrl+C (SIGINT):
   svv-1@vm:~$ ./script_passport_v3.sh /tmp/interrupted_report.txt
   ^C
   Прерывание выполнения скрипта: очистка временных файлов...
   svv-1@vm:~$ echo SIGINT_RC=$? && ls -la PASSPORT/tmp/
   SIGINT_RC=130
   total 8
   drwxrwxr-x 2 svv-1 svv-1 4096 Nov 30 14:40 .
   drwxrwxr-x 4 svv-1 svv-1 4096 Nov 30 14:40 ..
   ```

3. Сгенерированный отчёт ([inventory.txt](PASSPORT/inventory.txt)):

   ```text
   =================================================================
        ПАСПОРТ, ИНВЕНТАРИЗАЦИЯ И АУДИТ БЕЗОПАСНОСТИ СИСТЕМЫ (v3)
   =================================================================
   Примечание: для сбора защищённых данных (/etc/shadow, chage -l,
   sshd -T, dmidecode) скрипт требует запуска под root или с sudo.
   Текущий режим запуска: root

   === 1. Информация о хосте ===
   Дата формирования отчёта: Mon Nov 30 02:40:49 PM MSK 2026
   Имя сетевого узла:        vm

   === 2. Информация о пользователе ===
   Текущий пользователь:     root
   Активные сессии в системе:
   1000     seat0        2026-11-30 14:40
   1000     tty2         2026-11-30 14:40

   === 3. Ядро и операционная система ===
   Название, версия ядра и разрядность: Linux 7.0.0-42-generic x86_64 unknown unknown
   Версия операционной системы:         Ubuntu 26.04.1 LTS

   === 4. Центральный процессор (CPU) ===
   Модель процессора:         AMD Ryzen 9 8940HX with Radeon Graphics
   Частота процессора (МГц):  2395.510
   Количество логических ядер: 16
   Размеры кэша процессора всех уровней:
     L1d cache:                               512 KiB (8 instances)
     L1i cache:                               512 KiB (8 instances)
     L2 cache:                                4 MiB (8 instances)
     L3 cache:                                16 MiB (1 instance)

   === 5. Оперативная память (RAM) ===
   Объём физической памяти:   7591448 kB

   === 6. Материнская плата и BIOS (SMBIOS/DMI) ===
   Модель материнской платы:  Нет данных
   Версия BIOS:               unknown
   Дата выпуска BIOS:         02/02/2022

   === 7. Перечень устройств на шине PCI ===
   00:00.0 Host bridge: Intel Corporation 82G33/G31/P35/P31 Express DRAM Controller
   00:01.0 Unclassified device [00ff]: Red Hat, Inc. Virtio memory balloon
   00:02.0 VGA compatible controller: Red Hat, Inc. Virtio 1.0 GPU (rev 01)
   00:03.0 Unclassified device [00ff]: Red Hat, Inc. Virtio RNG
   00:04.0 USB controller: Red Hat, Inc. QEMU XHCI Host Controller (rev 01)
   00:05.0 USB controller: Apple Inc. KeyLargo/Intrepid USB
   00:06.0 USB controller: Intel Corporation 82801DB/DBM (ICH4/ICH4-M) USB2 EHCI Controller (rev 10)
   00:07.0 Audio device: Intel Corporation 82801FB/FBM/FR/FW/FRW (ICH6 Family) High Definition Audio Controller (rev 01)
   00:08.0 Ethernet controller: Red Hat, Inc. Virtio network device
   00:09.0 SCSI storage controller: Red Hat, Inc. Virtio block device
   00:0a.0 Unclassified device [0002]: Red Hat, Inc. Virtio filesystem
   00:1f.0 ISA bridge: Intel Corporation 82801IB (ICH9) LPC Interface Controller (rev 02)
   00:1f.2 SATA controller: Intel Corporation 82801IR/IO/IH (ICH9R/DO/DH) 6 port SATA Controller [AHCI mode] (rev 02)
   00:1f.3 SMBus: Intel Corporation 82801I (ICH9 Family) SMBus Controller (rev 02)

   === 8. Информация о текущем каталоге и файлах ===
   Рабочая директория: /home/svv-1
   Содержимое директории:
   total 84
   drwxr-x--- 8 svv-1 svv-1  4096 Nov 30 14:40 .
   drwxr-xr-x 9 root  root   4096 Nov 30 14:29 ..
   -rw------- 1 svv-1 svv-1  2739 Nov 30 14:40 .bash_history
   -rw-r--r-- 1 svv-1 svv-1   220 Nov 30 14:25 .bash_logout
   -rw-r--r-- 1 svv-1 svv-1  3771 Nov 30 14:25 .bashrc
   drwxr-x--- 4 svv-1 svv-1  4096 Nov 30 14:28 .cache
   drwx------ 3 svv-1 svv-1  4096 Nov 30 14:38 .config
   drwx------ 3 svv-1 svv-1  4096 Nov 30 14:28 .local
   -rw-r--r-- 1 svv-1 svv-1   807 Nov 30 14:25 .profile
   drwx------ 2 svv-1 svv-1  4096 Nov 30 14:32 .ssh
   drwxrwxr-x 4 svv-1 svv-1  4096 Nov 30 14:40 PASSPORT
   -rw-r--r-- 1 svv-1 svv-1    32 Nov 30 14:28 from_host.txt
   -rw------- 1 svv-1 svv-1     0 Nov 30 14:39 nohup.out
   -rwxr-xr-x 1 svv-1 svv-1  1448 Nov 30 14:29 script31
   -rwxr-xr-x 1 svv-1 svv-1   468 Nov 30 14:38 script32
   -rw-rw-r-- 1 svv-1 svv-1   234 Nov 30 14:40 script32.log
   -rwxr-xr-x 1 svv-1 svv-1 16917 Nov 30 14:40 script_passport_v3.sh
   drwx------ 4 svv-1 svv-1  4096 Nov 30 14:28 snap

   === 9. Пользователи ===
   Пользователь: root (UID: 0)
     Группы:                 root
     Последний вход:         Mon Nov 30 14:40:48 +0300 2026
     Последняя смена пароля: Nov 30, 2026
   Пользователь: vm (UID: 1000)
     Группы:                 vm adm cdrom sudo dip plugdev users lpadmin lxd
     Последний вход:         Mon Nov 30 14:40:48 +0300 2026
     Последняя смена пароля: Oct 09, 2026
   Пользователь: svv-1 (UID: 1001)
     Группы:                 svv-1 sudo users
     Последний вход:         Mon Nov 30 14:40:47 +0300 2026
     Последняя смена пароля: Nov 30, 2026
   Пользователь: u1 (UID: 1002)
     Группы:                 u1 project
     Последний вход:         нет данных
     Последняя смена пароля: Nov 30, 2026
   Пользователь: u2 (UID: 1003)
     Группы:                 u2 project
     Последний вход:         нет данных
     Последняя смена пароля: Nov 30, 2026
   Пользователь: u3 (UID: 1004)
     Группы:                 u3 project
     Последний вход:         Mon Nov 30 14:40:47 +0300 2026
     Последняя смена пароля: Nov 30, 2026
   Пользователь: u4 (UID: 1005)
     Группы:                 u4 sec2read
     Последний вход:         нет данных
     Последняя смена пароля: Nov 30, 2026
   Пользователь: u5 (UID: 1006)
     Группы:                 u5 sec2read
     Последний вход:         нет данных
     Последняя смена пароля: Nov 30, 2026

   === 10. Параметры sshd ===
   permitrootlogin          = no                 [явно задан (/etc/ssh/sshd_config:54:PermitRootLogin no)]
   port                     = 22                 [по умолчанию]
   logingracetime           = 30                 [явно задан (/etc/ssh/sshd_config:53:LoginGraceTime 30)]
   maxauthtries             = 2                  [явно задан (/etc/ssh/sshd_config:56:MaxAuthTries 2)]
   passwordauthentication   = no                 [явно задан (/etc/ssh/sshd_config:78:PasswordAuthentication no)]
   pubkeyauthentication     = yes                [явно задан (/etc/ssh/sshd_config:59:PubkeyAuthentication yes)]

   === 11. Топ-5 процессов по потреблению памяти ===
       PID    PPID USER     %MEM CMD
      2089    1762 vm        3.3 /usr/bin/gnome-shell --mode=ubuntu
      3244    2089 vm        1.2 gjs -m /usr/share/gnome-shell/extensions/ubuntu-appindicators@ubuntu.com/tools/busAnalyzer.js
      3053    2089 vm        1.0 gjs /usr/share/gnome-shell/extensions/ding@rastersoft.com/app/ding.js -E -P /usr/share/gnome-shell/extensions/ding@rastersoft.com/app
      2372    1762 vm        0.9 /usr/libexec/evolution-data-server/evolution-alarm-notify
      2936    1762 vm        0.7 /usr/bin/nautilus --gapplication-service

   === 12. Подозрительные учётные записи ===
   Пользователи с пустым паролем в /etc/shadow:
     Не обнаружено
   Пользователи с UID 0 (кроме root):
     Не обнаружено

   === 13. Файлы с suid в /usr/bin и /usr/sbin ===
   -rwsr-xr-x 1 root root  72840 Feb  2  2026 /usr/bin/chfn
   -rwsr-xr-x 1 root root  48936 Feb  2  2026 /usr/bin/chsh
   -rwsr-xr-x 1 root root  39376 Mar 21  2026 /usr/bin/fusermount3
   -rwsr-xr-x 1 root root  76328 Feb  2  2026 /usr/bin/gpasswd
   -rwsr-xr-x 1 root root  51664 Aug 19 17:23 /usr/bin/mount
   -rwsr-xr-x 1 root root 167000 Jul 11 18:55 /usr/bin/ntfs-3g
   -rwsr-xr-x 1 root root  93640 Feb  2  2026 /usr/bin/passwd
   -rwsr-xr-x 1 root root  31024 Sep 11 20:30 /usr/bin/pkexec
   -rwsr-xr-x 1 root root  55760 Aug 19 17:23 /usr/bin/su
   -rwsr-xr-x 1 root root 282080 Oct  6 16:13 /usr/bin/sudo.ws
   -rwsr-xr-x 1 root root  39376 Aug 19 17:23 /usr/bin/umount
   -rwsr-xr-- 1 root dip  441040 Jan  6  2026 /usr/sbin/pppd
   ```

4. Содержимое журнала запусков ([report.log](PASSPORT/log/report.log)):

   ```text
   Скрипт инвентаризации (v3) был запущен: 2026-11-30 14:40:48 (пользователь: svv-1, режим: sudo (пользователь: svv-1), отчёт: PASSPORT/inventory.txt)
   Скрипт инвентаризации (v3) был запущен: 2026-11-30 14:40:48 (пользователь: svv-1, режим: sudo (пользователь: svv-1), отчёт: PASSPORT/custom_inventory.txt)
   Скрипт инвентаризации (v3) был запущен: 2026-11-30 14:40:49 (пользователь: root, режим: root, отчёт: PASSPORT/inventory.txt)
   ```

## Ответы на контрольные вопросы и задания

1. **Зачем при создании SSH-ключа предлагается задать парольную фразу и от какой угрозы она защищает?**

   Парольная фраза шифрует файл **закрытого ключа** на диске клиента (защита данных *в покое*). Если злоумышленник получит копию файла закрытого ключа (например, через украденный ноутбук, резервную копию или доступ к домашнему каталогу), без знания парольной фразы он не сможет использовать ключ для входа на серверы. Кроме того, сочетание SSH-ключа (*владение*) и парольной фразы (*знание*) обеспечивает **двухфакторную аутентификацию**.

2. **Зачем при первом подключении по SSH клиент показывает отпечаток ключа сервера и просит подтвердить его? Что произойдёт, если отпечаток изменится?**

   Подтверждение отпечатка открытого ключа сервера реализует **двустороннюю аутентификацию** и защищает от атаки "человек посередине" (MITM) и подмены сервера: клиент удостоверяется, что подключается именно к нужному хосту. Принятый ключ сохраняется в `~/.ssh/known_hosts`. Если при последующих подключениях ключ сервера изменится, клиент выведет предупреждение `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!` и заблокирует соединение/аутентификацию, пока администратор не выяснит причину (переустановка/перегенерация ключей сервера или попытка подмены) и не обновит запись в `known_hosts`.

3. **Если у двух пользователей одинаковые пароли, можно ли понять это по `/etc/shadow`? Почему?**

   Нет, понять это по `/etc/shadow` нельзя. В `/etc/shadow` хранится не "голый" хеш пароля, а запись вида `$тип$соль$хеш` (в Debian 13 по умолчанию используется алгоритм `yescrypt` с префиксом `$y$`), где **соль** — случайная строка, добавляемая к паролю перед хешированием. Поскольку у разных пользователей генерируется разная случайная соль, одинаковые пароли дают совершенно разные итоговые хеши, а также не позволяют использовать заранее просчитанные радужные таблицы.

4. **Таблица атрибутов прав доступа (`r`, `w`, `x`, `suid`, `sgid`, `sticky bit`):**

   | Атрибут | Сокращённое название | Значение для файла | Значение для каталога |
   | :--- | :--- | :--- | :--- |
   | `r` | Read (чтение) | Разрешает читать содержимое файла | Разрешает просматривать список имён файлов и подкаталогов (`ls`) |
   | `w` | Write (запись) | Разрешает изменять и обнулять содержимое файла | Разрешает создавать, удалять и переименовывать записи в каталоге (работает только вместе с `x`) |
   | `x` | Execute (выполнение) | Разрешает запускать файл как программу или скрипт | Разрешает вход в каталог (`cd`), прохождение по пути и доступ к файлам и их атрибутам по имени (`ls -l`) |
   | `suid` | Set User ID (`4000`) | Запускает исполняемый файл с эффективным `UID` владельца файла (на скриптах ядром игнорируется) | На каталогах в Linux игнорируется |
   | `sgid` | Set Group ID (`2000`) | Запускает исполняемый файл с эффективным `GID` группы-владельца файла | Новые файлы и подкаталоги наследуют группу-владельца каталога (а подкаталоги — и бит `sgid`) |
   | `sticky bit` | Sticky (`1000`) | В современном Linux на обычных файлах не используется | Удалять и переименовывать файлы внутри каталога могут только владелец файла, владелец каталога или `root` (`/tmp`) |

5. **Почему для удаления файла нужны права на каталог, а не на файл? Какие изменения вносит установка `sticky bit` на каталог?**

   Каталог в Linux — это таблица соответствия имён файлов их индексным дескрипторам (`inode`). Операция удаления (`unlink`) не изменяет содержимое самого файла, а удаляет запись о его имени из **каталога**. Поэтому ядро проверяет наличие прав `w` и `x` именно на каталог, независимо от прав на удаляемый файл. Установка `sticky bit` (`1000` / `+t`) добавляет ограничение: даже имея `w+x` на каталог (как в `/tmp` или `/DATA/sec1` с правами `1777`), пользователь может удалять и переименовывать только *свои* файлы (право также сохраняется за владельцем самого каталога и `root`).

6. **Приведите команду `setfacl`, которая даёт конкретному пользователю все права на файл, не делая его владельцем и не добавляя в группы. Как с помощью ACL организовать права доступа к каталогу `/DATA/sec2` (полный доступ для `u1`, только чтение для `u4` и `u5`, запрет для остальных)?**

   Выдача пользователю всех прав (`rwx`) на конкретный файл без смены владельца и групп:

   ```bash
   setfacl -m u:<пользователь>:rwx <файл>
   ```

   Настройка прав доступа к `/DATA/sec2` с помощью ACL (без создания дополнительной группы `sec2read`):

   ```bash
   mkdir -p /DATA/sec2
   chown u1:root /DATA/sec2
   chmod 0700 /DATA/sec2
   setfacl -m u:u4:rx,u:u5:rx /DATA/sec2
   setfacl -d -m u:u1:rwX,u:u4:rX,u:u5:rX /DATA/sec2
   ```

   Здесь `u1` как владелец получает `rwx` в `/DATA/sec2`, именованные ACL-записи выдают `u4` и `u5` только чтение и проход (`rx`), `other` имеет `---`, а `default ACL` (`-d`) обеспечивает наследование нужных прав новыми файлами (с учётом вычисляемой маски `mask::`).

7. **Чем различаются `su`, `su -` и `sudo`? Почему в Debian для повседневной работы рекомендуют `sudo`, а не пароль `root`?**

   - `su` переключает текущую интерактивную сессию на целевого пользователя (по умолчанию `root`), запрашивает **пароль целевого пользователя** и сохраняет значительную часть старого окружения (`$HOME`, `$PWD`, `$PATH` без `/usr/sbin`).
   - `su -` также переключает сессию по паролю цели, но запускает полноценную login-оболочку с полным окружением целевого пользователя.
   - `sudo` выполняет **одну указанную команду** с правами другого пользователя (по умолчанию `root`), запрашивает **пароль вызвавшего пользователя**, проверяет политику в `/etc/sudoers` и журналирует каждый запуск.

   В Debian рекомендуют `sudo`, так как отказ от постоянного входа под `root` снижает риск разрушительных ошибок (принцип наименьших привилегий), не требует раздавать общий пароль `root` нескольким администраторам, позволяет гибко ограничивать набор разрешённых команд и обеспечивает персональный аудит в логах.

8. **Почему правила с подстановочными знаками в `sudoers` считаются опасными?**

   Подстановочный знак `*` в `sudoers` соответствует любой последовательности символов, включая пробелы, дополнительные флаги командной строки и переходы вверх по дереву каталогов (`..`). Например, правило `/usr/bin/rm /var/log/myapp/*` позволяет злоупотребить им через `sudo rm /var/log/myapp/../../etc/passwd` или передать лишние аргументы. Использование подстановок в пути к команде или без жёсткого ограничения аргументов разрушает принцип "запрещено всё, что явно не разрешено"; надёжной альтернативой являются точные пути команд, запрет аргументов пустыми кавычками `""` или узконаправленный root-скрипт без права записи для пользователя.

9. **Чем отличается `SIGTERM` от `SIGKILL`? Какой из них процесс может перехватить?**

   `SIGTERM` (сигнал `15`, отправляется `kill` по умолчанию) — это запрос на корректное завершение работы: процесс **может перехватить** его собственным обработчиком, чтобы сбросить буферы, закрыть файлы/соединения и освободить ресурсы (или проигнорировать). `SIGKILL` (сигнал `9`, `kill -9`) обрабатывается непосредственно ядром и принудительно уничтожает процесс; **перехватить, заблокировать или проигнорировать `SIGKILL` процесс не может**.

10. **Что происходит с процессом, запущенным через `&`, при закрытии SSH-сессии, и почему `nohup` меняет это поведение? Почему у процесса с `nohup` `PPID` после этого стал другим?**

    При завершении интерактивной SSH-сессии оболочка/ядро посылают процессам, связанным с закрытым управляющим терминалом, сигнал `SIGHUP`, действие по умолчанию для которого — завершение процесса, поэтому обычный фоновый процесс `&` погибает. Утилита `nohup` настраивает маску сигналов так, чтобы дочерняя программа **игнорировала `SIGHUP`** (`SIG_IGN`), а также перенаправляет её ввод/вывод от терминала (в `/dev/null` и `nohup.out`), благодаря чему процесс переживает закрытие SSH. После выхода из оболочки-родителя оставшийся процесс становится сиротой, и ядро автоматически переподчиняет ("усыновляет") его процессу инициализации `PID 1` (`systemd`) либо ближайшему subreaper-процессу (`systemd --user`), вследствие чего его `PPID` изменяется.

11. **Что такое зомби-процесс? Можно ли его убить командой `kill -9` и почему?**

    Зомби-процесс (состояние `Z`) — это уже завершившийся процесс, память и ресурсы которого освобождены, но его запись в таблице процессов ядра сохраняется вместе с `PID` и кодом завершения, пока родительский процесс не считает этот код системным вызовом `wait()`/`waitpid()`. Убить зомби-процесс командой `kill -9` **нельзя**: он уже не исполняется, и ядру нечего завершать. Избавиться от зомби можно, только если родитель прочитает код возврата или завершится сам — тогда зомби будет усыновлён `PID 1`, который вызовет `wait()` и очистит запись.

12. **Чем отличается вывод `sshd -T` от строк, найденных в `sshd_config` через `grep`? Приведите пример параметра, у которого они различаются.**

    `grep` по `/etc/ssh/sshd_config` ищет только текстовые строки в одном файле (включая закомментированные, не раскрывая директивы `Include /etc/ssh/sshd_config.d/*.conf` и умолчания OpenSSH). При этом для большинства параметров OpenSSH действует **первое найденное значение**, поэтому директива во вложенном файле `sshd_config.d/*.conf` перекрывает настройку в основном файле. Команда `sshd -T` выводит реально действующую (эффективную) конфигурацию демона после чтения всех подключаемых файлов и подстановки значений по умолчанию (имена параметров переводятся в нижний регистр).

    *Пример различия:*

    ```text
    # grep -E '^(#)?(Port|X11Forwarding|PasswordAuthentication|PermitEmptyPasswords)' /etc/ssh/sshd_config
    #Port 22
    PasswordAuthentication no
    #PermitEmptyPasswords no
    X11Forwarding yes

    # sshd -T | grep -E '^(port|x11forwarding|passwordauthentication|permitemptypasswords) '
    port 22
    passwordauthentication no
    x11forwarding yes
    permitemptypasswords no
    ```

    Параметры `Port` и `PermitEmptyPasswords` в `/etc/ssh/sshd_config` закомментированы (`#`), поэтому `grep` возвращает строки комментария (а без учёта `#` не находит их вовсе), тогда как `sshd -T` выводит реально действующие эффективные значения (`port 22`, `permitemptypasswords no`) в нижнем регистре.

13. **Какой риск возникает, если владельцем исполняемого файла будет `root` и на этот файл будет установлен `suid`?**

    Возникает критическая уязвимость **локального повышения привилегий до суперпользователя**: любой пользователь системы, запустив такой бинарник, получает эффективный идентификатор `EUID=0` (`root`). В случае редактора `nano` это позволяет читать и изменять любые защищённые системные файлы (`/etc/shadow`, `/etc/sudoers`, `~/.ssh/authorized_keys` root) либо запустить оболочку от имени `root` прямо из редактора, получив полный контроль над системой.

## Вывод

В ходе выполнения практической работы №3 были освоены и проверены на практике ключевые механизмы подсистемы безопасности Linux:

- настроена служба OpenSSH (`ssh.service` / `ssh.socket`, `sshd_config`), отработан вход по паролю с фиксацией отпечатка ключа, анализ одновременных сессий (`who`, `w`, `ss -tnp`) и двусторонний обмен файлами по `scp`, а затем выполнена защита SSH с переходом на аутентификацию по ключам `ed25519` с парольной фразой и отключением входа `root` и парольного входа;
- разработан и протестирован скрипт `script31`, созданы пользователи `u1`–`u5` и группа `project`, изучены `/etc/passwd`, `/etc/group` и хеши `yescrypt` со случайной солью в `/etc/shadow`, на отдельной терминальной сессии подтверждено кэширование состава групп до повторного входа;
- настроена и проверена на разрешённых и запрещённых операциях система классических прав и специальных битов (`/DATA` `2775`, `/DATA/sec1` `1777`, `/DATA/sec2` `0750`, `/DATA/sec3/nano` с `suid` `4755` и владельцем `u1`), а также разобран риск `suid`-файлов с владельцем `root`;
- проведено сравнение `su`, `su -` и `sudo`, настроено гранулярное правило `/etc/sudoers.d/u1` (с явным запретом пустого вызова и смены пароля `root`), исследованы дерево процессов (`PID`, `PPID`, `htop`, `pstree`), сигналы (`SIGTERM`, `SIGKILL`, `SIGSTOP`, `SIGCONT`), управление фоновыми заданиями и поведение `script32` при получении `SIGHUP` (`&` против `nohup`);
- разработан и протестирован скрипт инвентаризации и аудита безопасности `script_passport_v3.sh` с трёхэтапной архитектурой, 8 функциями, очисткой временных файлов по `trap`, проверкой прав в трёх сценариях запуска (`root`, `sudo`, без прав), интеграцией `lastlog2` и отчётными разделами по безопасности.
