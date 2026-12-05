# Отчёт по практической работе №5: "Основы контейнеризации в Linux: Docker"

## Цель работы

Получить практические навыки работы с Docker: проверить работу Docker Engine, запускать контейнеры и управлять ими, изучить различие образа и контейнера, собрать собственный образ из `Dockerfile`, подключить к контейнерам хранилище и сеть, развернуть связку WordPress + MySQL, а также доработать скрипт инвентаризации для обнаружения и описания состояния Docker.

## Ход работы

### Часть 1. Установка и проверка Docker

1. Проверка активности службы `docker` (`systemctl status docker --no-pager`):

   ```text
   $ systemctl status docker --no-pager
   * docker.service - Docker Application Container Engine
        Loaded: loaded (/usr/lib/systemd/system/docker.service; enabled; preset: disabled)
        Active: active (running) since Sat 2026-12-05 12:11:25 MSK; 2h 9min ago
    Invocation: 59a59a8325494395b1993d731ad61d2f
   TriggeredBy: * docker.socket
          Docs: https://docs.docker.com
      Main PID: 1805 (dockerd)
         Tasks: 25
        Memory: 122.3M (peak: 131M)
           CPU: 1.020s
        CGroup: /system.slice/docker.service
                `-1805 /usr/bin/dockerd -H fd:// --containerd=/run/containerd/containerd.sock
   ```

2. Проверка работы Docker запуском тестового контейнера `hello-world`:

   ```text
   $ sudo docker run --rm hello-world
   Unable to find image 'hello-world:latest' locally
   latest: Pulling from library/hello-world
   4f55086f7dd0: Pull complete
   d5e71e642bf5: Download complete
   Digest: sha256:1e4c05b897a751332ce85c7e9449da2d93514ea2dea6dbb0e2753c9e949b2bfa
   Status: Downloaded newer image for hello-world:latest

   Hello from Docker!
   This message shows that your installation appears to be working correctly.

   To generate this message, Docker took the following steps:
    1. The Docker client contacted the Docker daemon.
    2. The Docker daemon pulled the "hello-world" image from the Docker Hub.
       (amd64)
    3. The Docker daemon created a new container from that image which runs the
       executable that produces the output you are currently reading.
    4. The Docker daemon streamed that output to the Docker client, which sent it
       to your terminal.

   To try something more ambitious, you can run an Ubuntu container with:
    $ docker run -it ubuntu bash

   Share images, automate workflows, and more with a free Docker ID:
    https://hub.docker.com/

   For more examples and ideas, visit:
    https://docs.docker.com/get-started/
   ```

   Выполненные Docker шаги:
   - клиент `docker` обратился к демону `dockerd` через локальный сокет `/run/docker.sock`;
   - демон не обнаружил образ `hello-world:latest` локально и скачал его из реестра Docker Hub (`amd64`);
   - демон создал и запустил контейнер из образа, выполнив в нём бинарный файл, формирующий приветственное сообщение;
   - вывод контейнера был передан демоном клиенту и отображён в терминале, после чего контейнер завершился и был удалён ключом `--rm`.

3. Версия клиента и сервера (`docker version`) и ключевые параметры из `docker system info`:

   ```text
   $ sudo docker version
   Client:
    Version:           29.10.1
    API version:       1.57
    Go version:        go1.27.4-X:nodwarf5
    Git commit:        c48360f51c
    Built:             Wed Nov 25 15:08:58 2026
    OS/Arch:           linux/amd64
    Context:           default

   Server:
    Engine:
     Version:          29.10.1
     API version:      1.57 (minimum version 1.40)
     Go version:       go1.27.4-X:nodwarf5
     Git commit:       54cd494d0b
     Built:            Wed Nov 25 15:08:58 2026
     OS/Arch:          linux/amd64
     Experimental:     false
    containerd:
     Version:          v2.4.3
     GitCommit:        4c315d1b6e22360ebab31214e9e4302f503988df.m
    runc:
     Version:          1.6.0
     GitCommit:
    docker-init:
     Version:          0.19.0
     GitCommit:        de40ad0
   ```

   Фрагмент `sudo docker system info`:

   ```text
   Server:
    Containers: 12
     Running: 0
     Paused: 0
     Stopped: 12
    Images: 4
    Server Version: 29.10.1
    Storage Driver: overlayfs
     driver-type: io.containerd.snapshotter.v1
    Logging Driver: json-file
    Cgroup Driver: systemd
    Cgroup Version: 2
    Default Runtime: runc
    Docker Root Dir: /var/lib/docker
   ```

   По выводу `docker system info`: версия Docker Engine — `29.10.1`, драйвер хранения (`Storage Driver`) — `overlayfs` (`io.containerd.snapshotter.v1`), образов — `4`, контейнеров — `12` (`Running: 0`, `Stopped: 12`).

---

### Часть 2. Первые контейнеры

1. Скачивание образов `nginx` и `ubuntu` (`docker pull`) и просмотр списка локальных образов (`docker images`):

   ```text
   $ sudo docker pull nginx
   Using default tag: latest
   latest: Pulling from library/nginx
   ...
   Status: Downloaded newer image for nginx:latest

   $ sudo docker pull ubuntu
   Using default tag: latest
   latest: Pulling from library/ubuntu
   ...
   Status: Downloaded newer image for ubuntu:latest

   $ sudo docker images
   IMAGE                                     ID             DISK USAGE   CONTENT SIZE   EXTRA
   catthehacker/ubuntu:act-22.04             3488f78aa977       2.17GB          536MB    U
   catthehacker/ubuntu:act-latest            c58e2b364da0        2.3GB          567MB    U
   ghcr.io/github/github-mcp-server:latest   250bc6ce7078       71.8MB         17.6MB
   hello-world:latest                        1e4c05b897a7       25.9kB         9.49kB
   nginx:latest                              6a3df739b631        243MB         66.8MB
   ubuntu:latest                             a8417def3fc3        163MB         45.9MB
   ```

   Оба образа скачались с тегом по умолчанию `latest`: `nginx:latest` (`243MB`, размер содержимого `66.8MB`) и `ubuntu:latest` (`163MB`, размер содержимого `45.9MB`).

2. Жизненный цикл контейнера `web1` (`created` -> `running` -> `exited`). Для изоляции учебных контейнеров использована метка `--label lab5=1`:

   ```text
   $ sudo docker create --label lab5=1 --name web1 nginx
   af6d97dcb6db2abd510e98f93f0c8b6709eb0d2f4814af41fceb74c338d0db1e

   $ sudo docker ps
   CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES

   $ sudo docker ps -a --filter label=lab5=1
   CONTAINER ID   IMAGE     COMMAND                  CREATED                  STATUS    PORTS     NAMES
   af6d97dcb6db   nginx     "/docker-entrypoint.…"   Less than a second ago   Created             web1

   $ sudo docker start web1
   web1

   $ sudo docker ps
   CONTAINER ID   IMAGE     COMMAND                  CREATED                  STATUS                  PORTS     NAMES
   af6d97dcb6db   nginx     "/docker-entrypoint.…"   Less than a second ago   Up Less than a second   80/tcp    web1

   $ sudo docker stop web1
   web1

   $ sudo docker ps -a --filter label=lab5=1
   CONTAINER ID   IMAGE     COMMAND                  CREATED                  STATUS                              PORTS     NAMES
   af6d97dcb6db   nginx     "/docker-entrypoint.…"   Less than a second ago   Exited (0) Less than a second ago             web1
   ```

   Команда `docker create` лишь создаёт контейнер и его изменяемый слой (статус `Created`), не запуская процесс, тогда как `docker run` объединяет создание и немедленный запуск (`create` + `start`).

3. Запуск контейнеров в разных режимах (фоновый `web2`, интерактивный `u1`, одноразовый `--rm` и `web3` с ограничением ресурсов):

   ```text
   $ sudo docker run -d --label lab5=1 --name web2 nginx
   d61c6a534580ea8197354348ff568c5507936cd2034a86e87401137b1912f0c4

   $ sudo docker run -it --label lab5=1 --name u1 ubuntu bash -c 'echo "tty=$(tty) user=$(whoami) host=$(hostname)"; exit'
   tty=/dev/pts/0 user=root host=dbcf85b7faf4

   $ sudo docker run --rm --label lab5=1 ubuntu echo "Hello, Docker!"
   Hello, Docker!

   $ sudo docker run -d --label lab5=1 --name web3 --memory=256m --cpus=0.5 nginx
   de6bc0f3321f06e9412b19369f3b2969c4defc595df8ae73cca04c5b974491b2

   $ sudo docker ps -a --filter label=lab5=1
   CONTAINER ID   IMAGE     COMMAND                   CREATED         STATUS                     PORTS     NAMES
   de6bc0f3321f   nginx     "/docker-entrypoint.…"    1 second ago    Up 1 second                80/tcp    web3
   dbcf85b7faf4   ubuntu    "bash -c 'echo \"tty=…"   2 seconds ago   Exited (0) 1 second ago              u1
   d61c6a534580   nginx     "/docker-entrypoint.…"    2 seconds ago   Up 1 second                80/tcp    web2
   af6d97dcb6db   nginx     "/docker-entrypoint.…"    2 seconds ago   Exited (0) 2 seconds ago             web1
   ```

   Одноразовый контейнер с ключом `--rm` выполнил `echo "Hello, Docker!"` и сразу удалился (в списке `docker ps -a` отсутствует).

4. Исследование логов и процессов контейнера `web2` (`docker logs`, `docker top`, `ps -ef`, `docker inspect`, `NSpid`, `pstree`):

   ```text
   $ sudo docker logs web2
   /docker-entrypoint.sh: /docker-entrypoint.d/ is not empty, will attempt to perform configuration
   /docker-entrypoint.sh: Looking for shell scripts in /docker-entrypoint.d/
   /docker-entrypoint.sh: Launching /docker-entrypoint.d/10-listen-on-ipv6-by-default.sh
   10-listen-on-ipv6-by-default.sh: info: Getting the checksum of /etc/nginx/conf.d/default.conf
   10-listen-on-ipv6-by-default.sh: info: Enabled listen on IPv6 in /etc/nginx/conf.d/default.conf
   /docker-entrypoint.sh: Sourcing /docker-entrypoint.d/15-local-resolvers.envsh
   /docker-entrypoint.sh: Launching /docker-entrypoint.d/20-envsubst-on-templates.sh
   /docker-entrypoint.sh: Launching /docker-entrypoint.d/30-tune-worker-processes.sh
   /docker-entrypoint.sh: Configuration complete; ready for start up
   2026/12/05 11:25:14 [notice] 1#1: using the "epoll" event method
   2026/12/05 11:25:14 [notice] 1#1: nginx/1.31.10
   2026/12/05 11:25:14 [notice] 1#1: built by gcc 14.2.0 (Debian 14.2.0-19)
   2026/12/05 11:25:14 [notice] 1#1: OS: Linux 7.3.6-1-ogc
   2026/12/05 11:25:14 [notice] 1#1: getrlimit(RLIMIT_NOFILE): 1024:524288
   2026/12/05 11:25:14 [notice] 1#1: start worker processes
   2026/12/05 11:25:14 [notice] 1#1: start worker process 29
   ...
   2026/12/05 11:25:14 [notice] 1#1: start worker process 60

   $ sudo docker top web2
   UID                 PID                 PPID                C                   STIME               TTY                 TIME                CMD
   root                55891               55869               1                   14:25               ?                   00:00:00            nginx: master process nginx -g daemon off;
   101                 55965               55891               0                   14:25               ?                   00:00:00            nginx: worker process
   101                 55966               55891               0                   14:25               ?                   00:00:00            nginx: worker process
   ... (всего 32 рабочих процесса: PID 55965–56001)

   $ ps -ef | grep '[n]ginx'
   root       55891   55869  1 14:25 ?        00:00:00 nginx: master process nginx -g daemon off;
   101        55965   55891  0 14:25 ?        00:00:00 nginx: worker process
   ...
   root       56440   56418  2 14:25 ?        00:00:00 nginx: master process nginx -g daemon off;
   101        56510   56440  0 14:25 ?        00:00:00 nginx: worker process
   ...

   $ sudo docker inspect -f '{{.State.Pid}}' web2
   55891

   $ grep NSpid /proc/55891/status
   NSpid: 55891 1

   $ pstree -sp 55891
   systemd(1)───containerd-shim(55869)───nginx(55891)─┬─nginx(55965)
                                                      ├─nginx(55966)
                                                      ...
                                                      └─nginx(56001)
   ```

   Главный процесс `nginx` контейнера `web2` имеет один и тот же PID `55891` в `docker top`, `ps -ef` и `docker inspect`, тогда как в поле `NSpid` указаны два номера: `55891` (в корневом PID-пространстве имён) и `1` (в изолированном PID-пространстве имён контейнера). Процесс виден в общем списке процессов потому, что контейнер использует общее ядро Linux и запускается как обычный процесс под управлением `containerd-shim`: корневое пространство имён видит все вложенные пространства, а контейнер — только собственные процессы.

5. Выполнение команд внутри работающего контейнера `web2` (`docker exec`):

   ```text
   $ sudo docker exec web2 ls /
   bin  boot  dev  docker-entrypoint.d  docker-entrypoint.sh  etc  home  lib  lib64  media  mnt  opt  proc  root  run  sbin  srv  sys  tmp  usr  var

   $ sudo docker exec -it web2 bash -c 'echo "exec tty=$(tty) user=$(whoami) pwd=$(pwd)"; exit'
   exec tty=/dev/pts/0 user=root pwd=/
   ```

6. Статистика использования ресурсов (`docker stats --no-stream`) и проверка свойств контейнера `web3` (`docker inspect`):

   ```text
   $ sudo docker stats --no-stream
   CONTAINER ID   NAME      CPU %     MEM USAGE / LIMIT    MEM %     NET I/O         BLOCK I/O     PIDS
   de6bc0f3321f   web3      0.00%     24.51MiB / 256MiB    9.57%     4.89kB / 126B   0B / 8.19kB   33
   d61c6a534580   web2      0.00%     25.4MiB / 30.55GiB   0.08%     6.44kB / 126B   0B / 12.3kB   33

   $ sudo docker inspect web3 | grep -E '"(IPAddress|Memory|NanoCpus)":'
               "Memory": 268435456,
               "NanoCpus": 500000000,
                       "IPAddress": "172.17.0.3",
   ```

   Для `web3` заданы ограничения `Memory = 268435456` байт (`256 MiB`) и `NanoCpus = 500000000` (`0.5` CPU), назначенный IP-адрес — `172.17.0.3`.

7. Очистка учебных контейнеров Части 2 с предварительной проверкой `hostname` и `docker ps -a`:

   ```text
   $ hostname
   rogstrixg16

   $ sudo docker ps -a --filter label=lab5=1
   CONTAINER ID   IMAGE     COMMAND                   CREATED         STATUS                     PORTS     NAMES
   de6bc0f3321f   nginx     "/docker-entrypoint.…"    4 seconds ago   Up 3 seconds               80/tcp    web3
   dbcf85b7faf4   ubuntu    "bash -c 'echo \"tty=…"   5 seconds ago   Exited (0) 4 seconds ago             u1
   d61c6a534580   nginx     "/docker-entrypoint.…"    5 seconds ago   Up 4 seconds               80/tcp    web2
   af6d97dcb6db   nginx     "/docker-entrypoint.…"    5 seconds ago   Exited (0) 4 seconds ago             web1

   $ sudo docker rm -f $(sudo docker ps -aq --filter label=lab5=1)
   de6bc0f3321f
   dbcf85b7faf4
   d61c6a534580
   af6d97dcb6db

   $ sudo docker ps -a --filter label=lab5=1
   CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES
   ```

8. Защищённый однострочник с подтверждением `I AM SURE` и `xargs -r` (в общем виде без фильтра и применённый вариант с `--filter label=lab5=1` для сохранения сторонних контейнеров):

   ```bash
   read -rp "Type I AM SURE: " ans; if [ "$ans" = "I AM SURE" ]; then sudo docker ps -aq | xargs -r sudo docker rm -f; else echo "CANCELED"; fi
   ```

   Проверка трёх сценариев (неверный ввод `no`, точный ввод `I AM SURE` и повторный запуск при пустом списке):

   ```text
   $ sudo docker run -d --label lab5=1 nginx
   $ sudo docker run -d --label lab5=1 nginx
   $ sudo docker ps -a --filter label=lab5=1
   CONTAINER ID   IMAGE     COMMAND                  CREATED                  STATUS                  PORTS     NAMES
   7f09503335dd   nginx     "/docker-entrypoint.…"   Less than a second ago   Up Less than a second   80/tcp    elastic_bardeen
   79ca6178b2d4   nginx     "/docker-entrypoint.…"   Less than a second ago   Up Less than a second   80/tcp    zealous_dhawan

   # Тест 1: неверный ввод ("no")
   CANCELED
   CONTAINER ID   IMAGE     COMMAND                  CREATED                  STATUS                  PORTS     NAMES
   7f09503335dd   nginx     "/docker-entrypoint.…"   Less than a second ago   Up Less than a second   80/tcp    elastic_bardeen
   79ca6178b2d4   nginx     "/docker-entrypoint.…"   Less than a second ago   Up Less than a second   80/tcp    zealous_dhawan

   # Тест 2: точный ввод ("I AM SURE")
   7f09503335dd
   79ca6178b2d4
   CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES

   # Тест 3: пустой список контейнеров ("I AM SURE")
   empty_list_exit=0
   ```

---

### Часть 3. Образ и контейнер: `commit` и `Dockerfile`

1. Запуск фонового контейнера `base` из образа `ubuntu`, установка `nano` внутри него и просмотр изменений через `docker diff base` (первые 20 строк и запись для `/usr/bin/nano`):

   ```text
   $ sudo docker run -dit --label lab5=1 --name base ubuntu
   771d924dcaca2da4d90a6b04960f0ce3753e60bf477dbbc57610d96ea1c6679e

   $ sudo docker exec base bash -c 'apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nano'
   Selecting previously unselected package nano.
   ...
   Setting up nano (8.7.1-1ubuntu0.1) ...

   $ sudo docker diff base | head -n 20
   C /etc
   A /etc/nanorc
   C /etc/alternatives
   A /etc/alternatives/editor
   A /etc/alternatives/pico
   C /usr
   C /usr/share
   C /usr/share/doc
   A /usr/share/doc/nano
   A /usr/share/doc/nano/changelog.Debian.gz
   A /usr/share/doc/nano/copyright
   A /usr/share/doc/nano/examples
   A /usr/share/nano
   A /usr/share/nano/sql.nanorc
   A /usr/share/nano/c.nanorc
   A /usr/share/nano/haskell.nanorc
   A /usr/share/nano/javascript.nanorc
   A /usr/share/nano/lua.nanorc
   A /usr/share/nano/nanohelp.nanorc
   A /usr/share/nano/objc.nanorc

   $ sudo docker diff base | grep '/usr/bin/nano'
   A /usr/bin/nano
   ```

   Обозначения в `docker diff`: `A` (Added) — файл или каталог добавлен в изменяемом слое контейнера, `C` (Changed) — существующий файл или каталог изменён, `D` (Deleted) — файл или каталог удалён относительно базового образа.

2. Проверка исходного образа `ubuntu`:

   ```text
   $ sudo docker run --rm ubuntu which nano
   (код возврата: 1 — nano не найден)
   ```

   Исходный образ `ubuntu` не изменился: слои образа доступны только для чтения, а все изменения при установке `nano` записались исключительно в изменяемый слой контейнера `base`.

3. Фиксация изменений контейнера `base` в образ `my_ubuntu_nano` (`docker commit`) и проверка работы `nano` до и после удаления `base`:

   ```text
   $ sudo docker commit base my_ubuntu_nano
   sha256:f45e58cdfbea0cd9e8524bc45287687b584ac88f85f32a2b504de61f4c6604f8

   $ sudo docker run --rm my_ubuntu_nano which nano
   /usr/bin/nano

   $ sudo docker rm -f base
   base

   $ sudo docker run --rm my_ubuntu_nano which nano
   /usr/bin/nano
   ```

   После удаления `base` утилита `nano` сохранилась, так как `docker commit` сохранил изменяемый слой контейнера как новый неизменяемый слой самостоятельного образа `my_ubuntu_nano`.

4. Описание воспроизводимой сборки в файле [Dockerfile](Dockerfile):

   ```dockerfile
   FROM ubuntu:24.04

   RUN apt-get update \
       && apt-get install -y --no-install-recommends nano iputils-ping \
       && rm -rf /var/lib/apt/lists/*

   CMD ["/bin/bash"]
   ```

5. Сборка образа `my-ubuntu:1.0` из чистого каталога сборки (`docker build -t my-ubuntu:1.0 .`) и проверка установленных утилит `nano` и `ping`:

   ```text
   $ sudo docker build --progress=plain -t my-ubuntu:1.0 .
   #4 [1/2] FROM docker.io/library/ubuntu:24.04@...
   #5 [2/2] RUN apt-get update && apt-get install -y --no-install-recommends nano iputils-ping && rm -rf /var/lib/apt/lists/*
   #5 DONE 7.3s
   #6 naming to docker.io/library/my-ubuntu:1.0 done

   $ sudo docker run --rm my-ubuntu:1.0 bash -c 'which nano; nano --version | head -n 1; ping -c 2 127.0.0.1'
   /usr/bin/nano
    GNU nano, version 7.2
   PING 127.0.0.1 (127.0.0.1) 56(84) bytes of data.
   64 bytes from 127.0.0.1: icmp_seq=1 ttl=64 time=0.020 ms
   64 bytes from 127.0.0.1: icmp_seq=2 ttl=64 time=0.016 ms

   --- 127.0.0.1 ping statistics ---
   2 packets transmitted, 2 received, 0% packet loss, time 1037ms
   rtt min/avg/max/mdev = 0.016/0.018/0.020/0.002 ms
   ```

6. Сравнение `my_ubuntu_nano` (получен через `commit`) и `my-ubuntu:1.0` (собран из `Dockerfile`) по размеру и истории слоёв (`docker images`, `docker image history`):

   ```text
   $ sudo docker images --format 'table {{.Repository}}\t{{.Tag}}\t{{.ID}}\t{{.Size}}' | grep -E 'REPOSITORY|ubuntu'
   REPOSITORY                         TAG          IMAGE ID       SIZE
   my-ubuntu                          1.0          3955fc3dd60b   119MB
   my_ubuntu_nano                     latest       f45e58cdfbea   238MB
   catthehacker/ubuntu                act-latest   c58e2b364da0   2.3GB
   catthehacker/ubuntu                act-22.04    3488f78aa977   2.17GB
   ubuntu                             latest       a8417def3fc3   163MB

   $ sudo docker image history my_ubuntu_nano
   IMAGE          CREATED          CREATED BY                                      SIZE      COMMENT
   f45e58cdfbea   16 seconds ago   /bin/bash                                       46.5MB
   a8417def3fc3   11 days ago      umoci raw add-layer --image /home/buildd/roc…   12.3kB    Add rock control metadata
   <missing>      11 days ago      umoci config --image /home/buildd/rockcraft-…   0B        Set annotations
   <missing>      11 days ago      umoci config --image /home/buildd/rockcraft-…   0B        Set labels
   <missing>      11 days ago      umoci config --image /home/buildd/rockcraft-…   0B        Set default PATH for bare-based rock
   <missing>      11 days ago      umoci config --image /home/buildd/rockcraft-…   0B        Set default commands
   <missing>      11 days ago      umoci config --image /home/buildd/rockcraft-…   0B        Set entrypoint
   <missing>      11 days ago      umoci raw add-layer --image /home/buildd/roc…   117MB

   $ sudo docker image history my-ubuntu:1.0
   IMAGE          CREATED         CREATED BY                                      SIZE      COMMENT
   3955fc3dd60b   2 seconds ago   CMD ["/bin/bash"]                               0B        buildkit.dockerfile.v0
   <missing>      2 seconds ago   RUN /bin/sh -c apt-get update     && apt-get…   1.33MB    buildkit.dockerfile.v0
   <missing>      12 days ago     /bin/sh -c #(nop)  CMD ["/bin/bash"]            0B
   <missing>      12 days ago     /bin/sh -c #(nop) ADD file:99999b0090aa60eb3…   87.7MB
   <missing>      12 days ago     /bin/sh -c #(nop)  LABEL org.opencontainers.…   0B
   <missing>      12 days ago     /bin/sh -c #(nop)  ARG LAUNCHPAD_BUILD_ARCH     0B
   <missing>      12 days ago     /bin/sh -c #(nop)  ARG RELEASE                  0B
   ```

   Различия и признаки способа получения образа:
   - **Размер:** `my-ubuntu:1.0` занимает `119MB` (добавленный слой `RUN` — всего `1.33MB`), тогда как `my_ubuntu_nano` занимает `238MB` (верхний слой `46.5MB`, так как в него попали кэш списков пакетов `/var/lib/apt/lists` и вспомогательные файлы, несмотря на меньшее число установленных утилит).
   - **История слоёв (`CREATED BY` и `COMMENT`):** у `my_ubuntu_nano` верхний слой содержит лишь команду запуска контейнера (`/bin/bash`) и пустой комментарий, поэтому по истории нельзя понять, какие именно действия выполнялись внутри; у `my-ubuntu:1.0` видны точные инструкции `RUN` и `CMD` с пометкой `buildkit.dockerfile.v0`.

7. Удаление временного образа `my_ubuntu_nano` (образ `my-ubuntu:1.0` оставлен для Части 4):

   ```text
   $ sudo docker rmi my_ubuntu_nano
   Untagged: my_ubuntu_nano:latest
   Deleted: sha256:f45e58cdfbea0cd9e8524bc45287687b584ac88f85f32a2b504de61f4c6604f8
   ```

---

### Часть 4. Данные и сеть

1. Монтирование каталога (`bind mount`: `/tmp/realdir` <-> `/app` в контейнере `d1`) и проверка двусторонней видимости файлов:

   ```text
   $ mkdir -p /tmp/realdir && echo "Hello from host realdir" > /tmp/realdir/from_host.txt
   $ sudo docker run -d --label lab5=1 --name d1 -v /tmp/realdir:/app ubuntu sleep infinity
   46c08c518c3cf7a1138efdca978e7b062f2bc98433767e95f370c3b7e7e203f3

   $ sudo docker exec d1 ls -la /app
   total 8
   drwxr-xr-x 2 ubuntu ubuntu   60 Dec  5 11:29 .
   drwxr-xr-x 1 root   root   4096 Dec  5 11:29 ..
   -rw-r--r-- 1 ubuntu ubuntu   24 Dec  5 11:29 from_host.txt

   $ sudo docker exec d1 cat /app/from_host.txt
   Hello from host realdir

   $ sudo docker exec d1 sh -c 'echo "Hello from container d1" > /app/from_container.txt'
   $ ls -la /tmp/realdir
   total 8
   drwxr-xr-x  2 deminearchiver deminearchiver   80 Dec  5 14:29 .
   drwxrwxrwt 42 root           root           1220 Dec  5 14:29 ..
   -rw-r--r--  1 root           root             24 Dec  5 14:29 from_container.txt
   -rw-r--r--  1 deminearchiver deminearchiver   24 Dec  5 14:29 from_host.txt

   $ cat /tmp/realdir/from_container.txt
   Hello from container d1
   ```

2. Именованный том `my_data`: создание, запись файла в `d2`, удаление `d2`, проверка сохранности в новом контейнере и определение пути хранения (`docker volume inspect`):

   ```text
   $ sudo docker volume create my_data
   my_data

   $ sudo docker run -d --label lab5=1 --name d2 -v my_data:/data ubuntu sleep infinity
   5411cc9487ec5fa69c482605982c045a4ac0b8a6810c7fdea68f055e9da8f087

   $ sudo docker exec d2 sh -c 'echo "Persistent data in my_data" > /data/note.txt'
   $ sudo docker rm -f d2
   d2

   $ sudo docker run --rm -v my_data:/data ubuntu cat /data/note.txt
   Persistent data in my_data

   $ sudo docker volume ls --filter name=my_data
   DRIVER    VOLUME NAME
   local     my_data

   $ sudo docker volume inspect my_data
   [
       {
           "CreatedAt": "2026-12-05T14:29:53+03:00",
           "Driver": "local",
           "Labels": null,
           "Mountpoint": "/var/lib/docker/volumes/my_data/_data",
           "Name": "my_data",
           "Options": null,
           "Scope": "local"
       }
   ]
   ```

   Файл `note.txt` сохранился после удаления контейнера `d2`; том хранится по пути `/var/lib/docker/volumes/my_data/_data`.

3. Копирование файлов в контейнер `d1` и обратно (`docker cp`):

   ```text
   $ echo "File copied into container d1" > /tmp/lab5_to_d1.txt
   $ sudo docker cp /tmp/lab5_to_d1.txt d1:/tmp/copied_in.txt
   Successfully copied 30B (transferred 2.05kB) to d1:/tmp/copied_in.txt
   $ sudo docker exec d1 cat /tmp/copied_in.txt
   File copied into container d1

   $ sudo docker exec d1 sh -c 'echo "File copied back from d1" > /tmp/from_d1.txt'
   $ sudo docker cp d1:/tmp/from_d1.txt /tmp/lab5_from_d1.txt
   Successfully copied 25B (transferred 2.05kB) to /tmp/lab5_from_d1.txt
   $ cat /tmp/lab5_from_d1.txt
   File copied back from d1
   ```

4. Публикация порта (`-p 8080:80`), проверка доступности `nginx` через `curl` и прослушиваемого сокета в `ss -ltnp`:

   ```text
   $ sudo docker run -d --label lab5=1 --name web -p 8080:80 nginx
   76a1ec5bf36bbff28c1d7ee123c15fdae10782ef5dd23b203bc557cb952c3d30

   $ curl -sI http://localhost:8080
   HTTP/1.1 200 OK
   Server: nginx/1.31.10
   Date: Sat, 05 Dec 2026 11:29:55 GMT
   Content-Type: text/html
   Content-Length: 896
   Last-Modified: Thu, 19 Nov 2026 16:56:13 GMT
   Connection: keep-alive
   ETag: "6aff2a2d-380"
   Accept-Ranges: bytes

   $ curl -s http://localhost:8080 | grep -E '<title>|<h1>'
   <title>Welcome to nginx!</title>
   <h1>Welcome to nginx!</h1>

   $ sudo ss -ltnp | grep ':8080'
   LISTEN 0      4096         0.0.0.0:8080       0.0.0.0:*    users:(("docker-proxy",pid=61870,fd=7))
   LISTEN 0      4096            [::]:8080          [::]:*    users:(("docker-proxy",pid=61877,fd=7))

   $ sudo docker stop web && sudo docker rm web
   web
   web
   ```

5. Пользовательская сеть `my_network` (`bridge`, подсеть `172.30.0.0/24`) и проверка встроенного DNS между контейнерами `u1` и `u2` из образа `my-ubuntu:1.0`:

   ```text
   $ sudo docker network create --subnet=172.30.0.0/24 my_network
   4cac9f0dbd22d208c54ad5288c122eb093db13754227976b18a233619db3ad33

   $ sudo docker run -dit --label lab5=1 --name u1 --network my_network my-ubuntu:1.0
   $ sudo docker run -dit --label lab5=1 --name u2 --network my_network my-ubuntu:1.0

   $ sudo docker exec u1 ping -c 2 u2
   PING u2 (172.30.0.3) 56(84) bytes of data.
   64 bytes from u2.my_network (172.30.0.3): icmp_seq=1 ttl=64 time=0.044 ms
   64 bytes from u2.my_network (172.30.0.3): icmp_seq=2 ttl=64 time=0.026 ms

   --- u2 ping statistics ---
   2 packets transmitted, 2 received, 0% packet loss, time 1031ms
   rtt min/avg/max/mdev = 0.026/0.035/0.044/0.009 ms

   $ sudo docker network ls
   NETWORK ID     NAME         DRIVER    SCOPE
   0fc8c9ba3646   bridge       bridge    local
   f4a8311f531c   host         host      local
   4cac9f0dbd22   my_network   bridge    local
   405e399002a1   none         null      local

   $ sudo docker network inspect my_network
   [
       {
           "Name": "my_network",
           "Id": "4cac9f0dbd22d208c54ad5288c122eb093db13754227976b18a233619db3ad33",
           "Scope": "local",
           "Driver": "bridge",
           "IPAM": {
               "Config": [
                   {
                       "Subnet": "172.30.0.0/24",
                       "Gateway": "172.30.0.1"
                   }
               ]
           },
           "Containers": {
               "32475be875967e0e39a8312bd596dfef1aec47492febed7e5cc9aaf3eb42cac4": {
                   "Name": "u1",
                   "IPv4Address": "172.30.0.2/24"
               },
               "428b3f395b2a67e53716d3ce6b63016b36f15d3f24390b62a09aeb579bb34794": {
                   "Name": "u2",
                   "IPv4Address": "172.30.0.3/24"
               }
           }
       }
   ]
   ```

6. Точечная очистка ресурсов Части 4 (`docker rm -f d1 u1 u2`, `docker volume rm my_data`, `docker network rm my_network`, удаление `/tmp/realdir` и временных файлов): контейнеры, том `my_data` и сеть `my_network` удалены.

---

### Часть 5. Практика: WordPress и MySQL

#### Блок А. Запуск с параметрами в командной строке (`-e`)

1. Скачаны образы `mysql:8.0` и `wordpress:6.8-php8.3-apache`, создана пользовательская сеть `wp_net` (`172.31.0.0/24`) и каталоги `/wp/db_data`, `/wp/wp_data`.

2. Команды запуска контейнеров `wp_db` и `wp_web`:

   ```bash
   sudo docker run -d --label lab5=1 --name wp_db \
     --network wp_net \
     -v /wp/db_data:/var/lib/mysql \
     -e MYSQL_ROOT_PASSWORD=Lab5RootPass2026 \
     -e MYSQL_DATABASE=wordpress \
     -e MYSQL_USER=wpuser \
     -e MYSQL_PASSWORD=Lab5WpPass2026 \
     mysql:8.0

   sudo docker run -d --label lab5=1 --name wp_web \
     --network wp_net \
     -p 8080:80 \
     -v /wp/wp_data:/var/www/html/wp-content \
     -e WORDPRESS_DB_HOST=wp_db \
     -e WORDPRESS_DB_NAME=wordpress \
     -e WORDPRESS_DB_USER=wpuser \
     -e WORDPRESS_DB_PASSWORD=Lab5WpPass2026 \
     wordpress:6.8-php8.3-apache
   ```

   Пояснение ключей запуска:
   - `-d` — запуск контейнера в фоновом режиме (detached);
   - `--label lab5=1` — пользовательская метка для изоляции учебных контейнеров;
   - `--name wp_db` / `--name wp_web` — имена контейнеров (используются встроенным DNS внутри `wp_net`);
   - `--network wp_net` — подключение обоих контейнеров к общей пользовательской сети;
   - `-v /wp/db_data:/var/lib/mysql` — bind mount каталога данных MySQL (переживает пересоздание `wp_db`);
   - `-v /wp/wp_data:/var/www/html/wp-content` — bind mount каталога контента WordPress;
   - `-p 8080:80` — публикация порта `80` контейнера `wp_web` на порт `8080` (у `wp_db` порт наружу не публикуется);
   - `-e ...` — передача переменных окружения (учебные учётные данные БД и адрес БД `WORDPRESS_DB_HOST=wp_db`).

3. Проверка запущенных контейнеров, статистики ресурсов и доступности сайта до и после первоначальной настройки WordPress и создания тестовой записи `Lab 5 Docker Persistence Test` (ID 4):

   ```text
   $ sudo docker ps
   CONTAINER ID   IMAGE                         COMMAND                  CREATED          STATUS          PORTS                                     NAMES
   6bc2ac22cda8   wordpress:6.8-php8.3-apache   "docker-entrypoint.s…"   2 seconds ago    Up 2 seconds    0.0.0.0:8080->80/tcp, [::]:8080->80/tcp   wp_web
   1984f9adb5b3   mysql:8.0                     "docker-entrypoint.s…"   13 seconds ago   Up 12 seconds   3306/tcp, 33060/tcp                       wp_db

   $ sudo docker stats --no-stream
   CONTAINER ID   NAME      CPU %     MEM USAGE / LIMIT     MEM %     NET I/O           BLOCK I/O         PIDS
   6bc2ac22cda8   wp_web    0.00%     34.46MiB / 30.55GiB   0.11%     8.18kB / 3.67kB   36.9kB / 36.9MB   6
   1984f9adb5b3   wp_db     0.18%     359MiB / 30.55GiB     1.15%     19.9kB / 3.06kB   135kB / 257MB     39

   $ curl -sI http://localhost:8080
   HTTP/1.1 302 Found
   Date: Sat, 05 Dec 2026 11:34:01 GMT
   Server: Apache/2.4.65 (Debian)
   X-Powered-By: PHP/8.3.28
   X-Redirect-By: WordPress
   Location: http://localhost:8080/wp-admin/install.php
   Content-Type: text/html; charset=UTF-8

   # После первоначальной установки WordPress и создания записи (ID 4):
   $ curl -sI http://localhost:8080
   HTTP/1.1 200 OK
   Date: Sat, 05 Dec 2026 11:34:04 GMT
   Server: Apache/2.4.65 (Debian)
   X-Powered-By: PHP/8.3.28
   Link: <http://localhost:8080/index.php?rest_route=/>; rel="https://api.w.org/"
   Content-Type: text/html; charset=UTF-8

   $ curl -s http://localhost:8080 | grep -o 'Lab 5 Docker Persistence Test' | head -n 1
   Lab 5 Docker Persistence Test
   ```

#### Блок Б. Пересоздание с `--env-file` и ограничениями ресурсов

1. Удаление обоих контейнеров (`sudo docker rm -f wp_db wp_web`) с сохранением каталогов `/wp/db_data` и `/wp/wp_data`.

2. Создание файлов `/wp/db.env` и `/wp/wp.env` (учебные пароли) и ограничение прав (`chmod 600`):

   ```text
   $ sudo ls -l /wp/db.env /wp/wp.env
   -rw------- 1 root root 110 Dec  5 14:40 /wp/db.env
   -rw------- 1 root root 114 Dec  5 14:40 /wp/wp.env

   $ sudo cat /wp/db.env
   MYSQL_ROOT_PASSWORD=Lab5RootPass2026
   MYSQL_DATABASE=wordpress
   MYSQL_USER=wpuser
   MYSQL_PASSWORD=Lab5WpPass2026

   $ sudo cat /wp/wp.env
   WORDPRESS_DB_HOST=wp_db
   WORDPRESS_DB_NAME=wordpress
   WORDPRESS_DB_USER=wpuser
   WORDPRESS_DB_PASSWORD=Lab5WpPass2026
   ```

3. Повторный запуск контейнеров с `--env-file` и лимитами ресурсов (`--memory=512m --cpus=0.5`):

   ```bash
   sudo docker run -d --label lab5=1 --name wp_db \
     --network wp_net \
     --memory=512m --cpus=0.5 \
     -v /wp/db_data:/var/lib/mysql \
     --env-file /wp/db.env \
     mysql:8.0

   sudo docker run -d --label lab5=1 --name wp_web \
     --network wp_net \
     --memory=512m --cpus=0.5 \
     -p 8080:80 \
     -v /wp/wp_data:/var/www/html/wp-content \
     --env-file /wp/wp.env \
     wordpress:6.8-php8.3-apache
   ```

   Дополнительные ключи в Блоке Б:
   - `--env-file /wp/db.env` / `--env-file /wp/wp.env` — загрузка переменных окружения из защищённого файла (`chmod 600`) вместо передачи паролей в аргументах командной строки;
   - `--memory=512m` — верхний предел оперативной памяти контейнера (`512 MiB` = `536870912` байт) через cgroups;
   - `--cpus=0.5` — ограничение процессорного времени контейнера до `0.5` логического ядра (`NanoCpus = 500000000`).

4. Проверка сохранности записи, ограничений ресурсов и опубликованных портов после пересоздания:

   ```text
   $ sudo docker ps
   CONTAINER ID   IMAGE                         COMMAND                  CREATED         STATUS         PORTS                                     NAMES
   4653d6618f07   wordpress:6.8-php8.3-apache   "docker-entrypoint.s…"   3 seconds ago   Up 2 seconds   0.0.0.0:8080->80/tcp, [::]:8080->80/tcp   wp_web
   5a8155db393e   mysql:8.0                     "docker-entrypoint.s…"   6 seconds ago   Up 4 seconds   3306/tcp, 33060/tcp                       wp_db

   $ sudo docker stats --no-stream
   CONTAINER ID   NAME      CPU %     MEM USAGE / LIMIT   MEM %     NET I/O           BLOCK I/O        PIDS
   4653d6618f07   wp_web    0.00%     51.21MiB / 512MiB   10.00%    91.9kB / 59.6kB   24.6kB / 0B      6
   5a8155db393e   wp_db     0.22%     370.2MiB / 512MiB   72.30%    16.5kB / 85.3kB   266kB / 12.8MB   39

   $ sudo docker inspect -f '{{.Name}}: Memory={{.HostConfig.Memory}} NanoCpus={{.HostConfig.NanoCpus}} OOMKilled={{.State.OOMKilled}}' wp_db wp_web
   /wp_db: Memory=536870912 NanoCpus=500000000 OOMKilled=false
   /wp_web: Memory=536870912 NanoCpus=500000000 OOMKilled=false

   $ sudo ss -ltnp | grep -E ':8080|:3306'
   LISTEN 0      4096         0.0.0.0:8080       0.0.0.0:*    users:(("docker-proxy",pid=70913,fd=7))
   LISTEN 0      4096            [::]:8080          [::]:*    users:(("docker-proxy",pid=70920,fd=7))

   $ curl -sI http://localhost:8080
   HTTP/1.1 200 OK
   Date: Sat, 05 Dec 2026 11:40:47 GMT
   Server: Apache/2.4.65 (Debian)
   X-Powered-By: PHP/8.3.28
   Link: <http://localhost:8080/index.php?rest_route=/>; rel="https://api.w.org/"
   Content-Type: text/html; charset=UTF-8

   $ curl -s http://localhost:8080 | grep -o 'Lab 5 Docker Persistence Test' | head -n 1
   Lab 5 Docker Persistence Test
   ```

   После пересоздания контейнеров сайт открывается (`HTTP/1.1 200 OK`), тестовая запись `Lab 5 Docker Persistence Test` полностью сохранилась, лимиты `512 MiB` и `0.5 CPU` применены (`OOMKilled=false`), порт MySQL (`3306`) наружу не открыт.

---

### Часть 6. Раздел "Docker" в скрипте инвентаризации (`script_passport_v5.sh`)

#### Архитектура и реализованные функции

Скрипт [script_passport_v5.sh](script_passport_v5.sh) создан на основе `script_passport_v4.sh` с сохранением трёхэтапной архитектуры (сбор сырых данных в `PASSPORT/tmp/*.tmp`, формирование разделов отчёта, логирование с версией `SCRIPT_VERSION="v5"` и очистка временных файлов) и всех функций (`usage`, `die`, `cleanup`, `on_interrupt`, `check_privileges`, `run_priv`, `check_tool`, `extract_kv`, `format_table`, `write_section`, `log_run`).

Добавлен раздел `19. Docker`:

- проверка наличия `docker` через `check_tool docker docker-ce optional` (при отсутствии устанавливается `HAS_DOCKER=0`, выводится `Docker не установлен`, код возврата `0`);
- проверка состояния службы через `systemctl is-active docker` (если служба не активна, выводится `Docker установлен, служба не запущена`, дальнейшие запросы к `docker` пропускаются);
- при активной службе собираются версии клиента и сервера (`docker version --format`), список образов (`docker images --format`) и запущенных контейнеров (`docker ps --format`, при их отсутствии — `Запущенных контейнеров нет`) с выравниванием таблиц через `format_table`.

#### Исходный код `script_passport_v5.sh`

Файл: [script_passport_v5.sh](script_passport_v5.sh)

```bash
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
```

#### Результаты тестирования (три состояния Docker, без прав, `SIGINT`)

1. Проверка справки (`-h`), отказа непривилегированному пользователю (`nobody`), очистки `PASSPORT/tmp/` при прерывании `SIGINT` (`Ctrl+C`) и трёх состояний Docker:

   ```text
   $ ./script_passport_v5.sh -h
   Использование: ./script_passport_v5.sh [ОПЦИИ] [ФАЙЛ_ОТЧЁТА]

   Собирает системную информацию, аудит безопасности, сведения о дисках и Docker (формат v5).
   Для работы требуются права root или членство в группе sudo/wheel с рабочим sudo.

   Аргументы:
     ФАЙЛ_ОТЧЁТА    Путь к итоговому файлу отчёта (по умолчанию: PASSPORT/inventory.txt)

   Опции:
     -h, --help     Показать эту справку и выйти

   # 1) Проверка отказа непривилегированному пользователю (nobody):
   $ sudo -u nobody ./script_passport_v5.sh /tmp/nobody_v5.txt; echo "nobody_exit=$?"
   Ошибка: недостаточно прав: пользователь 'nobody' не является root и не состоит в группе sudo/wheel.
   nobody_exit=1

   # 2) Проверка очистки PASSPORT/tmp/ при прерывании SIGINT (Ctrl+C):
   $ timeout --foreground -s INT 0.08 ./script_passport_v5.sh /tmp/interrupted_v5.txt; echo "sigint_exit=$?"

   Прерывание выполнения скрипта: очистка временных файлов...
   sigint_exit=124
   $ ls -la PASSPORT/tmp
   total 8
   drwxr-xr-x 2 deminearchiver deminearchiver 4096 Dec  5 14:48 .
   drwxr-xr-x 4 deminearchiver deminearchiver 4096 Dec  5 14:48 ..

   # 3) Состояние 1 — Docker работает с контейнерами wp_db и wp_web:
   $ ./script_passport_v5.sh
   Отчёт успешно сформирован: PASSPORT/inventory.txt

   # 4) Состояние 2 — служба Docker остановлена (systemctl stop docker docker.socket):
   $ ./script_passport_v5.sh PASSPORT/inventory_docker_stopped.txt
   Отчёт успешно сформирован: PASSPORT/inventory_docker_stopped.txt

   # 5) Состояние 3 — Docker не установлен (запуск с PATH без docker):
   $ PATH="$nodocker_dir" ./script_passport_v5.sh PASSPORT/inventory_no_docker.txt
   Предупреждение: утилита 'docker' не найдена (установите пакет 'docker-ce'). Будет использовано значение по умолчанию.
   Отчёт успешно сформирован: PASSPORT/inventory_no_docker.txt
   ```

2. Сгенерированный отчёт для состояния "Docker работает с контейнерами" ([inventory.txt](PASSPORT/inventory.txt)):

   ```text
   =================================================================
        ПАСПОРТ, ИНВЕНТАРИЗАЦИЯ И АУДИТ СИСТЕМЫ (v5)
   =================================================================
   Примечание: для сбора защищённых данных (/etc/shadow, chage -l,
   sshd -T, dmidecode, blockdev, blkid, pvs/vgs/lvs, docker) скрипт
   требует запуска под root или с sudo.
   Текущий режим запуска: sudo (пользователь: deminearchiver)

   === 1. Информация о хосте ===
   Дата формирования отчёта: Sat Dec  5 02:48:42 PM MSK 2026
   Имя сетевого узла:        rogstrixg16

   === 2. Информация о пользователе ===
   Текущий пользователь:     deminearchiver
   Активные сессии в системе:


   === 3. Ядро и операционная система ===
   Название, версия ядра и разрядность: Linux 7.3.6-1-ogc x86_64 unknown unknown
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
   Объём физической памяти:   32030624 kB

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
   Рабочая директория: /home/deminearchiver/src/github.com/deminearchiver-ru/fai_topit_introduction_to_linux/solutions/lab_05
   Содержимое директории:
   total 92
   drwxr-xr-x 3 deminearchiver deminearchiver  4096 Dec  5 14:48 .
   drwxr-xr-x 7 deminearchiver deminearchiver  4096 Nov 29 16:57 ..
   -rw-r--r-- 1 deminearchiver deminearchiver   164 Dec  5 14:19 Dockerfile
   drwxr-xr-x 4 deminearchiver deminearchiver  4096 Dec  5 14:48 PASSPORT
   -rw-r--r-- 1 deminearchiver deminearchiver 42180 Dec  5 14:44 REPORT.md
   -rwxr-xr-x 1 deminearchiver deminearchiver 32420 Dec  5 14:44 script_passport_v5.sh

   === 9. Пользователи ===
   Пользователь: root (UID: 0)
     Группы:                 root
     Последний вход:         Wed Oct 28 11:29:22 +0300 2026
     Последняя смена пароля: Aug 07, 2026
   Пользователь: deminearchiver (UID: 1000)
     Группы:                 deminearchiver sys wheel input kvm render video rfkill i2c docker
     Последний вход:         Sat Dec  5 12:19:57 +0300 2026
     Последняя смена пароля: Aug 07, 2026

   === 10. Параметры sshd ===
   permitrootlogin          = prohibit-password  [по умолчанию]
   port                     = 22                 [по умолчанию]
   logingracetime           = 120                [по умолчанию]
   maxauthtries             = 6                  [по умолчанию]
   passwordauthentication   = yes                [по умолчанию]
   pubkeyauthentication     = yes                [по умолчанию]

   === 11. Топ-5 процессов по потреблению памяти ===
       PID    PPID USER     %MEM CMD
      5487    2279 deminea+  4.4 /opt/vivaldi/vivaldi-bin --password-store=gnome-libsecret --ozone-platform-hint=wayland --gtk-version=4 --ignore-gpu-blocklist --enable-features=TouchpadOverscrollHistoryNavigation --enable-wayland-ime --disable-features=ExtensionManifestV2Unsupported --force-dark-mode
      3008       1 deminea+  3.8 Telegram -autostart
     32925    2497 deminea+  3.5 /usr/bin/qemu-system-x86_64 -accel kvm -cpu host -machine q35 -m 7819 -smp 32 -kernel /opt/docker-desktop/linuxkit/kernel -append init=/initd loglevel=1 root=/dev/vdb rootfstype=erofs ro vsyscall=emulate panic=0 eth0.dhcp eth1.dhcp linuxkit.unified_cgroup_hierarchy=1    virtio_net.disable_csum=1  vpnkit.connect=tcp+connect://192.168.65.1:1999 console=ttyS0 -serial pipe:/tmp/qemu-console3986299513/fifo -netdev socket,id=net1,fd=3 -device virtio-net-pci,netdev=net1,mac=a6:ae:fe:ef:98:c4 -vga none -nographic -monitor none -drive if=none,file=/home/deminearchiver/.docker/desktop/vms/0/data/Docker.raw,format=raw,id=hd0 -device virtio-blk-pci,drive=hd0,serial=dummyserial -drive if=none,file=/opt/docker-desktop/linuxkit/desktop.img,format=raw,id=hd1,readonly=on -device virtio-blk-pci,drive=hd1,serial=dummyserial -object memory-backend-memfd,id=mem,size=7819M,share=on -numa node,memdev=mem -chardev socket,id=char0,path=/home/deminearchiver/.docker/desktop/virtiofs.sock0 -device vhost-user-fs-pci,queue-size=1024,chardev=char0,tag=virtiofs0
      2334    2279 deminea+  3.2 qs -c ii
      6454    5515 deminea+  2.1 /opt/vivaldi/vivaldi-bin --type=renderer --crashpad-handler-pid=5500 --enable-crash-reporter=,stable --change-stack-guard-on-fork=enable --enable-experimental-web-platform-features --ozone-platform=wayland --lang=en-US --num-raster-threads=4 --enable-main-frame-before-activation --renderer-client-id=1269 --running-vivaldi --launch-time-ticks=624472646 --shared-files=v8_context_snapshot_data:100 --field-trial-handle=3,i,3654362886780598279,15381187173909459210,262144 --enable-features=CanvasDrawElement,CookieIndicesHeader,CookieSameSiteConsidersRedirectChain,CreateImageBitmapOrientationNone,CriticalClientHint,DocumentPolicyNegotiation,EnableCanvas2DLayers,ExperimentalContentSecurityPolicyFeatures,GlobalPrivacyControlTest,HTMLProcessingInstruction,HstsTopLevelNavigationsOnly,OriginIsolationHeader,PrefetchCookieIndices,ResponsiveIframes,SpecCompliantXmlMimeTypes,ThirdPartyStoragePartitioning,TouchpadOverscrollHistoryNavigation,VivaldiChromePages,VivaldiCssMods,VivaldiHorizontalPinnedTabs,VivaldiInternalPageReaderMode,VivaldiNewNoteEditor,VivaldiUseNewUrlSanitizer --disable-features=ExtensionManifestV2Unsupported --variations-seed-version --pseudonymization-salt-handle=7,i,6028601251093493571,3216461870945795728,4 --trace-process-track-uuid=3190710175417977875

   === 12. Подозрительные учётные записи ===
   Пользователи с пустым паролем в /etc/shadow:
     Не обнаружено
   Пользователи с UID 0 (кроме root):
     Не обнаружено

   === 13. Файлы с suid в /usr/bin и /usr/sbin ===
   -rwsr-xr-x 1 root root 369832 Jul 20  2024 /usr/bin/cdda2wav
   -rwsr-xr-x 1 root root 524648 Jul 20  2024 /usr/bin/cdrecord
   -rwsr-xr-x 1 root root  60120 Nov 28 23:44 /usr/bin/chage
   -rwsr-xr-x 1 root root  26784 Sep 21 14:54 /usr/bin/chfn
   -rwsr-xr-x 1 root root  22688 Sep 21 14:54 /usr/bin/chsh
   -rwsr-xr-x 1 root root  34992 Aug 18 21:28 /usr/bin/fusermount
   -rwsr-xr-x 1 root root  34992 Sep  9 13:29 /usr/bin/fusermount3
   -rwsr-xr-x 1 root root  35000 Oct 26 13:28 /usr/bin/fusermount-glusterfs
   -rwsr-xr-x 1 root root  71864 Nov 28 23:44 /usr/bin/gpasswd
   -rwsr-xr-x 1 root root  47184 Oct 24 17:10 /usr/bin/ksu
   -rwsr-xr-x 1 root root  43168 Sep 21 14:54 /usr/bin/mount
   -rwsr-sr-x 1 root root  56232 Oct 16 09:59 /usr/bin/mount.cifs
   -rws--x--x 1 root root 100864 Nov 18 23:27 /usr/bin/mount.nfs
   -rwsr-xr-x 1 root root  18600 Sep 21 14:54 /usr/bin/newgrp
   -rwsr-xr-x 1 root root  47152 Nov 19 15:36 /usr/bin/nvidia-modprobe
   -rwsr-xr-x 1 root root  80792 Nov 28 23:44 /usr/bin/passwd
   -rwsr-xr-x 1 root root  26792 Oct 16 01:16 /usr/bin/pkexec
   -rwsr-xr-x 1 root root 324168 Jul 20  2024 /usr/bin/readcd
   -rwsr-xr-x 1 root root 126448 Jul 20  2024 /usr/bin/rscsi
   -rwsr-xr-x 1 root root  55456 Sep 21 14:54 /usr/bin/su
   -rwsr-xr-x 1 root root 261304 Oct 24 17:00 /usr/bin/sudo
   -rwsr-xr-x 1 root root  34984 Sep 21 14:54 /usr/bin/umount
   -rwsr-sr-x 1 root root  30808 Sep 27 09:23 /usr/bin/unix_chkpwd

   === 14. Диски ===
   Диск    | Объём  | Сектор(Б) | Секторов   | Модель
   sda     | 111.8G | 512       | 234441648  | AMD R5SL120G
   nvme0n1 | 931.5G | 512       | 1953525168 | Samsung SSD 9100 PRO 1TB
   nvme1n1 | 953.9G | 512       | 2000409264 | MTFDKBA1T0QGN-1BN1AABGA

   === 15. Разделы ===
   Раздел    | Диск    | Размер | Таблица | PARTUUID
   sda1      | sda     | 111.8G | dos     | db986370-01
   nvme0n1p1 | nvme0n1 | 200M   | gpt     | 65cdc150-f662-41d4-9dda-4af2a9cf4c32
   nvme0n1p2 | nvme0n1 | 16M    | gpt     | 5ca52ede-7f93-42a9-bca6-d61dc51a8d4f
   nvme0n1p3 | nvme0n1 | 256G   | gpt     | 4b95d0d7-2af0-4c4c-b074-5d0522e5b924
   nvme0n1p4 | nvme0n1 | 857M   | gpt     | c0d29b31-70da-40ff-9757-b709b03a286e
   nvme0n1p5 | nvme0n1 | 2G     | gpt     | f4475f43-9956-496f-b4cc-73476e5f8969
   nvme0n1p6 | nvme0n1 | 16G    | gpt     | 9420d6b9-e99b-4712-a45a-84b02785bf74
   nvme0n1p7 | nvme0n1 | 656.5G | gpt     | 4264613b-39cf-42a1-917d-c23712ebddf7
   nvme1n1p1 | nvme1n1 | 270G   | gpt     | 7d35ba4a-5ba9-4e7c-86e0-23fbec643b7f
   nvme1n1p2 | nvme1n1 | 512G   | gpt     | 1e6dd0a8-7510-440c-968d-394bc909897f

   === 16. Файловые системы ===
   Устройство     | Тип ФС | UUID                                 | Метка        | Размер | Занято | Исп.%
   /dev/sda1      | ntfs   | 8AE02131E02124C3                     | Victor (SSD) | 111.8G | —      | —
   /dev/nvme0n1p1 | vfat   | 9EE1-99F6                            | —            | 200M   | —      | —
   /dev/nvme0n1p2 | —      | —                                    | —            | 16M    | —      | —
   /dev/nvme0n1p3 | ntfs   | 108AE22E8AE20FD0                     | —            | 256G   | —      | —
   /dev/nvme0n1p4 | ntfs   | 0E7E57AD7E578C79                     | —            | 857M   | —      | —
   /dev/nvme0n1p5 | vfat   | 7EB9-FB27                            | —            | 2.0G   | 1.0G   | 51%
   /dev/nvme0n1p6 | swap   | 39264bf5-934d-4391-a88e-a97449919b7f | —            | 16G    | —      | —
   /dev/nvme0n1p7 | ext4   | 9901aad2-94dd-46f6-9324-3ef48cd8fbac | —            | 646G   | 507G   | 83%
   /dev/nvme1n1p1 | ntfs   | D6101F4A101F30CB                     | Work         | 270G   | 261G   | 97%
   /dev/nvme1n1p2 | ntfs   | 344C5E674C5E23C0                     | Media        | 512G   | 435G   | 85%

   === 17. Точки монтирования ===
   Источник       | Точка монтирования | Тип ФС | Опции
   /dev/nvme0n1p7 | /                  | ext4   | rw,noatime
   /dev/nvme0n1p5 | /efi               | vfat   | rw,relatime,fmask=0137,dmask=0027,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro
   /dev/nvme1n1p1 | /mnt/d             | ntfs3  | rw,relatime,uid=1000,gid=1000,dmask=0022,fmask=0133,windows_names,acl,iocharset=utf8,prealloc,ads
   /dev/nvme1n1p2 | /mnt/f             | ntfs3  | rw,relatime,uid=1000,gid=1000,dmask=0022,fmask=0133,windows_names,acl,iocharset=utf8,prealloc,ads

   Сверка с /etc/fstab:
     Все записи /etc/fstab смонтированы (несмонтированных записей не обнаружено).

   === 18. LVM ===
   LVM не используется

   === 19. Docker ===
   Версия клиента: 29.10.1
   Версия сервера: 29.10.1

   Образы:
     Репозиторий                      | Тег               | ID           | Размер
     my-ubuntu                        | 1.0               | 3955fc3dd60b | 119MB
     nginx                            | latest            | 6a3df739b631 | 243MB
     ghcr.io/github/github-mcp-server | latest            | 250bc6ce7078 | 71.8MB
     catthehacker/ubuntu              | act-latest        | c58e2b364da0 | 2.3GB
     catthehacker/ubuntu              | act-22.04         | 3488f78aa977 | 2.17GB
     mysql                            | 8.0               | 7dcddc01f13b | 1.1GB
     hello-world                      | latest            | 1e4c05b897a7 | 25.9kB
     wordpress                        | 6.8-php8.3-apache | 30bff39330d1 | 1.06GB
     ubuntu                           | latest            | a8417def3fc3 | 163MB

   Запущенные контейнеры:
     ID           | Имя    | Образ                       | Статус       | Порты
     4653d6618f07 | wp_web | wordpress:6.8-php8.3-apache | Up 8 minutes | 0.0.0.0:8080->80/tcp, [::]:8080->80/tcp
     5a8155db393e | wp_db  | mysql:8.0                   | Up 8 minutes | 3306/tcp, 33060/tcp
   ```

3. Сгенерированный отчёт для состояния "Служба Docker остановлена" ([inventory_docker_stopped.txt](PASSPORT/inventory_docker_stopped.txt)):

   ```text
   =================================================================
        ПАСПОРТ, ИНВЕНТАРИЗАЦИЯ И АУДИТ СИСТЕМЫ (v5)
   =================================================================
   Примечание: для сбора защищённых данных (/etc/shadow, chage -l,
   sshd -T, dmidecode, blockdev, blkid, pvs/vgs/lvs, docker) скрипт
   требует запуска под root или с sudo.
   Текущий режим запуска: sudo (пользователь: deminearchiver)

   === 1. Информация о хосте ===
   Дата формирования отчёта: Sat Dec  5 02:48:45 PM MSK 2026
   Имя сетевого узла:        rogstrixg16

   === 2. Информация о пользователе ===
   Текущий пользователь:     deminearchiver
   Активные сессии в системе:


   === 3. Ядро и операционная система ===
   Название, версия ядра и разрядность: Linux 7.3.6-1-ogc x86_64 unknown unknown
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
   Объём физической памяти:   32030624 kB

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
   Рабочая директория: /home/deminearchiver/src/github.com/deminearchiver-ru/fai_topit_introduction_to_linux/solutions/lab_05
   Содержимое директории:
   total 92
   drwxr-xr-x 3 deminearchiver deminearchiver  4096 Dec  5 14:48 .
   drwxr-xr-x 7 deminearchiver deminearchiver  4096 Nov 29 16:57 ..
   -rw-r--r-- 1 deminearchiver deminearchiver   164 Dec  5 14:19 Dockerfile
   drwxr-xr-x 4 deminearchiver deminearchiver  4096 Dec  5 14:48 PASSPORT
   -rw-r--r-- 1 deminearchiver deminearchiver 42180 Dec  5 14:44 REPORT.md
   -rwxr-xr-x 1 deminearchiver deminearchiver 32420 Dec  5 14:44 script_passport_v5.sh

   === 9. Пользователи ===
   Пользователь: root (UID: 0)
     Группы:                 root
     Последний вход:         Wed Oct 28 11:29:22 +0300 2026
     Последняя смена пароля: Aug 07, 2026
   Пользователь: deminearchiver (UID: 1000)
     Группы:                 deminearchiver sys wheel input kvm render video rfkill i2c docker
     Последний вход:         Sat Dec  5 12:19:57 +0300 2026
     Последняя смена пароля: Aug 07, 2026

   === 10. Параметры sshd ===
   permitrootlogin          = prohibit-password  [по умолчанию]
   port                     = 22                 [по умолчанию]
   logingracetime           = 120                [по умолчанию]
   maxauthtries             = 6                  [по умолчанию]
   passwordauthentication   = yes                [по умолчанию]
   pubkeyauthentication     = yes                [по умолчанию]

   === 11. Топ-5 процессов по потреблению памяти ===
       PID    PPID USER     %MEM CMD
      5487    2279 deminea+  4.4 /opt/vivaldi/vivaldi-bin --password-store=gnome-libsecret --ozone-platform-hint=wayland --gtk-version=4 --ignore-gpu-blocklist --enable-features=TouchpadOverscrollHistoryNavigation --enable-wayland-ime --disable-features=ExtensionManifestV2Unsupported --force-dark-mode
      3008       1 deminea+  3.8 Telegram -autostart
     32925    2497 deminea+  3.5 /usr/bin/qemu-system-x86_64 -accel kvm -cpu host -machine q35 -m 7819 -smp 32 -kernel /opt/docker-desktop/linuxkit/kernel -append init=/initd loglevel=1 root=/dev/vdb rootfstype=erofs ro vsyscall=emulate panic=0 eth0.dhcp eth1.dhcp linuxkit.unified_cgroup_hierarchy=1    virtio_net.disable_csum=1  vpnkit.connect=tcp+connect://192.168.65.1:1999 console=ttyS0 -serial pipe:/tmp/qemu-console3986299513/fifo -netdev socket,id=net1,fd=3 -device virtio-net-pci,netdev=net1,mac=a6:ae:fe:ef:98:c4 -vga none -nographic -monitor none -drive if=none,file=/home/deminearchiver/.docker/desktop/vms/0/data/Docker.raw,format=raw,id=hd0 -device virtio-blk-pci,drive=hd0,serial=dummyserial -drive if=none,file=/opt/docker-desktop/linuxkit/desktop.img,format=raw,id=hd1,readonly=on -device virtio-blk-pci,drive=hd1,serial=dummyserial -object memory-backend-memfd,id=mem,size=7819M,share=on -numa node,memdev=mem -chardev socket,id=char0,path=/home/deminearchiver/.docker/desktop/virtiofs.sock0 -device vhost-user-fs-pci,queue-size=1024,chardev=char0,tag=virtiofs0
      2334    2279 deminea+  3.2 qs -c ii
      6454    5515 deminea+  2.2 /opt/vivaldi/vivaldi-bin --type=renderer --crashpad-handler-pid=5500 --enable-crash-reporter=,stable --change-stack-guard-on-fork=enable --enable-experimental-web-platform-features --ozone-platform=wayland --lang=en-US --num-raster-threads=4 --enable-main-frame-before-activation --renderer-client-id=1269 --running-vivaldi --launch-time-ticks=624472646 --shared-files=v8_context_snapshot_data:100 --field-trial-handle=3,i,3654362886780598279,15381187173909459210,262144 --enable-features=CanvasDrawElement,CookieIndicesHeader,CookieSameSiteConsidersRedirectChain,CreateImageBitmapOrientationNone,CriticalClientHint,DocumentPolicyNegotiation,EnableCanvas2DLayers,ExperimentalContentSecurityPolicyFeatures,GlobalPrivacyControlTest,HTMLProcessingInstruction,HstsTopLevelNavigationsOnly,OriginIsolationHeader,PrefetchCookieIndices,ResponsiveIframes,SpecCompliantXmlMimeTypes,ThirdPartyStoragePartitioning,TouchpadOverscrollHistoryNavigation,VivaldiChromePages,VivaldiCssMods,VivaldiHorizontalPinnedTabs,VivaldiInternalPageReaderMode,VivaldiNewNoteEditor,VivaldiUseNewUrlSanitizer --disable-features=ExtensionManifestV2Unsupported --variations-seed-version --pseudonymization-salt-handle=7,i,6028601251093493571,3216461870945795728,4 --trace-process-track-uuid=3190710175417977875

   === 12. Подозрительные учётные записи ===
   Пользователи с пустым паролем в /etc/shadow:
     Не обнаружено
   Пользователи с UID 0 (кроме root):
     Не обнаружено

   === 13. Файлы с suid в /usr/bin и /usr/sbin ===
   -rwsr-xr-x 1 root root 369832 Jul 20  2024 /usr/bin/cdda2wav
   -rwsr-xr-x 1 root root 524648 Jul 20  2024 /usr/bin/cdrecord
   -rwsr-xr-x 1 root root  60120 Nov 28 23:44 /usr/bin/chage
   -rwsr-xr-x 1 root root  26784 Sep 21 14:54 /usr/bin/chfn
   -rwsr-xr-x 1 root root  22688 Sep 21 14:54 /usr/bin/chsh
   -rwsr-xr-x 1 root root  34992 Aug 18 21:28 /usr/bin/fusermount
   -rwsr-xr-x 1 root root  34992 Sep  9 13:29 /usr/bin/fusermount3
   -rwsr-xr-x 1 root root  35000 Oct 26 13:28 /usr/bin/fusermount-glusterfs
   -rwsr-xr-x 1 root root  71864 Nov 28 23:44 /usr/bin/gpasswd
   -rwsr-xr-x 1 root root  47184 Oct 24 17:10 /usr/bin/ksu
   -rwsr-xr-x 1 root root  43168 Sep 21 14:54 /usr/bin/mount
   -rwsr-sr-x 1 root root  56232 Oct 16 09:59 /usr/bin/mount.cifs
   -rws--x--x 1 root root 100864 Nov 18 23:27 /usr/bin/mount.nfs
   -rwsr-xr-x 1 root root  18600 Sep 21 14:54 /usr/bin/newgrp
   -rwsr-xr-x 1 root root  47152 Nov 19 15:36 /usr/bin/nvidia-modprobe
   -rwsr-xr-x 1 root root  80792 Nov 28 23:44 /usr/bin/passwd
   -rwsr-xr-x 1 root root  26792 Oct 16 01:16 /usr/bin/pkexec
   -rwsr-xr-x 1 root root 324168 Jul 20  2024 /usr/bin/readcd
   -rwsr-xr-x 1 root root 126448 Jul 20  2024 /usr/bin/rscsi
   -rwsr-xr-x 1 root root  55456 Sep 21 14:54 /usr/bin/su
   -rwsr-xr-x 1 root root 261304 Oct 24 17:00 /usr/bin/sudo
   -rwsr-xr-x 1 root root  34984 Sep 21 14:54 /usr/bin/umount
   -rwsr-sr-x 1 root root  30808 Sep 27 09:23 /usr/bin/unix_chkpwd

   === 14. Диски ===
   Диск    | Объём  | Сектор(Б) | Секторов   | Модель
   sda     | 111.8G | 512       | 234441648  | AMD R5SL120G
   nvme0n1 | 931.5G | 512       | 1953525168 | Samsung SSD 9100 PRO 1TB
   nvme1n1 | 953.9G | 512       | 2000409264 | MTFDKBA1T0QGN-1BN1AABGA

   === 15. Разделы ===
   Раздел    | Диск    | Размер | Таблица | PARTUUID
   sda1      | sda     | 111.8G | dos     | db986370-01
   nvme0n1p1 | nvme0n1 | 200M   | gpt     | 65cdc150-f662-41d4-9dda-4af2a9cf4c32
   nvme0n1p2 | nvme0n1 | 16M    | gpt     | 5ca52ede-7f93-42a9-bca6-d61dc51a8d4f
   nvme0n1p3 | nvme0n1 | 256G   | gpt     | 4b95d0d7-2af0-4c4c-b074-5d0522e5b924
   nvme0n1p4 | nvme0n1 | 857M   | gpt     | c0d29b31-70da-40ff-9757-b709b03a286e
   nvme0n1p5 | nvme0n1 | 2G     | gpt     | f4475f43-9956-496f-b4cc-73476e5f8969
   nvme0n1p6 | nvme0n1 | 16G    | gpt     | 9420d6b9-e99b-4712-a45a-84b02785bf74
   nvme0n1p7 | nvme0n1 | 656.5G | gpt     | 4264613b-39cf-42a1-917d-c23712ebddf7
   nvme1n1p1 | nvme1n1 | 270G   | gpt     | 7d35ba4a-5ba9-4e7c-86e0-23fbec643b7f
   nvme1n1p2 | nvme1n1 | 512G   | gpt     | 1e6dd0a8-7510-440c-968d-394bc909897f

   === 16. Файловые системы ===
   Устройство     | Тип ФС | UUID                                 | Метка        | Размер | Занято | Исп.%
   /dev/sda1      | ntfs   | 8AE02131E02124C3                     | Victor (SSD) | 111.8G | —      | —
   /dev/nvme0n1p1 | vfat   | 9EE1-99F6                            | —            | 200M   | —      | —
   /dev/nvme0n1p2 | —      | —                                    | —            | 16M    | —      | —
   /dev/nvme0n1p3 | ntfs   | 108AE22E8AE20FD0                     | —            | 256G   | —      | —
   /dev/nvme0n1p4 | ntfs   | 0E7E57AD7E578C79                     | —            | 857M   | —      | —
   /dev/nvme0n1p5 | vfat   | 7EB9-FB27                            | —            | 2.0G   | 1.0G   | 51%
   /dev/nvme0n1p6 | swap   | 39264bf5-934d-4391-a88e-a97449919b7f | —            | 16G    | —      | —
   /dev/nvme0n1p7 | ext4   | 9901aad2-94dd-46f6-9324-3ef48cd8fbac | —            | 646G   | 507G   | 83%
   /dev/nvme1n1p1 | ntfs   | D6101F4A101F30CB                     | Work         | 270G   | 261G   | 97%
   /dev/nvme1n1p2 | ntfs   | 344C5E674C5E23C0                     | Media        | 512G   | 435G   | 85%

   === 17. Точки монтирования ===
   Источник       | Точка монтирования | Тип ФС | Опции
   /dev/nvme0n1p7 | /                  | ext4   | rw,noatime
   /dev/nvme0n1p5 | /efi               | vfat   | rw,relatime,fmask=0137,dmask=0027,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro
   /dev/nvme1n1p1 | /mnt/d             | ntfs3  | rw,relatime,uid=1000,gid=1000,dmask=0022,fmask=0133,windows_names,acl,iocharset=utf8,prealloc,ads
   /dev/nvme1n1p2 | /mnt/f             | ntfs3  | rw,relatime,uid=1000,gid=1000,dmask=0022,fmask=0133,windows_names,acl,iocharset=utf8,prealloc,ads

   Сверка с /etc/fstab:
     Все записи /etc/fstab смонтированы (несмонтированных записей не обнаружено).

   === 18. LVM ===
   LVM не используется

   === 19. Docker ===
   Docker установлен, служба не запущена
   ```

4. Сгенерированный отчёт для состояния "Docker не установлен" ([inventory_no_docker.txt](PASSPORT/inventory_no_docker.txt)):

   ```text
   =================================================================
        ПАСПОРТ, ИНВЕНТАРИЗАЦИЯ И АУДИТ СИСТЕМЫ (v5)
   =================================================================
   Примечание: для сбора защищённых данных (/etc/shadow, chage -l,
   sshd -T, dmidecode, blockdev, blkid, pvs/vgs/lvs, docker) скрипт
   требует запуска под root или с sudo.
   Текущий режим запуска: sudo (пользователь: deminearchiver)

   === 1. Информация о хосте ===
   Дата формирования отчёта: Sat Dec  5 02:48:47 PM MSK 2026
   Имя сетевого узла:        rogstrixg16

   === 2. Информация о пользователе ===
   Текущий пользователь:     deminearchiver
   Активные сессии в системе:


   === 3. Ядро и операционная система ===
   Название, версия ядра и разрядность: Linux 7.3.6-1-ogc x86_64 unknown unknown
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
   Объём физической памяти:   32030624 kB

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
   Рабочая директория: /home/deminearchiver/src/github.com/deminearchiver-ru/fai_topit_introduction_to_linux/solutions/lab_05
   Содержимое директории:
   total 92
   drwxr-xr-x 3 deminearchiver deminearchiver  4096 Dec  5 14:48 .
   drwxr-xr-x 7 deminearchiver deminearchiver  4096 Nov 29 16:57 ..
   -rw-r--r-- 1 deminearchiver deminearchiver   164 Dec  5 14:19 Dockerfile
   drwxr-xr-x 4 deminearchiver deminearchiver  4096 Dec  5 14:48 PASSPORT
   -rw-r--r-- 1 deminearchiver deminearchiver 42180 Dec  5 14:44 REPORT.md
   -rwxr-xr-x 1 deminearchiver deminearchiver 32420 Dec  5 14:44 script_passport_v5.sh

   === 9. Пользователи ===
   Пользователь: root (UID: 0)
     Группы:                 root
     Последний вход:         Wed Oct 28 11:29:22 +0300 2026
     Последняя смена пароля: Aug 07, 2026
   Пользователь: deminearchiver (UID: 1000)
     Группы:                 deminearchiver sys wheel input kvm render video rfkill i2c docker
     Последний вход:         Sat Dec  5 12:19:57 +0300 2026
     Последняя смена пароля: Aug 07, 2026

   === 10. Параметры sshd ===
   permitrootlogin          = prohibit-password  [по умолчанию]
   port                     = 22                 [по умолчанию]
   logingracetime           = 120                [по умолчанию]
   maxauthtries             = 6                  [по умолчанию]
   passwordauthentication   = yes                [по умолчанию]
   pubkeyauthentication     = yes                [по умолчанию]

   === 11. Топ-5 процессов по потреблению памяти ===
       PID    PPID USER     %MEM CMD
      5487    2279 deminea+  4.4 /opt/vivaldi/vivaldi-bin --password-store=gnome-libsecret --ozone-platform-hint=wayland --gtk-version=4 --ignore-gpu-blocklist --enable-features=TouchpadOverscrollHistoryNavigation --enable-wayland-ime --disable-features=ExtensionManifestV2Unsupported --force-dark-mode
      3008       1 deminea+  3.8 Telegram -autostart
     32925    2497 deminea+  3.5 /usr/bin/qemu-system-x86_64 -accel kvm -cpu host -machine q35 -m 7819 -smp 32 -kernel /opt/docker-desktop/linuxkit/kernel -append init=/initd loglevel=1 root=/dev/vdb rootfstype=erofs ro vsyscall=emulate panic=0 eth0.dhcp eth1.dhcp linuxkit.unified_cgroup_hierarchy=1    virtio_net.disable_csum=1  vpnkit.connect=tcp+connect://192.168.65.1:1999 console=ttyS0 -serial pipe:/tmp/qemu-console3986299513/fifo -netdev socket,id=net1,fd=3 -device virtio-net-pci,netdev=net1,mac=a6:ae:fe:ef:98:c4 -vga none -nographic -monitor none -drive if=none,file=/home/deminearchiver/.docker/desktop/vms/0/data/Docker.raw,format=raw,id=hd0 -device virtio-blk-pci,drive=hd0,serial=dummyserial -drive if=none,file=/opt/docker-desktop/linuxkit/desktop.img,format=raw,id=hd1,readonly=on -device virtio-blk-pci,drive=hd1,serial=dummyserial -object memory-backend-memfd,id=mem,size=7819M,share=on -numa node,memdev=mem -chardev socket,id=char0,path=/home/deminearchiver/.docker/desktop/virtiofs.sock0 -device vhost-user-fs-pci,queue-size=1024,chardev=char0,tag=virtiofs0
      2334    2279 deminea+  3.2 qs -c ii
      6454    5515 deminea+  2.2 /opt/vivaldi/vivaldi-bin --type=renderer --crashpad-handler-pid=5500 --enable-crash-reporter=,stable --change-stack-guard-on-fork=enable --enable-experimental-web-platform-features --ozone-platform=wayland --lang=en-US --num-raster-threads=4 --enable-main-frame-before-activation --renderer-client-id=1269 --running-vivaldi --launch-time-ticks=624472646 --shared-files=v8_context_snapshot_data:100 --field-trial-handle=3,i,3654362886780598279,15381187173909459210,262144 --enable-features=CanvasDrawElement,CookieIndicesHeader,CookieSameSiteConsidersRedirectChain,CreateImageBitmapOrientationNone,CriticalClientHint,DocumentPolicyNegotiation,EnableCanvas2DLayers,ExperimentalContentSecurityPolicyFeatures,GlobalPrivacyControlTest,HTMLProcessingInstruction,HstsTopLevelNavigationsOnly,OriginIsolationHeader,PrefetchCookieIndices,ResponsiveIframes,SpecCompliantXmlMimeTypes,ThirdPartyStoragePartitioning,TouchpadOverscrollHistoryNavigation,VivaldiChromePages,VivaldiCssMods,VivaldiHorizontalPinnedTabs,VivaldiInternalPageReaderMode,VivaldiNewNoteEditor,VivaldiUseNewUrlSanitizer --disable-features=ExtensionManifestV2Unsupported --variations-seed-version --pseudonymization-salt-handle=7,i,6028601251093493571,3216461870945795728,4 --trace-process-track-uuid=3190710175417977875

   === 12. Подозрительные учётные записи ===
   Пользователи с пустым паролем в /etc/shadow:
     Не обнаружено
   Пользователи с UID 0 (кроме root):
     Не обнаружено

   === 13. Файлы с suid в /usr/bin и /usr/sbin ===
   -rwsr-xr-x 1 root root 369832 Jul 20  2024 /usr/bin/cdda2wav
   -rwsr-xr-x 1 root root 524648 Jul 20  2024 /usr/bin/cdrecord
   -rwsr-xr-x 1 root root  60120 Nov 28 23:44 /usr/bin/chage
   -rwsr-xr-x 1 root root  26784 Sep 21 14:54 /usr/bin/chfn
   -rwsr-xr-x 1 root root  22688 Sep 21 14:54 /usr/bin/chsh
   -rwsr-xr-x 1 root root  34992 Aug 18 21:28 /usr/bin/fusermount
   -rwsr-xr-x 1 root root  34992 Sep  9 13:29 /usr/bin/fusermount3
   -rwsr-xr-x 1 root root  35000 Oct 26 13:28 /usr/bin/fusermount-glusterfs
   -rwsr-xr-x 1 root root  71864 Nov 28 23:44 /usr/bin/gpasswd
   -rwsr-xr-x 1 root root  47184 Oct 24 17:10 /usr/bin/ksu
   -rwsr-xr-x 1 root root  43168 Sep 21 14:54 /usr/bin/mount
   -rwsr-sr-x 1 root root  56232 Oct 16 09:59 /usr/bin/mount.cifs
   -rws--x--x 1 root root 100864 Nov 18 23:27 /usr/bin/mount.nfs
   -rwsr-xr-x 1 root root  18600 Sep 21 14:54 /usr/bin/newgrp
   -rwsr-xr-x 1 root root  47152 Nov 19 15:36 /usr/bin/nvidia-modprobe
   -rwsr-xr-x 1 root root  80792 Nov 28 23:44 /usr/bin/passwd
   -rwsr-xr-x 1 root root  26792 Oct 16 01:16 /usr/bin/pkexec
   -rwsr-xr-x 1 root root 324168 Jul 20  2024 /usr/bin/readcd
   -rwsr-xr-x 1 root root 126448 Jul 20  2024 /usr/bin/rscsi
   -rwsr-xr-x 1 root root  55456 Sep 21 14:54 /usr/bin/su
   -rwsr-xr-x 1 root root 261304 Oct 24 17:00 /usr/bin/sudo
   -rwsr-xr-x 1 root root  34984 Sep 21 14:54 /usr/bin/umount
   -rwsr-sr-x 1 root root  30808 Sep 27 09:23 /usr/bin/unix_chkpwd

   === 14. Диски ===
   Диск    | Объём  | Сектор(Б) | Секторов   | Модель
   sda     | 111.8G | 512       | 234441648  | AMD R5SL120G
   nvme0n1 | 931.5G | 512       | 1953525168 | Samsung SSD 9100 PRO 1TB
   nvme1n1 | 953.9G | 512       | 2000409264 | MTFDKBA1T0QGN-1BN1AABGA

   === 15. Разделы ===
   Раздел    | Диск    | Размер | Таблица | PARTUUID
   sda1      | sda     | 111.8G | dos     | db986370-01
   nvme0n1p1 | nvme0n1 | 200M   | gpt     | 65cdc150-f662-41d4-9dda-4af2a9cf4c32
   nvme0n1p2 | nvme0n1 | 16M    | gpt     | 5ca52ede-7f93-42a9-bca6-d61dc51a8d4f
   nvme0n1p3 | nvme0n1 | 256G   | gpt     | 4b95d0d7-2af0-4c4c-b074-5d0522e5b924
   nvme0n1p4 | nvme0n1 | 857M   | gpt     | c0d29b31-70da-40ff-9757-b709b03a286e
   nvme0n1p5 | nvme0n1 | 2G     | gpt     | f4475f43-9956-496f-b4cc-73476e5f8969
   nvme0n1p6 | nvme0n1 | 16G    | gpt     | 9420d6b9-e99b-4712-a45a-84b02785bf74
   nvme0n1p7 | nvme0n1 | 656.5G | gpt     | 4264613b-39cf-42a1-917d-c23712ebddf7
   nvme1n1p1 | nvme1n1 | 270G   | gpt     | 7d35ba4a-5ba9-4e7c-86e0-23fbec643b7f
   nvme1n1p2 | nvme1n1 | 512G   | gpt     | 1e6dd0a8-7510-440c-968d-394bc909897f

   === 16. Файловые системы ===
   Устройство     | Тип ФС | UUID                                 | Метка        | Размер | Занято | Исп.%
   /dev/sda1      | ntfs   | 8AE02131E02124C3                     | Victor (SSD) | 111.8G | —      | —
   /dev/nvme0n1p1 | vfat   | 9EE1-99F6                            | —            | 200M   | —      | —
   /dev/nvme0n1p2 | —      | —                                    | —            | 16M    | —      | —
   /dev/nvme0n1p3 | ntfs   | 108AE22E8AE20FD0                     | —            | 256G   | —      | —
   /dev/nvme0n1p4 | ntfs   | 0E7E57AD7E578C79                     | —            | 857M   | —      | —
   /dev/nvme0n1p5 | vfat   | 7EB9-FB27                            | —            | 2.0G   | 1.0G   | 51%
   /dev/nvme0n1p6 | swap   | 39264bf5-934d-4391-a88e-a97449919b7f | —            | 16G    | —      | —
   /dev/nvme0n1p7 | ext4   | 9901aad2-94dd-46f6-9324-3ef48cd8fbac | —            | 646G   | 507G   | 83%
   /dev/nvme1n1p1 | ntfs   | D6101F4A101F30CB                     | Work         | 270G   | 261G   | 97%
   /dev/nvme1n1p2 | ntfs   | 344C5E674C5E23C0                     | Media        | 512G   | 435G   | 85%

   === 17. Точки монтирования ===
   Источник       | Точка монтирования | Тип ФС | Опции
   /dev/nvme0n1p7 | /                  | ext4   | rw,noatime
   /dev/nvme0n1p5 | /efi               | vfat   | rw,relatime,fmask=0137,dmask=0027,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro
   /dev/nvme1n1p1 | /mnt/d             | ntfs3  | rw,relatime,uid=1000,gid=1000,dmask=0022,fmask=0133,windows_names,acl,iocharset=utf8,prealloc,ads
   /dev/nvme1n1p2 | /mnt/f             | ntfs3  | rw,relatime,uid=1000,gid=1000,dmask=0022,fmask=0133,windows_names,acl,iocharset=utf8,prealloc,ads

   Сверка с /etc/fstab:
     Все записи /etc/fstab смонтированы (несмонтированных записей не обнаружено).

   === 18. LVM ===
   LVM не используется

   === 19. Docker ===
   Docker не установлен
   ```

5. Содержимое журнала запусков ([report.log](PASSPORT/log/report.log)):

   ```text
   Скрипт инвентаризации (v5) был запущен: 2026-12-05 14:48:44 (пользователь: deminearchiver, режим: sudo (пользователь: deminearchiver), отчёт: PASSPORT/inventory.txt)
   Скрипт инвентаризации (v5) был запущен: 2026-12-05 14:48:46 (пользователь: deminearchiver, режим: sudo (пользователь: deminearchiver), отчёт: PASSPORT/inventory_docker_stopped.txt)
   Скрипт инвентаризации (v5) был запущен: 2026-12-05 14:48:48 (пользователь: deminearchiver, режим: sudo (пользователь: deminearchiver), отчёт: PASSPORT/inventory_no_docker.txt)
   ```

---

## Ответы на контрольные вопросы и задания

1. **Чем контейнер отличается от виртуальной машины? Какие механизмы ядра Linux обеспечивают изоляцию контейнера?**

   Контейнер не содержит собственной ОС и отдельного ядра — он выполняется как изолированный процесс поверх общего ядра Linux, благодаря чему запускается за секунды и потребляет значительно меньше памяти и диска. Виртуальная машина эмулирует аппаратное обеспечение через гипервизор и загружает собственное ядро и полноценную ОС, обеспечивая более сильную изоляцию и возможность запуска другой ОС, но с более высокими накладными расходами.

   Изоляцию контейнеров обеспечивают механизмы ядра Linux:
   - **пространства имён (`namespaces`)** — ограничивают видимость процессов (`pid`), сети (`net`), файловой системы и точек монтирования (`mnt`), имени узла (`uts`), межпроцессного взаимодействия (`ipc`), пользователей (`user`) и cgroup (`cgroup`);
   - **контрольные группы (`cgroups`)** — ограничивают и учитывают ресурсы (CPU, ОЗУ, блочный ввод-вывод, число процессов);
   - **слоистая файловая система** (например, `overlayfs`) — объединяет read-only слои образа и тонкий изменяемый слой контейнера.

2. **Чем образ отличается от контейнера? Что происходит с данными в контейнере при его удалении? Почему `nano` не появился в исходном образе `ubuntu`, когда вы установили его в контейнере?**

   **Образ** — неизменяемый шаблон из слоёв только для чтения, содержащий файлы приложения и параметры запуска. **Контейнер** — экземпляр образа, к которому поверх слоёв образа подключён собственный тонкий изменяемый слой для записи.

   При удалении контейнера его изменяемый слой удаляется безвозвратно вместе со всеми записанными в него файлами (сохраняются только данные во внешних каталогах `bind mount` и именованных томах `volume`). При установке `nano` в контейнере `base` изменения записались только в изменяемый слой `base` (что подтвердил `docker diff base`), слои исходного образа `ubuntu` не менялись, поэтому в новом контейнере из `ubuntu` команда `which nano` завершилась с кодом `1`.

3. **Что делает `docker commit` и что показывает `docker diff`? Какой слой контейнера попадает в новый образ, а что в образ не попадает?**

   Команда `docker diff` показывает список изменений в файловой системе контейнера относительно базового образа с пометками `A` (файл/каталог добавлен), `C` (изменён) и `D` (удалён). Команда `docker commit` фиксирует текущий изменяемый слой контейнера как новый неизменяемый слой и создаёт из него новый образ.

   В новый образ попадает только содержимое изменяемого слоя ФС контейнера и его метаданные запуска; содержимое смонтированных томов (`volume`), каталогов (`bind mount`) и `tmpfs` в образ **не попадает**.

4. **Чем образ, созданный через `commit`, хуже образа из `Dockerfile`? Назовите не менее трёх причин и скажите, в каких случаях `commit` всё же уместен.**

   Основные недостатки образа, полученного через `docker commit`:
   - **невоспроизводимость и непрозрачность:** в истории слоёв (`docker image history`) не видно выполненных команд (для `my_ubuntu_nano` отображается лишь `/bin/bash`), сборку нельзя хранить в системе контроля версий и автоматически повторить;
   - **избыточный размер и мусор:** в образ попадают кэши пакетного менеджера, временные файлы и история оболочки (`my_ubuntu_nano` занял `238MB` со слоем `46.5MB` против `119MB` и слоя `1.33MB` у `my-ubuntu:1.0` из `Dockerfile`);
   - **риск утечки секретов и сложная поддержка:** в слой могут случайно попасть введённые пароли и ключи, а обновление базового образа ради патчей безопасности требует ручного повторения всех действий.

   Команда `docker commit` уместна для быстрого локального эксперимента, отладки или сохранения снимка проблемного контейнера для расследования инцидента.

5. **Был ли контейнер MySQL доступен из внешней сети? Почему?**

   Нет, контейнер `wp_db` не был доступен из внешней сети. При его запуске не задавался ключ публикации портов `-p`: порты `3306/tcp` и `33060/tcp` открыты только внутри изолированной сети `wp_net` (в выводе `ss -ltnp` прослушивался только порт `8080` контейнера `wp_web`). Обращаться к `wp_db` мог только `wp_web` внутри сети `wp_net`.

6. **Почему сайт после пересоздания контейнеров в Блоке Б остался доступным и с теми же данными?**

   Данные базы MySQL хранились за пределами контейнера в каталоге `/wp/db_data` (`-v /wp/db_data:/var/lib/mysql`), а контент WordPress — в `/wp/wp_data` (`-v /wp/wp_data:/var/www/html/wp-content`). Удаление контейнеров (`docker rm -f wp_db wp_web`) уничтожило только их изменяемые слои, а каталоги в `/wp` остались на диске. Новые контейнеры подключили те же каталоги, сеть `wp_net` и те же параметры доступа из `/wp/db.env` и `/wp/wp.env`, поэтому запись `Lab 5 Docker Persistence Test` сохранилась.

7. **Как в Docker автоматически запускать контейнеры при старте системы без `docker-compose`?**

   Задав политику перезапуска ключом `--restart` при `docker run` (или `docker update --restart=... <контейнер>`), например `--restart unless-stopped` (автоматический запуск после перезагрузки и при сбоях, кроме ручной остановки) или `--restart always`, при включённой в автозагрузку службе `docker.service` (`systemctl enable docker`).

8. **Как поставить конкретную версию образа и почему тег `latest` нежелателен в учебных и производственных конфигурациях?**

   Конкретную версию задают явным тегом после двоеточия (например, `ubuntu:24.04`, `mysql:8.0`, `wordpress:6.8-php8.3-apache`) либо привязкой к неизменяемому дайджесту `@sha256:...`. Тег `latest` — скользящая ссылка на последнюю опубликованную сборку: со временем под тем же именем скачивается другая версия ПО с потенциально несовместимыми изменениями, что нарушает воспроизводимость и может привести к неожиданным сбоям.

9. **Как в Linux посмотреть строку запуска процесса (команду и её ключи), в том числе процесса контейнера?**

   Через `ps` (`ps -ef`, `ps auxww`, `ps -p <PID> -o pid,ppid,cmd --no-headers`) либо чтением файла `/proc/<PID>/cmdline` (аргументы разделены нулевым байтом: `tr '\0' ' ' < /proc/<PID>/cmdline`). Для контейнера также применимы `docker top <контейнер>` и `docker inspect -f '{{.Config.Entrypoint}} {{.Config.Cmd}}' <контейнер>`.

10. **В чём преимущество передачи параметров через файл (`--env-file`) по сравнению с ключами `-e` в командной строке?**

    Значения, переданные через `-e`, сохраняются в истории оболочки (`~/.bash_history`), логах терминала и кратковременно видны в аргументах запуска процесса (`ps`, `/proc/<PID>/cmdline`). Передача через `--env-file` выносит секреты из командной строки в отдельный файл, доступ к которому ограничивается правами ФС (`chmod 600`), и упрощает повторное использование конфигурации (при этом сам файл остаётся секретом и не должен публиковаться с реальными паролями).

11. **Чем опасна команда `docker rm -f $(docker ps -aq)`? Зачем в однострочнике нужен запрос подтверждения и что происходит с данными в bind mount после такой очистки?**

    Команда без запроса подтверждения принудительно (`SIGKILL`, без корректной остановки сервисов) удаляет **все** контейнеры — как работающие, так и остановленные, включая посторонние и важные службы — с безвозвратной потерей их изменяемых слоёв. Запрос точного подтверждения (`I AM SURE`) защищает от случайного выполнения, а `xargs -r` исключает ошибку при пустом списке ID. Данные в смонтированных каталогах (`bind mount`, например `/wp/db_data`) при удалении контейнеров **сохраняются** на диске.

12. **Как ваш скрипт определяет, что Docker установлен и работает? Что покажет скрипт, если служба остановлена?**

    В [script_passport_v5.sh](script_passport_v5.sh) наличие утилиты `docker` проверяется на Этапе 0 функцией `check_tool docker docker-ce optional` (внутри вызывается `command -v docker`): при отсутствии `docker` устанавливается `HAS_DOCKER=0`, в раздел `19. Docker` выводится `Docker не установлен`, и скрипт завершается с кодом `0`. Если `docker` найден, проверяется статус службы командой `systemctl is-active docker`: при статусе `active` собираются версии клиента и сервера, список образов и запущенных контейнеров; если служба остановлена, вызовы `docker` пропускаются, и в раздел `19. Docker` выводится строка `Docker установлен, служба не запущена`.

## Вывод

В ходе выполнения практической работы №5 освоены практические приёмы контейнеризации в Linux с использованием Docker:

- проверена работа службы `docker.service` (Docker Engine `29.10.1`, драйвер хранения `overlayfs`), выполнен тестовый запуск `hello-world` и проанализированы этапы обработки запроса клиентом и демоном;
- изучен жизненный цикл контейнера (`created` -> `running` -> `exited`), режимы запуска (`-d`, `-it`, `--rm`, ограничения `--memory` и `--cpus`), соответствие PID процессов в пространстве имён контейнера и корневом пространстве (`docker top`, `ps -ef`, `/proc/<PID>/status`, `pstree`), а также написан и проверен защищённый однострочник массового удаления контейнеров с подтверждением `I AM SURE` и `xargs -r`;
- проведено сравнение создания образа через `docker commit` (`my_ubuntu_nano`, `238MB`) и воспроизводимой сборки из [Dockerfile](Dockerfile) (`my-ubuntu:1.0`, `119MB`, прозрачная история слоёв `buildkit.dockerfile.v0`);
- отработаны механизмы хранения и сетевого взаимодействия: `bind mount`, именованный том `my_data`, `docker cp`, публикация порта `-p 8080:80` и разрешение имён контейнеров по встроенному DNS в пользовательской сети `my_network`;
- развёрнута двухконтейнерная связка `WordPress` (`wordpress:6.8-php8.3-apache`) + `MySQL` (`mysql:8.0`) в изолированной сети `wp_net` с сохранением данных в `/wp`, последующим пересозданием через защищённые файлы `--env-file` (`chmod 600`) и ограничениями `--memory=512m --cpus=0.5`, подтверждена сохранность опубликованной записи;
- разработан и протестирован скрипт [script_passport_v5.sh](script_passport_v5.sh) (формат `v5`), дополняющий системный паспорт разделом `19. Docker`, с проверкой трёх состояний Docker (работает с контейнерами, служба остановлена, Docker не установлен), отказа непривилегированному пользователю и очистки `PASSPORT/tmp/` при `SIGINT`.
