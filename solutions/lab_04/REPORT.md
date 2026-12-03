# Отчёт по практической работе №4: "Подсистема хранения Linux: диски, файловые системы, LVM"

## Цель работы

Освоить подсистему хранения Linux: блочные устройства, разделы, файловые системы, монтирование и автомонтирование, логические тома LVM (линейные, чередующиеся, зеркальные), снапшоты и восстановление после отказа диска; развить навыки программирования на `bash`, доработав скрипт инвентаризации для описания дисковой подсистемы.

## Ход работы

### Часть 1. Подключение диска и монтирование файловой системы

1. Определение параметров диска `/dev/nvme1n1` (`lsblk`, `blockdev --getss`, `blockdev --getsz`) и создание раздела `/dev/nvme1n1p3` объёмом `1 GiB` в таблице разделов GPT утилитой `fdisk` (начальный сектор `1639974912`, конечный `1642072063`, `2097152` сектора):

   ```text
   $ lsblk -o NAME,SIZE,TYPE,PTTYPE,FSTYPE,MOUNTPOINTS /dev/nvme1n1
   NAME          SIZE TYPE PTTYPE FSTYPE MOUNTPOINTS
   nvme1n1     953.9G disk gpt
   ├─nvme1n1p1   270G part gpt    ntfs   /mnt/d
   ├─nvme1n1p2   512G part gpt    ntfs   /mnt/f
   └─nvme1n1p3     1G part gpt    ext4   /mnt/disk1

   $ sudo blockdev --getss /dev/nvme1n1
   512
   $ sudo blockdev --getsz /dev/nvme1n1
   2000409264

   $ sudo LC_ALL=C fdisk -l /dev/nvme1n1
   Disk /dev/nvme1n1: 953.87 GiB, 1024209543168 bytes, 2000409264 sectors
   Disk model: MTFDKBA1T0QGN-1BN1AABGA
   Units: sectors of 1 * 512 = 512 bytes
   Sector size (logical/physical): 512 bytes / 512 bytes
   I/O size (minimum/optimal): 4096 bytes / 4096 bytes
   Disklabel type: gpt
   Disk identifier: C0F996C2-BC0B-4580-A6C7-7159E9083CFF

   Device              Start        End    Sectors  Size Type
   /dev/nvme1n1p1       2048  566233087  566231040  270G Microsoft basic data
   /dev/nvme1n1p2  566233088 1639974911 1073741824  512G Microsoft basic data
   /dev/nvme1n1p3 1639974912 1642072063    2097152    1G Linux filesystem
   ```

2. Создание файловой системы `ext4` (`mkfs.ext4 /dev/nvme1n1p3`), определение `UUID` (`blkid`), монтирование в `/mnt/disk1`, проверка записи/чтения файла и свободного места (`df -h`):

   ```text
   $ sudo blkid /dev/nvme1n1p3
   /dev/nvme1n1p3: UUID="20374719-fb1b-42d5-864c-50b059e5963a" BLOCK_SIZE="4096" TYPE="ext4" PARTUUID="4a86a5cd-f124-4b38-8907-ba541520a605"

   $ echo "Lab 4 Part 1 test file on ext4" | sudo tee /mnt/disk1/test.txt
   Lab 4 Part 1 test file on ext4
   $ cat /mnt/disk1/test.txt
   Lab 4 Part 1 test file on ext4

   $ LC_ALL=C df -h
   Filesystem            Size  Used Avail Use% Mounted on
   /dev/nvme0n1p7        646G  491G  122G  81% /
   devtmpfs              4.0M     0  4.0M   0% /dev
   tmpfs                  16G   84M   16G   1% /dev/shm
   efivarfs              128K   25K   99K  20% /sys/firmware/efi/efivars
   tmpfs                 6.2G  8.3M  6.2G   1% /run
   none                  1.0M     0  1.0M   0% /run/credentials/systemd-journald.service
   /dev/nvme0n1p5        2.0G  1.0G 1021M  51% /efi
   tmpfs                  16G   53M   16G   1% /tmp
   /dev/nvme1n1p1        270G  261G  9.1G  97% /mnt/d
   /dev/nvme1n1p2        512G  435G   78G  85% /mnt/f
   tmpfs                 3.1G  3.4M  3.1G   1% /run/user/1000
   google-drive{_p9vl}:  5.0T  629G  4.4T  13% /home/deminearchiver/GoogleDrive
   none                  1.0M     0  1.0M   0% /run/credentials/systemd-resolved.service
   /dev/nvme1n1p3        974M  284K  947M   1% /mnt/disk1
   ```

---

### Часть 2. Получение информации и изменение параметров файловой системы

1. Определение устройства корневой ФС (`findmnt -no SOURCE /`), извлечение параметров суперблока через `tune2fs -l` и просмотр статистики по блокам и inode (`df -h /`, `df -i /`):

   ```text
   $ findmnt -no SOURCE /
   /dev/nvme0n1p7

   $ sudo LC_ALL=C tune2fs -l /dev/nvme0n1p7 | grep -E 'Filesystem magic number|Filesystem state|Inode count|Block count|Reserved block count|Free blocks|Free inodes|Block size|Last write time|Mount count'
   Filesystem magic number:  0xEF53
   Filesystem state:         clean
   Inode count:              43024384
   Block count:              172087808
   Reserved block count:     8604389
   Free blocks:              40688481
   Free inodes:              38953501
   Block size:               4096
   Last write time:          Thu Dec  3 14:53:35 2026
   Mount count:              318

   $ LC_ALL=C df -h /
   Filesystem      Size  Used Avail Use% Mounted on
   /dev/nvme0n1p7  646G  491G  122G  81% /

   $ LC_ALL=C df -i /
   Filesystem       Inodes   IUsed    IFree IUse% Mounted on
   /dev/nvme0n1p7 43024384 4070999 38953385   10% /
   ```

   | Параметр корневой ФС (`/dev/nvme0n1p7`) | Значение |
   | :--- | :--- |
   | Магическое число ФС (`Filesystem magic number`) | `0xEF53` |
   | Состояние ФС (`Filesystem state`) | `clean` |
   | Число inode (`Inode count`) | `43024384` |
   | Число блоков (`Block count`) | `172087808` |
   | Зарезервировано блоков для `root` (`Reserved block count`) | `8604389` (~5 %) |
   | Число свободных блоков (`Free blocks`) | `40688481` |
   | Число свободных inode (`Free inodes`) | `38953501` |
   | Время последней записи (`Last write time`) | `Thu Dec 3 14:53:35 2026` |
   | Число монтирований с последней проверки (`Mount count`) | `318` |
   | Размер блока ФС (`Block size`) | `4096` байт (8 логических секторов по `512` байт) |

2. Изменение доли резервируемых блоков на `/dev/nvme1n1p3` (`5 %` -> `1 %`) командой `tune2fs -m 1`:

   ```text
   # До изменения (5 % по умолчанию):
   $ sudo LC_ALL=C tune2fs -l /dev/nvme1n1p3 | grep -E 'Block count|Reserved block count|Block size'
   Block count:              262144
   Reserved block count:     13107
   Block size:               4096

   # Изменение резерва до 1 %:
   $ sudo tune2fs -m 1 /dev/nvme1n1p3
   tune2fs 1.47.4 (6-Mar-2025)
   Setting reserved blocks percentage to 1% (2621 blocks)

   # После изменения:
   $ sudo LC_ALL=C tune2fs -l /dev/nvme1n1p3 | grep -E 'Block count|Reserved block count|Block size'
   Block count:              262144
   Reserved block count:     2621
   Block size:               4096
   ```

   Число зарезервированных для `root` блоков уменьшилось с `13107` (5 %) до `2621` (1 %).

---

### Часть 3. Изменение размера раздела и файловой системы

1. Фиксация исходного размера ФС и раздела и размонтирование `/mnt/disk1`:

   ```text
   $ LC_ALL=C df -hT /mnt/disk1
   Filesystem     Type  Size  Used Avail Use% Mounted on
   /dev/nvme1n1p3 ext4  974M  284K  947M   1% /mnt/disk1

   $ sudo umount /mnt/disk1

   $ sudo LC_ALL=C fdisk -l /dev/nvme1n1
   Disk /dev/nvme1n1: 953.87 GiB, 1024209543168 bytes, 2000409264 sectors
   Disk model: MTFDKBA1T0QGN-1BN1AABGA
   Units: sectors of 1 * 512 = 512 bytes
   Sector size (logical/physical): 512 bytes / 512 bytes
   I/O size (minimum/optimal): 4096 bytes / 4096 bytes
   Disklabel type: gpt
   Disk identifier: C0F996C2-BC0B-4580-A6C7-7159E9083CFF

   Device              Start        End    Sectors  Size Type
   /dev/nvme1n1p1       2048  566233087  566231040  270G Microsoft basic data
   /dev/nvme1n1p2  566233088 1639974911 1073741824  512G Microsoft basic data
   /dev/nvme1n1p3 1639974912 1642072063    2097152    1G Linux filesystem
   ```

2. Увеличение раздела `/dev/nvme1n1p3` с `1 GiB` до `2 GiB` утилитой `fdisk` (удаление записи раздела `3` и повторное создание с тем же начальным сектором `1639974912` и размером `+2G` с сохранением сигнатуры ФС):

   ```text
   $ sudo LC_ALL=C fdisk -l /dev/nvme1n1
   Disk /dev/nvme1n1: 953.87 GiB, 1024209543168 bytes, 2000409264 sectors
   Disk model: MTFDKBA1T0QGN-1BN1AABGA
   Units: sectors of 1 * 512 = 512 bytes
   Sector size (logical/physical): 512 bytes / 512 bytes
   I/O size (minimum/optimal): 4096 bytes / 4096 bytes
   Disklabel type: gpt
   Disk identifier: C0F996C2-BC0B-4580-A6C7-7159E9083CFF

   Device              Start        End    Sectors  Size Type
   /dev/nvme1n1p1       2048  566233087  566231040  270G Microsoft basic data
   /dev/nvme1n1p2  566233088 1639974911 1073741824  512G Microsoft basic data
   /dev/nvme1n1p3 1639974912 1644169215    4194304    2G Linux filesystem
   ```

3. Проверка ФС (`e2fsck -f`), расширение ФС до нового размера раздела (`resize2fs`), повторное монтирование в `/mnt/disk1` и проверка целостности файла и выросшего объёма:

   ```text
   $ sudo LC_ALL=C e2fsck -f /dev/nvme1n1p3
   e2fsck 1.47.4 (6-Mar-2025)
   Pass 1: Checking inodes, blocks, and sizes
   Pass 2: Checking directory structure
   Pass 3: Checking directory connectivity
   Pass 4: Checking reference counts
   Pass 5: Checking group summary information
   /dev/nvme1n1p3: 13/65536 files (0.0% non-contiguous), 13020/262144 blocks

   $ sudo LC_ALL=C resize2fs /dev/nvme1n1p3
   resize2fs 1.47.4 (6-Mar-2025)
   Resizing the filesystem on /dev/nvme1n1p3 to 524288 (4k) blocks.
   The filesystem on /dev/nvme1n1p3 is now 524288 (4k) blocks long.

   $ sudo mount /dev/nvme1n1p3 /mnt/disk1
   $ findmnt /mnt/disk1
   TARGET     SOURCE         FSTYPE OPTIONS
   /mnt/disk1 /dev/nvme1n1p3 ext4   rw,relatime

   $ cat /mnt/disk1/test.txt
   Lab 4 Part 1 test file on ext4

   $ LC_ALL=C df -hT /mnt/disk1
   Filesystem     Type  Size  Used Avail Use% Mounted on
   /dev/nvme1n1p3 ext4  2.0G  284K  1.9G   1% /mnt/disk1
   ```

   Число секторов раздела увеличилось с `2097152` (`1G`) до `4194304` (`2G`), число блоков ФС `ext4` (по 4 КиБ) выросло с `262144` до `524288`, размер в `df -hT` увеличился с `974M` до `2.0G`, файл `/mnt/disk1/test.txt` сохранился без повреждений.

---

### Часть 4. Логические тома LVM

Схема распределения разделов и логических томов:

| Разделы (`Linux LVM`, по `2 GiB`) | VG | LV | Тип отображения | Точка монтирования |
| :--- | :--- | :--- | :--- | :--- |
| `/dev/nvme1n1p4`, `/dev/nvme1n1p5` | `gr01` | `lv_linear` (`3 GiB` -> `4 GiB`) | линейный (`linear`) | `/mnt/vol1` |
| `/dev/nvme1n1p6`, `/dev/nvme1n1p7` | `gr02` | `lv_stripe` (`3.99 GiB`) | чередующийся (`striped`, `-i 2 -I 64`) | `/mnt/vol2` |
| `/dev/nvme1n1p8`, `/dev/nvme1n1p9` | `gr03` | `lv_mirror` (`1 GiB`) | зеркальный (`raid1`, `-m 1`) | `/mnt/vol3` |
| `/dev/nvme1n1p10` | добавлен в `gr01` | расширение `lv_linear` (`+1 GiB`) | линейный | `/mnt/vol1` |

1. Создание 7 разделов типа `Linux LVM` (`E6D6D379-F507-44C2-A23C-238F2A3DF928`) по `2 GiB` (`nvme1n1p4`–`nvme1n1p10`) и инициализация физических томов (`pvcreate`):

   ```text
   $ sudo pvcreate /dev/nvme1n1p{4..10}
     Physical volume "/dev/nvme1n1p4" successfully created.
     Physical volume "/dev/nvme1n1p5" successfully created.
     Physical volume "/dev/nvme1n1p6" successfully created.
     Physical volume "/dev/nvme1n1p7" successfully created.
     Physical volume "/dev/nvme1n1p8" successfully created.
     Physical volume "/dev/nvme1n1p9" successfully created.
     Physical volume "/dev/nvme1n1p10" successfully created.

   $ sudo LC_ALL=C pvs
     PV              VG Fmt  Attr PSize PFree
     /dev/nvme1n1p10    lvm2 ---  2.00g 2.00g
     /dev/nvme1n1p4     lvm2 ---  2.00g 2.00g
     /dev/nvme1n1p5     lvm2 ---  2.00g 2.00g
     /dev/nvme1n1p6     lvm2 ---  2.00g 2.00g
     /dev/nvme1n1p7     lvm2 ---  2.00g 2.00g
     /dev/nvme1n1p8     lvm2 ---  2.00g 2.00g
     /dev/nvme1n1p9     lvm2 ---  2.00g 2.00g
   ```

2. Создание групп томов `gr01`, `gr02`, `gr03`, логических томов (`lv_linear`, `lv_stripe`, `lv_mirror`), файловых систем `ext4` и монтирование в `/mnt/vol1`, `/mnt/vol2`, `/mnt/vol3` (размер физического экстента `PE Size` — `4.00 MiB`; синхронизация `lv_mirror` достигла `100.00%`):

   ```bash
   # gr01 (linear, 3G)
   sudo vgcreate gr01 /dev/nvme1n1p4 /dev/nvme1n1p5
   sudo lvcreate -L 3G -n lv_linear gr01
   sudo mkfs.ext4 -q /dev/gr01/lv_linear
   sudo mkdir -p /mnt/vol1 && sudo mount /dev/gr01/lv_linear /mnt/vol1

   # gr02 (striped, -i 2 -I 64, 100%FREE)
   sudo vgcreate gr02 /dev/nvme1n1p6 /dev/nvme1n1p7
   sudo lvcreate -i 2 -I 64 -l 100%FREE -n lv_stripe gr02
   sudo mkfs.ext4 -q /dev/gr02/lv_stripe
   sudo mkdir -p /mnt/vol2 && sudo mount /dev/gr02/lv_stripe /mnt/vol2

   # gr03 (raid1, -m 1, 1G)
   sudo vgcreate gr03 /dev/nvme1n1p8 /dev/nvme1n1p9
   sudo lvcreate --type raid1 -m 1 -L 1G -n lv_mirror gr03
   sudo mkfs.ext4 -q /dev/gr03/lv_mirror
   sudo mkdir -p /mnt/vol3 && sudo mount /dev/gr03/lv_mirror /mnt/vol3
   ```

   Сводные параметры созданных групп и томов (`lsblk`, `vgs`, `vgdisplay`, `lvs`, `lvdisplay`, `df -hT`):

   ```text
   $ lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS /dev/nvme1n1
   NAME                          SIZE TYPE FSTYPE      MOUNTPOINTS
   nvme1n1                     953.9G disk
   ├─nvme1n1p1                   270G part ntfs        /mnt/d
   ├─nvme1n1p2                   512G part ntfs        /mnt/f
   ├─nvme1n1p3                     2G part ext4        /mnt/disk1
   ├─nvme1n1p4                     2G part LVM2_member
   │ └─gr01-lv_linear              3G lvm  ext4        /mnt/vol1
   ├─nvme1n1p5                     2G part LVM2_member
   │ └─gr01-lv_linear              3G lvm  ext4        /mnt/vol1
   ├─nvme1n1p6                     2G part LVM2_member
   │ └─gr02-lv_stripe              4G lvm  ext4        /mnt/vol2
   ├─nvme1n1p7                     2G part LVM2_member
   │ └─gr02-lv_stripe              4G lvm  ext4        /mnt/vol2
   ├─nvme1n1p8                     2G part LVM2_member
   │ ├─gr03-lv_mirror_rmeta_0      4M lvm
   │ │ └─gr03-lv_mirror            1G lvm  ext4        /mnt/vol3
   │ └─gr03-lv_mirror_rimage_0     1G lvm
   │   └─gr03-lv_mirror            1G lvm  ext4        /mnt/vol3
   ├─nvme1n1p9                     2G part LVM2_member
   │ ├─gr03-lv_mirror_rmeta_1      4M lvm
   │ │ └─gr03-lv_mirror            1G lvm  ext4        /mnt/vol3
   │ └─gr03-lv_mirror_rimage_1     1G lvm
   │   └─gr03-lv_mirror            1G lvm  ext4        /mnt/vol3
   └─nvme1n1p10                    2G part LVM2_member

   $ sudo LC_ALL=C vgs
     VG   #PV #LV #SN Attr    VSize VFree
     gr01   2   1   0 wz--n-- 3.99g 1016.00m
     gr02   2   1   0 wz--n-- 3.99g       0
     gr03   2   1   0 wz--n-- 3.99g    1.98g

   $ sudo LC_ALL=C vgdisplay gr01 gr02 gr03
     --- Volume group ---
     VG Name               gr01
     Format                lvm2
     VG Access             read/write
     VG Status             resizable
     Cur LV                1
     Cur PV                2
     VG Size               3.99 GiB
     PE Size               4.00 MiB
     Total PE              1022
     Alloc PE / Size       768 / 3.00 GiB
     Free  PE / Size       254 / 1016.00 MiB
     VG UUID               xRAg4Q-botj-rcLX-CLSt-wIlv-R714-2dW8OI

     --- Volume group ---
     VG Name               gr02
     Format                lvm2
     VG Access             read/write
     VG Status             resizable
     Cur LV                1
     Cur PV                2
     VG Size               3.99 GiB
     PE Size               4.00 MiB
     Total PE              1022
     Alloc PE / Size       1022 / 3.99 GiB
     Free  PE / Size       0 / 0
     VG UUID               TiXYPv-uRtl-ZIW6-YOmF-wELx-cc1M-Krry2m

     --- Volume group ---
     VG Name               gr03
     Format                lvm2
     VG Access             read/write
     VG Status             resizable
     Cur LV                1
     Cur PV                2
     VG Size               3.99 GiB
     PE Size               4.00 MiB
     Total PE              1022
     Alloc PE / Size       514 / <2.01 GiB
     Free  PE / Size       508 / 1.98 GiB
     VG UUID               7BFhvN-GVdA-iaJn-BFJC-0pxm-b52q-qXVqoJ

   $ sudo LC_ALL=C lvs -a -o name,vg_name,lv_size,attr,copy_percent,devices
     LV                   VG   LSize Attr       Cpy%Sync Devices
     lv_linear            gr01 3.00g -wi-ao----          /dev/nvme1n1p4(0)
     lv_linear            gr01 3.00g -wi-ao----          /dev/nvme1n1p5(0)
     lv_stripe            gr02 3.99g -wi-ao----          /dev/nvme1n1p6(0),/dev/nvme1n1p7(0)
     lv_mirror            gr03 1.00g rwi-aor--- 100.00   lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
     [lv_mirror_rimage_0] gr03 1.00g iwi-aor---          /dev/nvme1n1p8(1)
     [lv_mirror_rimage_1] gr03 1.00g iwi-aor---          /dev/nvme1n1p9(1)
     [lv_mirror_rmeta_0]  gr03 4.00m ewi-aor---          /dev/nvme1n1p8(0)
     [lv_mirror_rmeta_1]  gr03 4.00m ewi-aor---          /dev/nvme1n1p9(0)

   $ sudo LC_ALL=C lvdisplay gr01/lv_linear gr02/lv_stripe gr03/lv_mirror
     --- Logical volume ---
     LV Path                /dev/gr01/lv_linear
     LV Name                lv_linear
     VG Name                gr01
     LV UUID                vcwJOa-QjIf-bgnQ-WKiw-rZqG-J9LB-p5vKYz
     LV Status              available
     LV Size                3.00 GiB
     Current LE             768
     Segments               2
     Block device           253:0

     --- Logical volume ---
     LV Path                /dev/gr02/lv_stripe
     LV Name                lv_stripe
     VG Name                gr02
     LV UUID                VKJBN4-jkNW-vTtI-Adik-TKEz-Pa9p-MiWkmm
     LV Status              available
     LV Size                3.99 GiB
     Current LE             1022
     Segments               1
     Block device           253:1

     --- Logical volume ---
     LV Path                /dev/gr03/lv_mirror
     LV Name                lv_mirror
     VG Name                gr03
     LV UUID                YVmwiq-3gkL-e2cF-S6Ax-W2Lx-ayHa-hWFh7v
     LV Status              available
     LV Size                1.00 GiB
     Current LE             256
     Mirrored volumes       2
     Segments               1
     Block device           253:6

   $ LC_ALL=C df -hT /mnt/vol1 /mnt/vol2 /mnt/vol3
   Filesystem                 Type  Size  Used Avail Use% Mounted on
   /dev/mapper/gr01-lv_linear ext4  2.9G  792K  2.8G   1% /mnt/vol1
   /dev/mapper/gr02-lv_stripe ext4  3.9G  1.1M  3.7G   1% /mnt/vol2
   /dev/mapper/gr03-lv_mirror ext4  974M  280K  906M   1% /mnt/vol3
   ```

3. Расширение группы `gr01` за счёт `/dev/nvme1n1p10` и онлайн-расширение `lv_linear` вместе с ФС `ext4` на `+1 GiB` без размонтирования (`vgextend` + `lvextend -r`):

   ```text
   # До расширения:
   $ sudo LC_ALL=C vgs gr01
     VG   #PV #LV #SN Attr    VSize VFree
     gr01   2   1   0 wz--n-- 3.99g 1016.00m
   $ sudo LC_ALL=C lvs gr01
     LV        VG   Attr       LSize
     lv_linear gr01 -wi-ao---- 3.00g
   $ LC_ALL=C df -h /mnt/vol1
   Filesystem                  Size  Used Avail Use% Mounted on
   /dev/mapper/gr01-lv_linear  2.9G  792K  2.8G   1% /mnt/vol1

   # Расширение VG и LV + ФС на лету:
   $ sudo vgextend gr01 /dev/nvme1n1p10
     Volume group "gr01" successfully extended
   $ sudo LC_ALL=C lvextend -r -L +1G /dev/gr01/lv_linear
     File system ext4 found on gr01/lv_linear mounted at /mnt/vol1.
     Size of logical volume gr01/lv_linear changed from 3.00 GiB (768 extents) to 4.00 GiB (1024 extents).
     Extending file system ext4 to 4.00 GiB (4294967296 bytes) on gr01/lv_linear...
   resize2fs /dev/dm-0
   resize2fs 1.47.4 (6-Mar-2025)
   Filesystem at /dev/dm-0 is mounted on /mnt/vol1; on-line resizing required
   old_desc_blocks = 1, new_desc_blocks = 1
   The filesystem on /dev/dm-0 is now 1048576 (4k) blocks long.
   resize2fs done
     Extended file system ext4 on gr01/lv_linear.
     Logical volume gr01/lv_linear successfully resized.

   # После расширения (в gr01 осталось <1.99g свободного места для снапшота):
   $ lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS /dev/nvme1n1
   NAME                          SIZE TYPE FSTYPE      MOUNTPOINTS
   nvme1n1                     953.9G disk
   ├─nvme1n1p1                   270G part ntfs        /mnt/d
   ├─nvme1n1p2                   512G part ntfs        /mnt/f
   ├─nvme1n1p3                     2G part ext4        /mnt/disk1
   ├─nvme1n1p4                     2G part LVM2_member
   │ └─gr01-lv_linear              4G lvm  ext4        /mnt/vol1
   ├─nvme1n1p5                     2G part LVM2_member
   │ └─gr01-lv_linear              4G lvm  ext4        /mnt/vol1
   ├─nvme1n1p6                     2G part LVM2_member
   │ └─gr02-lv_stripe              4G lvm  ext4        /mnt/vol2
   ├─nvme1n1p7                     2G part LVM2_member
   │ └─gr02-lv_stripe              4G lvm  ext4        /mnt/vol2
   ├─nvme1n1p8                     2G part LVM2_member
   │ ├─gr03-lv_mirror_rmeta_0      4M lvm
   │ │ └─gr03-lv_mirror            1G lvm  ext4        /mnt/vol3
   │ └─gr03-lv_mirror_rimage_0     1G lvm
   │   └─gr03-lv_mirror            1G lvm  ext4        /mnt/vol3
   ├─nvme1n1p9                     2G part LVM2_member
   │ ├─gr03-lv_mirror_rmeta_1      4M lvm
   │ │ └─gr03-lv_mirror            1G lvm  ext4        /mnt/vol3
   │ └─gr03-lv_mirror_rimage_1     1G lvm
   │   └─gr03-lv_mirror            1G lvm  ext4        /mnt/vol3
   └─nvme1n1p10                    2G part LVM2_member
     └─gr01-lv_linear              4G lvm  ext4        /mnt/vol1

   $ sudo LC_ALL=C vgs gr01
     VG   #PV #LV #SN Attr    VSize  VFree
     gr01   3   1   0 wz--n-- <5.99g <1.99g
   $ sudo LC_ALL=C lvs gr01
     LV        VG   Attr       LSize
     lv_linear gr01 -wi-ao---- 4.00g
   $ LC_ALL=C df -h /mnt/vol1
   Filesystem                  Size  Used Avail Use% Mounted on
   /dev/mapper/gr01-lv_linear  3.9G  792K  3.7G   1% /mnt/vol1
   ```

4. Запись тестовых данных в `/mnt/vol1/data.txt`:

   ```text
   $ printf 'Lab 4 initial line 1\nLab 4 initial line 2\nLab 4 initial line 3\n' | sudo tee /mnt/vol1/data.txt
   Lab 4 initial line 1
   Lab 4 initial line 2
   Lab 4 initial line 3
   ```

---

### Часть 5. Автоматическое монтирование

1. Добавление записей для `lv_linear`, `lv_stripe` и `lv_mirror` в `/etc/fstab` по `UUID` с опцией `nofail` (с предварительным сохранением резервной копии `/etc/fstab.lab4.bak`) и обновление конфигурации `systemd` (`systemctl daemon-reload`):

   ```text
   $ cat /etc/fstab
   # /etc/fstab: static file system information.
   #
   # Use 'blkid' to print the universally unique identifier for a device; this may
   # be used with UUID= as a more robust way to name devices that works even if
   # disks are added and removed. See fstab(5).
   #
   # <file system>             <mount point>  <type>  <options>  <dump>  <pass>
   UUID=7EB9-FB27                            /efi           vfat    fmask=0137,dmask=0027 0 2
   UUID=39264bf5-934d-4391-a88e-a97449919b7f swap           swap    defaults   0 0
   UUID=9901aad2-94dd-46f6-9324-3ef48cd8fbac /              ext4    noatime    0 1
   tmpfs                                     /tmp           tmpfs   defaults,noatime,mode=1777 0 0
   UUID=D6101F4A101F30CB                     /mnt/d         ntfs3   uid=1000,gid=1000,dmask=022,fmask=133,windows_names,nofail 0 0
   UUID=344C5E674C5E23C0                     /mnt/f         ntfs3   uid=1000,gid=1000,dmask=022,fmask=133,windows_names,nofail 0 0
   UUID=0c1ebb7e-0070-4062-b6be-ce3bb225655f /mnt/vol1 ext4 defaults,nofail 0 2
   UUID=a34b57b7-5345-431f-b90a-697f42bbcaba /mnt/vol2 ext4 defaults,nofail 0 2
   UUID=f0952272-8cd5-4eed-bcad-1d9445c6aa89 /mnt/vol3 ext4 defaults,nofail 0 2
   ```

2. Проверка записей `/etc/fstab`: размонтирование всех трёх ФС, повторное монтирование через `mount -a`, валидация `findmnt --verify` и проверка состояния точек монтирования (`findmnt`, `df -h`, юниты `systemd`):

   ```text
   $ sudo umount /mnt/vol1 /mnt/vol2 /mnt/vol3
   $ sudo mount -a
   $ sudo LC_ALL=C findmnt --verify --verbose
   ...
   /mnt/vol1
      [ ] target exists
      [ ] userspace options: nofail
      [ ] UUID=0c1ebb7e-0070-4062-b6be-ce3bb225655f translated to /dev/mapper/gr01-lv_linear
      [ ] source /dev/mapper/gr01-lv_linear exists
      [ ] FS type is ext4
   /mnt/vol2
      [ ] target exists
      [ ] userspace options: nofail
      [ ] UUID=a34b57b7-5345-431f-b90a-697f42bbcaba translated to /dev/mapper/gr02-lv_stripe
      [ ] source /dev/mapper/gr02-lv_stripe exists
      [ ] FS type is ext4
   /mnt/vol3
      [ ] target exists
      [ ] userspace options: nofail
      [ ] UUID=f0952272-8cd5-4eed-bcad-1d9445c6aa89 translated to /dev/mapper/gr03-lv_mirror
      [ ] source /dev/mapper/gr03-lv_mirror exists
      [ ] FS type is ext4
   Success, no errors or warnings detected

   $ findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS | grep -E 'TARGET|/mnt/vol'
   TARGET                                        SOURCE                     FSTYPE      OPTIONS
   ├─/mnt/vol1                                   /dev/mapper/gr01-lv_linear ext4        rw,relatime
   ├─/mnt/vol2                                   /dev/mapper/gr02-lv_stripe ext4        rw,relatime,stripe=16
   └─/mnt/vol3                                   /dev/mapper/gr03-lv_mirror ext4        rw,relatime

   $ LC_ALL=C df -h /mnt/vol1 /mnt/vol2 /mnt/vol3
   Filesystem                  Size  Used Avail Use% Mounted on
   /dev/mapper/gr01-lv_linear  3.9G  796K  3.7G   1% /mnt/vol1
   /dev/mapper/gr02-lv_stripe  3.9G  1.1M  3.7G   1% /mnt/vol2
   /dev/mapper/gr03-lv_mirror  974M  280K  906M   1% /mnt/vol3

   $ systemctl list-units 'mnt-vol*.mount' --no-pager
     UNIT           LOAD   ACTIVE SUB     DESCRIPTION
     mnt-vol1.mount loaded active mounted /mnt/vol1
     mnt-vol2.mount loaded active mounted /mnt/vol2
     mnt-vol3.mount loaded active mounted /mnt/vol3
   ```

3. Проверка автоматического монтирования всех трёх томов после реальной перезагрузки системы (`uptime -s`, `findmnt`, `df -h`):

   ```text
   $ uptime -s
   2026-12-03 16:21:15

   $ findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS | grep -E 'TARGET|/mnt/vol'
   TARGET                                        SOURCE                     FSTYPE      OPTIONS
   ├─/mnt/vol3                                   /dev/mapper/gr03-lv_mirror ext4        rw,relatime
   ├─/mnt/vol1                                   /dev/mapper/gr01-lv_linear ext4        rw,relatime
   ├─/mnt/vol2                                   /dev/mapper/gr02-lv_stripe ext4        rw,relatime,stripe=16

   $ LC_ALL=C df -h /mnt/vol1 /mnt/vol2 /mnt/vol3
   Filesystem                  Size  Used Avail Use% Mounted on
   /dev/mapper/gr01-lv_linear  3.9G  796K  3.7G   1% /mnt/vol1
   /dev/mapper/gr02-lv_stripe  3.9G  1.1M  3.7G   1% /mnt/vol2
   /dev/mapper/gr03-lv_mirror  974M  280K  906M   1% /mnt/vol3
   ```

   После перезагрузки все три логических тома смонтировались автоматически в `/mnt/vol1`, `/mnt/vol2` и `/mnt/vol3`.

---

### Часть 6. Отказоустойчивость и снапшоты

#### Сценарий А. Авария диска в зеркале (`gr03/lv_mirror`)

1. Создание проверочного файла `/mnt/vol3/mirror_test.txt`, добавление запасного раздела `d8` (`/dev/nvme0n1p11`, `2 GiB`, `Linux LVM`) и имитация отказа `d6` (`/dev/nvme0n1p9`: размонтирование `/mnt/vol3`, деактивация `gr03`, затирание сигнатуры PV `wipefs -a` и удаление раздела `9`):

   ```bash
   echo "Important mirrored data on lv_mirror" | sudo tee /mnt/vol3/mirror_test.txt
   sudo umount /mnt/vol3
   sudo vgchange -an gr03
   sudo wipefs -a /dev/nvme0n1p9
   sudo sfdisk --delete --force /dev/nvme0n1 9
   sudo partx -d --nr 9 /dev/nvme0n1
   ```

2. Диагностика отсутствующего PV (`pvs`, `vgs`, `lvs -a -o+devices`, `journalctl`), активация зеркала в режиме `degraded` и проверка сохранности данных:

   ```text
   $ sudo LC_ALL=C pvs
     WARNING: Couldn't find device with uuid U1m4rb-li4Y-zvdg-l6kg-ouhO-JQcz-MtG17h.
     WARNING: VG gr03 is missing PV U1m4rb-li4Y-zvdg-l6kg-ouhO-JQcz-MtG17h (last written to /dev/nvme1n1p9).
     PV              VG   Fmt  Attr PSize  PFree
     /dev/nvme0n1p10 gr01 lvm2 a--  <2.00g   <1.99g
     /dev/nvme0n1p4  gr01 lvm2 a--  <2.00g       0
     /dev/nvme0n1p5  gr01 lvm2 a--  <2.00g       0
     /dev/nvme0n1p6  gr02 lvm2 a--  <2.00g       0
     /dev/nvme0n1p7  gr02 lvm2 a--  <2.00g       0
     /dev/nvme0n1p8  gr03 lvm2 a--  <2.00g 1016.00m
     [unknown]       gr03 lvm2 a-m  <2.00g 1016.00m

   $ sudo LC_ALL=C vgs gr03
     VG   #PV #LV #SN Attr    VSize VFree
     gr03   2   1   0 wz-pn-- 3.99g 1.98g

   $ sudo LC_ALL=C lvs -a -o name,vg_name,lv_size,attr,copy_percent,devices gr03
     LV                   VG   LSize Attr       Cpy%Sync Devices
     lv_mirror            gr03 1.00g rwi-a-r-p- 100.00   lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
     [lv_mirror_rimage_0] gr03 1.00g iwi-aor---          /dev/nvme0n1p8(1)
     [lv_mirror_rimage_1] gr03 1.00g Iwi-aor-p-          [unknown](1)
     [lv_mirror_rmeta_0]  gr03 4.00m ewi-aor---          /dev/nvme0n1p8(0)
     [lv_mirror_rmeta_1]  gr03 4.00m ewi-aor-p-          [unknown](0)

   $ sudo journalctl -b -n 20 --no-pager | grep -iE 'gr03|lvm|raid'
   Dec 03 16:28:06 rogstrixg16 kernel: md/raid1:mdX: active with 1 out of 2 mirrors
   Dec 03 16:28:06 rogstrixg16 dmeventd[1667]: Monitoring RAID device gr03-lv_mirror for events.

   $ sudo LC_ALL=C vgchange -ay --activationmode degraded gr03
     1 logical volume(s) in volume group "gr03" now active
   $ sudo mount /mnt/vol3
   $ cat /mnt/vol3/mirror_test.txt
   Important mirrored data on lv_mirror
   ```

   В `pvs` пропавший PV отображается как `[unknown]` с флагом `m` (missing), группа `gr03` имеет флаг `p` (partial), ядро фиксирует работу зеркала в состоянии `active with 1 out of 2 mirrors`, а файл `/mnt/vol3/mirror_test.txt` остаётся доступен для чтения.

3. Подключение нового PV (`/dev/nvme0n1p11`), восстановление зеркала (`lvconvert --repair`), удаление потерянного PV (`vgreduce --removemissing`) и проверка полной синхронизации (`Cpy%Sync = 100.00`):

   ```text
   $ sudo pvcreate /dev/nvme0n1p11
     Physical volume "/dev/nvme0n1p11" successfully created.
   $ sudo LC_ALL=C vgextend gr03 /dev/nvme0n1p11
     Volume group "gr03" successfully extended
   $ sudo LC_ALL=C lvconvert --repair -y gr03/lv_mirror
     Faulty devices in gr03/lv_mirror successfully replaced.
   $ sudo LC_ALL=C vgreduce --removemissing gr03
     Wrote out consistent volume group gr03.

   $ sudo LC_ALL=C vgs gr03
     VG   #PV #LV #SN Attr    VSize VFree
     gr03   2   1   0 wz--n-- 3.99g 1.98g

   $ sudo LC_ALL=C lvs -a -o name,copy_percent,devices gr03
     LV                   Cpy%Sync Devices
     lv_mirror            100.00   lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
     [lv_mirror_rimage_0]          /dev/nvme0n1p8(1)
     [lv_mirror_rimage_1]          /dev/nvme0n1p11(1)
     [lv_mirror_rmeta_0]           /dev/nvme0n1p8(0)
     [lv_mirror_rmeta_1]           /dev/nvme0n1p11(0)

   $ cat /mnt/vol3/mirror_test.txt
   Important mirrored data on lv_mirror
   ```

   Избыточность зеркала полностью восстановлена: оба образа и метаданные распределены между `/dev/nvme0n1p8` и `/dev/nvme0n1p11`, синхронизация `100.00%`, флаг `p` у `gr03` исчез, данные не повреждены.

#### Сценарий Б. Резервная копия активно изменяемых данных (снапшот `snap1`)

1. Запуск фоновой записи текущего времени в `/mnt/vol1/live.txt` с интервалом 3 секунды, создание снапшота `snap1` размером `1 GiB` на `gr01/lv_linear`, монтирование только для чтения в `/mnt/snap`, остановка записи после 10 секунд, сравнение файлов и удаление снапшота:

   ```bash
   # В фоне:
   while true; do LC_ALL=C date >> /mnt/vol1/live.txt; sleep 3; done

   # Через 10 секунд — создание и монтирование снапшота:
   sudo lvcreate -L 1G -s -n snap1 /dev/gr01/lv_linear
   sudo mkdir -p /mnt/snap
   sudo mount -o ro /dev/gr01/snap1 /mnt/snap

   # Через 10 секунд — остановка записи, сравнение и удаление:
   wc -l /mnt/snap/live.txt /mnt/vol1/live.txt
   diff -u /mnt/snap/live.txt /mnt/vol1/live.txt
   sudo umount /mnt/snap
   sudo lvremove -y /dev/gr01/snap1
   ```

2. Полученный вывод (`vgs`, `lvs` с `Data%`, `wc -l`, `diff -u`, удаление `snap1`):

   ```text
   # Содержимое /mnt/vol1/live.txt в момент создания снапшота (4 строки):
   Thu Dec  3 16:43:04 MSK 2026
   Thu Dec  3 16:43:07 MSK 2026
   Thu Dec  3 16:43:10 MSK 2026
   Thu Dec  3 16:43:13 MSK 2026

   $ sudo LC_ALL=C vgs gr01
     VG   #PV #LV #SN Attr    VSize  VFree
     gr01   3   1   0 wz--n-- <5.99g <1.99g

   $ sudo LC_ALL=C lvcreate -L 1G -s -n snap1 /dev/gr01/lv_linear
     Logical volume "snap1" created.

   # Спустя 10 секунд после создания снапшота (после остановки записи):
   $ sudo LC_ALL=C lvs -o name,vg_name,attr,lv_size,origin,data_percent gr01
     LV        VG   Attr       LSize Origin    Data%
     lv_linear gr01 owi-aos--- 4.00g
     snap1     gr01 swi-aos--- 1.00g lv_linear 0.01

   $ wc -l /mnt/snap/live.txt /mnt/vol1/live.txt
     4 /mnt/snap/live.txt
     7 /mnt/vol1/live.txt
    11 total

   $ diff -u /mnt/snap/live.txt /mnt/vol1/live.txt
   --- /mnt/snap/live.txt 2026-12-03 16:43:13.706546321 +0300
   +++ /mnt/vol1/live.txt 2026-12-03 16:43:22.711551485 +0300
   @@ -2,3 +2,6 @@
    Thu Dec  3 16:43:07 MSK 2026
    Thu Dec  3 16:43:10 MSK 2026
    Thu Dec  3 16:43:13 MSK 2026
   +Thu Dec  3 16:43:16 MSK 2026
   +Thu Dec  3 16:43:19 MSK 2026
   +Thu Dec  3 16:43:22 MSK 2026

   $ cat /mnt/snap/data.txt
   Lab 4 initial line 1
   Lab 4 initial line 2
   Lab 4 initial line 3

   $ sudo umount /mnt/snap && sudo lvremove -y /dev/gr01/snap1
     Logical volume "snap1" successfully removed.

   $ sudo LC_ALL=C lvs gr01
     LV        VG   Attr       LSize
     lv_linear gr01 -wi-ao---- 4.00g
   ```

   Снапшот `snap1` зафиксировал согласованный срез ФС на момент `16:43:13` (4 строки в `live.txt`, заполнение области copy-on-write `Data% = 0.01`), тогда как на основном томе `/mnt/vol1/live.txt` запись продолжилась и накопилось 7 строк. После сравнения снапшот отмонтирован и удалён.

---

### Часть 7. Описание дисковой подсистемы в скрипте инвентаризации (`script_passport_v4.sh`)

#### Архитектура и реализованные функции

Скрипт [script_passport_v4.sh](script_passport_v4.sh) реализует трёхэтапную архитектуру (сбор сырых данных в `PASSPORT/tmp/*.tmp`, обработка и сборка разделов отчёта, логирование с версией `SCRIPT_VERSION="v4"` и очистка временных файлов):

- `usage` — вывод справки по `-h` / `--help`;
- `die` — вывод сообщения об ошибке в `stderr` и выход с ненулевым кодом;
- `cleanup` и `on_interrupt` — удаление `PASSPORT/tmp/*.tmp` при штатном завершении (`EXIT`) и прерывании (`INT`, `TERM`);
- `check_privileges` — проверка запуска от `root` либо пользователем из группы `sudo`/`wheel` с рабочим `sudo`, отказ при отсутствии прав;
- `run_priv` — вызов привилегированных команд с `sudo` только при `EUID != 0`;
- `check_tool` — проверка обязательных и опциональных утилит (`lastlog2`, `pvs`/`vgs`/`lvs` — в режиме `optional`);
- `extract_kv` и `format_table` — безопасное извлечение полей из `lsblk -P` (`KEY="VALUE"`) и выравнивание таблиц;
- `write_section` — единое форматирование заголовков и тела разделов отчёта;
- `log_run` — запись строки запуска в `PASSPORT/log/report.log` с указанием версии формата `${SCRIPT_VERSION}` (`v4`).

Добавлены пять новых разделов (`14. Диски`, `15. Разделы`, `16. Файловые системы`, `17. Точки монтирования` со сверкой `/etc/fstab` и `18. LVM` с выводом `"LVM не используется"` при отсутствии данных или утилит LVM).

#### Исходный код `script_passport_v4.sh`

Файл: [script_passport_v4.sh](script_passport_v4.sh)

```bash
#!/bin/bash
# Скрипт инвентаризации системы, аудита безопасности и описания дисковой подсистемы.
set -euo pipefail

SCRIPT_VERSION="v4"
DEFAULT_REPORT_FILE="PASSPORT/inventory.txt"
REPORT_FILE="$DEFAULT_REPORT_FILE"
TMP_DIR="PASSPORT/tmp"
LOG_DIR="PASSPORT/log"
LOG_FILE="${LOG_DIR}/report.log"

USE_SUDO=0
PRIV_MODE="не определён"
HAS_LASTLOG2=1
HAS_LVM_TOOLS=1

usage() {
    cat <<EOF
Использование: $0 [ОПЦИИ] [ФАЙЛ_ОТЧЁТА]

Собирает системную информацию, аудит безопасности и сведения о дисковой подсистеме (формат ${SCRIPT_VERSION}).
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
    echo "sshd -T, dmidecode, blockdev, blkid, pvs/vgs/lvs) скрипт требует"
    echo "запуска под root или с sudo."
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

# ==============================================================================
# ЭТАП 3. Логирование запуска и очистка временных файлов
# ==============================================================================

log_run
cleanup

echo "Отчёт успешно сформирован: ${REPORT_FILE}"
```

#### Результаты тестирования (`с LVM`, `без LVM`, без прав, `SIGINT`)

1. Проверка справки (`-h`), запуска под `sudo` с активным LVM, отказа непривилегированному пользователю (`nobody`), запуска без LVM и очистки `PASSPORT/tmp/` при прерывании `SIGINT` (`Ctrl+C`):

   ```text
   $ ./script_passport_v4.sh -h
   Использование: ./script_passport_v4.sh [ОПЦИИ] [ФАЙЛ_ОТЧЁТА]

   Собирает системную информацию, аудит безопасности и сведения о дисковой подсистеме (формат v4).
   Для работы требуются права root или членство в группе sudo/wheel с рабочим sudo.

   Аргументы:
     ФАЙЛ_ОТЧЁТА    Путь к итоговому файлу отчёта (по умолчанию: PASSPORT/inventory.txt)

   Опции:
     -h, --help     Показать эту справку и выйти

   # 1) Запуск с активным LVM:
   $ ./script_passport_v4.sh
   Отчёт успешно сформирован: PASSPORT/inventory.txt

   # 2) Проверка отказа непривилегированному пользователю (nobody):
   $ sudo -u nobody /tmp/test_passport_v4.sh /tmp/nobody_out.txt; echo "nobody_exit=$?"
   Ошибка: недостаточно прав: пользователь 'nobody' не является root и не состоит в группе sudo/wheel.
   nobody_exit=1

   # 3) Запуск после удаления LVM (система без LVM):
   $ ./script_passport_v4.sh PASSPORT/inventory_no_lvm.txt
   Отчёт успешно сформирован: PASSPORT/inventory_no_lvm.txt

   # 4) Проверка очистки PASSPORT/tmp/ при прерывании SIGINT (Ctrl+C):
   $ timeout --foreground -s INT 0.08 ./script_passport_v4.sh /tmp/interrupted_v4.txt || echo "sigint_exit=$?"

   Прерывание выполнения скрипта: очистка временных файлов...
   sigint_exit=124
   $ ls -la PASSPORT/tmp/
   total 8
   drwxr-xr-x 2 deminearchiver deminearchiver 4096 Dec  3 16:57 .
   drwxr-xr-x 4 deminearchiver deminearchiver 4096 Dec  3 16:57 ..
   ```

2. Сгенерированный отчёт с активным LVM ([inventory.txt](PASSPORT/inventory.txt)):

   ```text
   =================================================================
        ПАСПОРТ, ИНВЕНТАРИЗАЦИЯ И АУДИТ СИСТЕМЫ (v4)
   =================================================================
   Примечание: для сбора защищённых данных (/etc/shadow, chage -l,
   sshd -T, dmidecode, blockdev, blkid, pvs/vgs/lvs) скрипт требует
   запуска под root или с sudo.
   Текущий режим запуска: sudo (пользователь: deminearchiver)

   === 1. Информация о хосте ===
   Дата формирования отчёта: Thu Dec  3 04:51:07 PM MSK 2026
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
   Объём физической памяти:   32030612 kB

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
   Рабочая директория: /home/deminearchiver/src/github.com/deminearchiver-ru/fai_topit_introduction_to_linux/solutions/lab_04
   Содержимое директории:
   total 84
   drwxr-xr-x 3 deminearchiver deminearchiver  4096 Dec  3 16:47 .
   drwxr-xr-x 7 deminearchiver deminearchiver  4096 Nov 29 16:57 ..
   drwxr-xr-x 4 deminearchiver deminearchiver  4096 Dec  3 16:51 PASSPORT
   -rw-r--r-- 1 deminearchiver deminearchiver 37547 Dec  3 16:45 REPORT.md
   -rwxr-xr-x 1 deminearchiver deminearchiver 29232 Dec  3 16:50 script_passport_v4.sh

   === 9. Пользователи ===
   Пользователь: root (UID: 0)
     Группы:                 root
     Последний вход:         Wed Oct 28 11:29:22 +0300 2026
     Последняя смена пароля: Aug 07, 2026
   Пользователь: deminearchiver (UID: 1000)
     Группы:                 deminearchiver sys wheel input kvm render video rfkill i2c docker
     Последний вход:         Thu Dec  3 16:21:44 +0300 2026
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
      3356       1 deminea+  3.0 Telegram -autostart
      2912    2573 deminea+  2.9 qs -c ii
      6044    5805 deminea+  1.8 /usr/share/code/code --type=utility --utility-sub-type=node.mojom.NodeService --lang=en-US --service-sandbox-type=none --render-node-override=/dev/dri/renderD128 --dns-result-order=ipv4first --experimental-network-inspection --inspect-port=0 --crashpad-handler-pid=5831 --enable-crash-reporter=58be26c8-98ac-4914-87ac-090a6630274f,no_channel --user-data-dir=/home/deminearchiver/.config/Code --standard-schemes=vscode-webview,vscode-file --enable-sandbox --secure-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --cors-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --fetch-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --service-worker-schemes=vscode-webview --code-cache-schemes=vscode-webview,vscode-file --shared-files=v8_context_snapshot_data:100 --field-trial-handle=3,i,13905669137639198213,6973633153058476500,262144 --enable-features=DocumentPolicyIncludeJSCallStacksInCrashReports,EarlyEstablishGpuChannel,EstablishGpuChannelAsync,GlobalShortcutsPortal,GlobalShortcutsPortalPreferredTrigger,PdfUseShowSaveFilePicker,TouchpadOverscrollHistoryNavigation,UpdateCompositorMemoryPolicyOnScreenChange --disable-features=CalculateNativeWinOcclusion,DropInputEventsWhilePaintHolding,LocalNetworkAccessChecks,ScreenAIOCREnabled,SpareRendererForSitePerProcess,TraceSiteInstanceGetProcessCreation --variations-seed-version --pseudonymization-salt-handle=7,i,14631417532567101285,18018357908799235816,4 --trace-process-track-uuid=3190708991934122588
      5962    5815 deminea+  1.7 /usr/share/code/code --type=renderer --crashpad-handler-pid=5831 --enable-crash-reporter=58be26c8-98ac-4914-87ac-090a6630274f,no_channel --user-data-dir=/home/deminearchiver/.config/Code --standard-schemes=vscode-webview,vscode-file --enable-sandbox --secure-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --cors-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --fetch-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --service-worker-schemes=vscode-webview --code-cache-schemes=vscode-webview,vscode-file --app-path=/usr/share/code/resources/app --enable-sandbox --enable-blink-features=HighlightAPI --max-active-webgl-contexts=32 --ozone-platform=wayland --disable-blink-features=FontMatchingCTMigration, --lang=en-US --num-raster-threads=4 --enable-main-frame-before-activation --renderer-client-id=4 --time-ticks-at-unix-epoch=-1796304075554335 --launch-time-ticks=61923514 --shared-files=v8_context_snapshot_data:100 --field-trial-handle=3,i,13905669137639198213,6973633153058476500,262144 --enable-features=DocumentPolicyIncludeJSCallStacksInCrashReports,EarlyEstablishGpuChannel,EstablishGpuChannelAsync,GlobalShortcutsPortal,GlobalShortcutsPortalPreferredTrigger,PdfUseShowSaveFilePicker,TouchpadOverscrollHistoryNavigation,UpdateCompositorMemoryPolicyOnScreenChange --disable-features=CalculateNativeWinOcclusion,DropInputEventsWhilePaintHolding,LocalNetworkAccessChecks,ScreenAIOCREnabled,SpareRendererForSitePerProcess,TraceSiteInstanceGetProcessCreation --variations-seed-version --pseudonymization-salt-handle=7,i,14631417532567101285,18018357908799235816,4 --trace-process-track-uuid=3190708990060038890 --vscode-window-config=vscode:899b424b-cdf5-4df4-be0a-1e735afa502d
      7708    6044 deminea+  1.4 /usr/share/code/code /home/deminearchiver/.vscode/extensions/ms-python.vscode-pylance-2026.4.1/dist/server.bundle.js --cancellationReceive=file:282ed7dfb77a48e63e1607fa7a2d6c31ac79d693fb --node-ipc --clientProcessId=6044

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
   nvme1n1 | 931.5G | 512       | 1953525168 | Samsung SSD 9100 PRO 1TB
   nvme0n1 | 953.9G | 512       | 2000409264 | MTFDKBA1T0QGN-1BN1AABGA

   === 15. Разделы ===
   Раздел     | Диск    | Размер | Таблица | PARTUUID
   sda1       | sda     | 111.8G | dos     | db986370-01
   nvme1n1p1  | nvme1n1 | 200M   | gpt     | 65cdc150-f662-41d4-9dda-4af2a9cf4c32
   nvme1n1p2  | nvme1n1 | 16M    | gpt     | 5ca52ede-7f93-42a9-bca6-d61dc51a8d4f
   nvme1n1p3  | nvme1n1 | 256G   | gpt     | 4b95d0d7-2af0-4c4c-b074-5d0522e5b924
   nvme1n1p4  | nvme1n1 | 857M   | gpt     | c0d29b31-70da-40ff-9757-b709b03a286e
   nvme1n1p5  | nvme1n1 | 2G     | gpt     | f4475f43-9956-496f-b4cc-73476e5f8969
   nvme1n1p6  | nvme1n1 | 16G    | gpt     | 9420d6b9-e99b-4712-a45a-84b02785bf74
   nvme1n1p7  | nvme1n1 | 656.5G | gpt     | 4264613b-39cf-42a1-917d-c23712ebddf7
   nvme0n1p1  | nvme0n1 | 270G   | gpt     | 7d35ba4a-5ba9-4e7c-86e0-23fbec643b7f
   nvme0n1p2  | nvme0n1 | 512G   | gpt     | 1e6dd0a8-7510-440c-968d-394bc909897f
   nvme0n1p3  | nvme0n1 | 2G     | gpt     | 5792c32f-8601-4fc9-875c-abdff40ec8c4
   nvme0n1p4  | nvme0n1 | 2G     | gpt     | 222ce360-45c2-4b3a-982d-925d0ce8e872
   nvme0n1p5  | nvme0n1 | 2G     | gpt     | d925fe0f-1b3c-4ca7-bdd0-9709a23577b9
   nvme0n1p6  | nvme0n1 | 2G     | gpt     | 7d48d11f-432e-4aa5-86a7-59060c1930ed
   nvme0n1p7  | nvme0n1 | 2G     | gpt     | ef49407a-283b-45f0-b5e7-77bd41ad61f7
   nvme0n1p8  | nvme0n1 | 2G     | gpt     | 1c29f498-031a-4a1f-b382-8308b5224599
   nvme0n1p10 | nvme0n1 | 2G     | gpt     | 887b9b82-fb0d-4fa2-9b9d-f03b60815f53
   nvme0n1p11 | nvme0n1 | 2G     | gpt     | 4b5f40c2-987b-402c-b814-85fee4b10289

   === 16. Файловые системы ===
   Устройство                 | Тип ФС      | UUID                                   | Метка        | Размер | Занято | Исп.%
   /dev/sda1                  | ntfs        | 8AE02131E02124C3                       | Victor (SSD) | 111.8G | —      | —
   /dev/nvme1n1p1             | vfat        | 9EE1-99F6                              | —            | 200M   | —      | —
   /dev/nvme1n1p2             | —           | —                                      | —            | 16M    | —      | —
   /dev/nvme1n1p3             | ntfs        | 108AE22E8AE20FD0                       | —            | 256G   | —      | —
   /dev/nvme1n1p4             | ntfs        | 0E7E57AD7E578C79                       | —            | 857M   | —      | —
   /dev/nvme1n1p5             | vfat        | 7EB9-FB27                              | —            | 2.0G   | 1.0G   | 51%
   /dev/nvme1n1p6             | swap        | 39264bf5-934d-4391-a88e-a97449919b7f   | —            | 16G    | —      | —
   /dev/nvme1n1p7             | ext4        | 9901aad2-94dd-46f6-9324-3ef48cd8fbac   | —            | 646G   | 491G   | 81%
   /dev/nvme0n1p1             | ntfs        | D6101F4A101F30CB                       | Work         | 270G   | 261G   | 97%
   /dev/nvme0n1p2             | ntfs        | 344C5E674C5E23C0                       | Media        | 512G   | 435G   | 85%
   /dev/nvme0n1p3             | ext4        | 20374719-fb1b-42d5-864c-50b059e5963a   | —            | 2G     | —      | —
   /dev/nvme0n1p4             | LVM2_member | YQLHCY-oYjs-Hs65-kOMz-si2t-Vz6B-S4pB6F | —            | 2G     | —      | —
   /dev/mapper/gr01-lv_linear | ext4        | 0c1ebb7e-0070-4062-b6be-ce3bb225655f   | —            | 3.9G   | 800K   | 1%
   /dev/nvme0n1p5             | LVM2_member | tQNXZb-v20V-fo3S-wH25-F6h0-TESt-Zl6m8l | —            | 2G     | —      | —
   /dev/nvme0n1p6             | LVM2_member | Z1DHe5-VCsW-YHx3-Z6Mr-lpTM-x7ac-6SU2HS | —            | 2G     | —      | —
   /dev/mapper/gr02-lv_stripe | ext4        | a34b57b7-5345-431f-b90a-697f42bbcaba   | —            | 3.9G   | 1.1M   | 1%
   /dev/nvme0n1p7             | LVM2_member | IitHB7-Xbie-fc1B-FUzz-5qDO-o8gq-ZgjoTF | —            | 2G     | —      | —
   /dev/nvme0n1p8             | LVM2_member | g5HXDS-zrzR-f9YH-TxFl-kYWt-NC05-JRV5ON | —            | 2G     | —      | —
   /dev/mapper/gr03-lv_mirror | ext4        | f0952272-8cd5-4eed-bcad-1d9445c6aa89   | —            | 974M   | 284K   | 1%
   /dev/nvme0n1p10            | LVM2_member | HGeqFn-OGzZ-SexJ-qqX7-HS0T-hLRd-AXdLkT | —            | 2G     | —      | —
   /dev/nvme0n1p11            | LVM2_member | Majx10-ZGWI-gciZ-L6rb-tBXe-sru2-gET8WV | —            | 2G     | —      | —

   === 17. Точки монтирования ===
   Источник                   | Точка монтирования | Тип ФС | Опции
   /dev/nvme1n1p7             | /                  | ext4   | rw,noatime
   /dev/nvme1n1p5             | /efi               | vfat   | rw,relatime,fmask=0137,dmask=0027,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro
   /dev/mapper/gr01-lv_linear | /mnt/vol1          | ext4   | rw,relatime
   /dev/mapper/gr02-lv_stripe | /mnt/vol2          | ext4   | rw,relatime,stripe=16
   /dev/nvme0n1p1             | /mnt/d             | ntfs3  | rw,relatime,uid=1000,gid=1000,dmask=0022,fmask=0133,windows_names,acl,iocharset=utf8,prealloc,ads
   /dev/nvme0n1p2             | /mnt/f             | ntfs3  | rw,relatime,uid=1000,gid=1000,dmask=0022,fmask=0133,windows_names,acl,iocharset=utf8,prealloc,ads
   /dev/mapper/gr03-lv_mirror | /mnt/vol3          | ext4   | rw,relatime

   Сверка с /etc/fstab:
     Все записи /etc/fstab смонтированы (несмонтированных записей не обнаружено).

   === 18. LVM ===
   Физические тома (PV):
     PV              | VG   | Формат | Атрибуты | Размер | Свободно
     /dev/nvme0n1p10 | gr01 | lvm2   | a--      | <2.00g | <1.99g
     /dev/nvme0n1p11 | gr03 | lvm2   | a--      | <2.00g | 1016.00m
     /dev/nvme0n1p4  | gr01 | lvm2   | a--      | <2.00g | 0
     /dev/nvme0n1p5  | gr01 | lvm2   | a--      | <2.00g | 0
     /dev/nvme0n1p6  | gr02 | lvm2   | a--      | <2.00g | 0
     /dev/nvme0n1p7  | gr02 | lvm2   | a--      | <2.00g | 0
     /dev/nvme0n1p8  | gr03 | lvm2   | a--      | <2.00g | 1016.00m

   Группы томов (VG):
     VG   | #PV | #LV | Атрибуты | Размер | Свободно
     gr01 | 3   | 1   | wz--n--  | <5.99g | <1.99g
     gr02 | 2   | 1   | wz--n--  | 3.99g  | 0
     gr03 | 2   | 1   | wz--n--  | 3.99g  | 1.98g

   Логические тома (LV — тип отображения и устройства, lvs -a):
     LV                   | VG   | Размер | Тип отображения | Атрибуты   | Синхр.% | Устройства
     lv_linear            | gr01 | 4.00g  | linear          | -wi-ao---- | —       | /dev/nvme0n1p4(0)
     lv_linear            | gr01 | 4.00g  | linear          | -wi-ao---- | —       | /dev/nvme0n1p5(0)
     lv_linear            | gr01 | 4.00g  | linear          | -wi-ao---- | —       | /dev/nvme0n1p10(0)
     lv_stripe            | gr02 | 3.99g  | striped         | -wi-ao---- | —       | /dev/nvme0n1p6(0),/dev/nvme0n1p7(0)
     lv_mirror            | gr03 | 1.00g  | raid,raid1      | rwi-aor--- | 100.00  | lv_mirror_rimage_0(0),lv_mirror_rimage_1(0)
     [lv_mirror_rimage_0] | gr03 | 1.00g  | linear          | iwi-aor--- | —       | /dev/nvme0n1p8(1)
     [lv_mirror_rimage_1] | gr03 | 1.00g  | linear          | iwi-aor--- | —       | /dev/nvme0n1p11(1)
     [lv_mirror_rmeta_0]  | gr03 | 4.00m  | linear          | ewi-aor--- | —       | /dev/nvme0n1p8(0)
     [lv_mirror_rmeta_1]  | gr03 | 4.00m  | linear          | ewi-aor--- | —       | /dev/nvme0n1p11(0)
   ```

3. Сгенерированный отчёт без LVM ([inventory_no_lvm.txt](PASSPORT/inventory_no_lvm.txt)):

   ```text
   =================================================================
        ПАСПОРТ, ИНВЕНТАРИЗАЦИЯ И АУДИТ СИСТЕМЫ (v4)
   =================================================================
   Примечание: для сбора защищённых данных (/etc/shadow, chage -l,
   sshd -T, dmidecode, blockdev, blkid, pvs/vgs/lvs) скрипт требует
   запуска под root или с sudo.
   Текущий режим запуска: sudo (пользователь: deminearchiver)

   === 1. Информация о хосте ===
   Дата формирования отчёта: Thu Dec  3 04:57:15 PM MSK 2026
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
   Объём физической памяти:   32030612 kB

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
   Рабочая директория: /home/deminearchiver/src/github.com/deminearchiver-ru/fai_topit_introduction_to_linux/solutions/lab_04
   Содержимое директории:
   total 84
   drwxr-xr-x 3 deminearchiver deminearchiver  4096 Dec  3 16:47 .
   drwxr-xr-x 7 deminearchiver deminearchiver  4096 Nov 29 16:57 ..
   drwxr-xr-x 4 deminearchiver deminearchiver  4096 Dec  3 16:51 PASSPORT
   -rw-r--r-- 1 deminearchiver deminearchiver 37547 Dec  3 16:45 REPORT.md
   -rwxr-xr-x 1 deminearchiver deminearchiver 29232 Dec  3 16:50 script_passport_v4.sh

   === 9. Пользователи ===
   Пользователь: root (UID: 0)
     Группы:                 root
     Последний вход:         Wed Oct 28 11:29:22 +0300 2026
     Последняя смена пароля: Aug 07, 2026
   Пользователь: deminearchiver (UID: 1000)
     Группы:                 deminearchiver sys wheel input kvm render video rfkill i2c docker
     Последний вход:         Thu Dec  3 16:21:44 +0300 2026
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
      3356       1 deminea+  2.9 Telegram -autostart
      2912    2573 deminea+  2.9 qs -c ii
      6044    5805 deminea+  1.7 /usr/share/code/code --type=utility --utility-sub-type=node.mojom.NodeService --lang=en-US --service-sandbox-type=none --render-node-override=/dev/dri/renderD128 --dns-result-order=ipv4first --experimental-network-inspection --inspect-port=0 --crashpad-handler-pid=5831 --enable-crash-reporter=58be26c8-98ac-4914-87ac-090a6630274f,no_channel --user-data-dir=/home/deminearchiver/.config/Code --standard-schemes=vscode-webview,vscode-file --enable-sandbox --secure-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --cors-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --fetch-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --service-worker-schemes=vscode-webview --code-cache-schemes=vscode-webview,vscode-file --shared-files=v8_context_snapshot_data:100 --field-trial-handle=3,i,13905669137639198213,6973633153058476500,262144 --enable-features=DocumentPolicyIncludeJSCallStacksInCrashReports,EarlyEstablishGpuChannel,EstablishGpuChannelAsync,GlobalShortcutsPortal,GlobalShortcutsPortalPreferredTrigger,PdfUseShowSaveFilePicker,TouchpadOverscrollHistoryNavigation,UpdateCompositorMemoryPolicyOnScreenChange --disable-features=CalculateNativeWinOcclusion,DropInputEventsWhilePaintHolding,LocalNetworkAccessChecks,ScreenAIOCREnabled,SpareRendererForSitePerProcess,TraceSiteInstanceGetProcessCreation --variations-seed-version --pseudonymization-salt-handle=7,i,14631417532567101285,18018357908799235816,4 --trace-process-track-uuid=3190708991934122588
      5962    5815 deminea+  1.7 /usr/share/code/code --type=renderer --crashpad-handler-pid=5831 --enable-crash-reporter=58be26c8-98ac-4914-87ac-090a6630274f,no_channel --user-data-dir=/home/deminearchiver/.config/Code --standard-schemes=vscode-webview,vscode-file --enable-sandbox --secure-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --cors-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --fetch-schemes=vscode-webview,vscode-file,vscode-remote-resource,vscode-managed-remote-resource --service-worker-schemes=vscode-webview --code-cache-schemes=vscode-webview,vscode-file --app-path=/usr/share/code/resources/app --enable-sandbox --enable-blink-features=HighlightAPI --max-active-webgl-contexts=32 --ozone-platform=wayland --disable-blink-features=FontMatchingCTMigration, --lang=en-US --num-raster-threads=4 --enable-main-frame-before-activation --renderer-client-id=4 --time-ticks-at-unix-epoch=-1796304075554335 --launch-time-ticks=61923514 --shared-files=v8_context_snapshot_data:100 --field-trial-handle=3,i,13905669137639198213,6973633153058476500,262144 --enable-features=DocumentPolicyIncludeJSCallStacksInCrashReports,EarlyEstablishGpuChannel,EstablishGpuChannelAsync,GlobalShortcutsPortal,GlobalShortcutsPortalPreferredTrigger,PdfUseShowSaveFilePicker,TouchpadOverscrollHistoryNavigation,UpdateCompositorMemoryPolicyOnScreenChange --disable-features=CalculateNativeWinOcclusion,DropInputEventsWhilePaintHolding,LocalNetworkAccessChecks,ScreenAIOCREnabled,SpareRendererForSitePerProcess,TraceSiteInstanceGetProcessCreation --variations-seed-version --pseudonymization-salt-handle=7,i,14631417532567101285,18018357908799235816,4 --trace-process-track-uuid=3190708990060038890 --vscode-window-config=vscode:899b424b-cdf5-4df4-be0a-1e735afa502d
      7708    6044 deminea+  1.4 /usr/share/code/code /home/deminearchiver/.vscode/extensions/ms-python.vscode-pylance-2026.4.1/dist/server.bundle.js --cancellationReceive=file:282ed7dfb77a48e63e1607fa7a2d6c31ac79d693fb --node-ipc --clientProcessId=6044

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
   nvme1n1 | 931.5G | 512       | 1953525168 | Samsung SSD 9100 PRO 1TB
   nvme0n1 | 953.9G | 512       | 2000409264 | MTFDKBA1T0QGN-1BN1AABGA

   === 15. Разделы ===
   Раздел    | Диск    | Размер | Таблица | PARTUUID
   sda1      | sda     | 111.8G | dos     | db986370-01
   nvme1n1p1 | nvme1n1 | 200M   | gpt     | 65cdc150-f662-41d4-9dda-4af2a9cf4c32
   nvme1n1p2 | nvme1n1 | 16M    | gpt     | 5ca52ede-7f93-42a9-bca6-d61dc51a8d4f
   nvme1n1p3 | nvme1n1 | 256G   | gpt     | 4b95d0d7-2af0-4c4c-b074-5d0522e5b924
   nvme1n1p4 | nvme1n1 | 857M   | gpt     | c0d29b31-70da-40ff-9757-b709b03a286e
   nvme1n1p5 | nvme1n1 | 2G     | gpt     | f4475f43-9956-496f-b4cc-73476e5f8969
   nvme1n1p6 | nvme1n1 | 16G    | gpt     | 9420d6b9-e99b-4712-a45a-84b02785bf74
   nvme1n1p7 | nvme1n1 | 656.5G | gpt     | 4264613b-39cf-42a1-917d-c23712ebddf7
   nvme0n1p1 | nvme0n1 | 270G   | gpt     | 7d35ba4a-5ba9-4e7c-86e0-23fbec643b7f
   nvme0n1p2 | nvme0n1 | 512G   | gpt     | 1e6dd0a8-7510-440c-968d-394bc909897f

   === 16. Файловые системы ===
   Устройство     | Тип ФС | UUID                                 | Метка        | Размер | Занято | Исп.%
   /dev/sda1      | ntfs   | 8AE02131E02124C3                     | Victor (SSD) | 111.8G | —      | —
   /dev/nvme1n1p1 | vfat   | 9EE1-99F6                            | —            | 200M   | —      | —
   /dev/nvme1n1p2 | —      | —                                    | —            | 16M    | —      | —
   /dev/nvme1n1p3 | ntfs   | 108AE22E8AE20FD0                     | —            | 256G   | —      | —
   /dev/nvme1n1p4 | ntfs   | 0E7E57AD7E578C79                     | —            | 857M   | —      | —
   /dev/nvme1n1p5 | vfat   | 7EB9-FB27                            | —            | 2.0G   | 1.0G   | 51%
   /dev/nvme1n1p6 | swap   | 39264bf5-934d-4391-a88e-a97449919b7f | —            | 16G    | —      | —
   /dev/nvme1n1p7 | ext4   | 9901aad2-94dd-46f6-9324-3ef48cd8fbac | —            | 646G   | 491G   | 81%
   /dev/nvme0n1p1 | ntfs   | D6101F4A101F30CB                     | Work         | 270G   | 261G   | 97%
   /dev/nvme0n1p2 | ntfs   | 344C5E674C5E23C0                     | Media        | 512G   | 435G   | 85%

   === 17. Точки монтирования ===
   Источник       | Точка монтирования | Тип ФС | Опции
   /dev/nvme1n1p7 | /                  | ext4   | rw,noatime
   /dev/nvme1n1p5 | /efi               | vfat   | rw,relatime,fmask=0137,dmask=0027,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro
   /dev/nvme0n1p1 | /mnt/d             | ntfs3  | rw,relatime,uid=1000,gid=1000,dmask=0022,fmask=0133,windows_names,acl,iocharset=utf8,prealloc,ads
   /dev/nvme0n1p2 | /mnt/f             | ntfs3  | rw,relatime,uid=1000,gid=1000,dmask=0022,fmask=0133,windows_names,acl,iocharset=utf8,prealloc,ads

   Сверка с /etc/fstab:
     Все записи /etc/fstab смонтированы (несмонтированных записей не обнаружено).

   === 18. LVM ===
   LVM не используется
   ```

4. Содержимое журнала запусков ([report.log](PASSPORT/log/report.log)):

   ```text
   Скрипт инвентаризации (v4) был запущен: 2026-12-03 16:51:08 (пользователь: deminearchiver, режим: sudo (пользователь: deminearchiver), отчёт: PASSPORT/inventory.txt)
   Скрипт инвентаризации (v4) был запущен: 2026-12-03 16:57:16 (пользователь: deminearchiver, режим: sudo (пользователь: deminearchiver), отчёт: PASSPORT/inventory_no_lvm.txt)
   ```

---

## Ответы на контрольные вопросы и задания

1. **Что такое `inode`? Какие поля он содержит в `ext4`?**

   `inode` (индексный дескриптор) — это структура фиксированного размера (в `ext4` по умолчанию `256` байт) в таблице `inode` файловой системы, описывающая файл или каталог: его метаданные и ссылки на блоки данных. Имени файла в `inode` нет — соответствие "имя -> номер `inode`" хранится в записях каталога.

   Основные поля `inode` в `ext4`:
   - тип файла и права доступа (`mode`);
   - идентификаторы владельца (`UID`) и группы-владельца (`GID`);
   - размер файла и количество выделенных блоков;
   - отметки времени: последнего доступа (`atime`), изменения содержимого (`mtime`), изменения метаданных (`ctime`) и создания (`crtime`);
   - счётчик жёстких ссылок (`links count`);
   - флаги файла и ссылка на расширенные атрибуты (`xattr` / ACL);
   - указатели на данные (в `ext4` — корень дерева экстентов в поле `i_block`).

2. **В Части 2 вы определили число блоков. Что такое блок в этом случае и чем он отличается от сектора диска?**

   В выводе `tune2fs -l` блок — это **блок файловой системы**, минимальная единица выделения пространства в `ext4` (`Block size = 4096` байт; на корневом разделе `/dev/nvme0n1p7` их `172087808`). **Сектор диска** (`blockdev --getss = 512` байт) — минимальная адресуемая единица блочного устройства. Блок ФС является программной абстракцией более высокого уровня и кратен размеру логического сектора диска: в данном случае 1 блок `ext4` (`4096` байт) состоит из 8 секторов по `512` байт.

3. **Как вы увеличили раздел в Части 3? Какие команды использовали? В чём состояла суть выполненных действий и почему порядок действий важен?**

   Использованная последовательность команд:
   - `sudo umount /mnt/disk1` — размонтирование ФС;
   - `sudo fdisk /dev/nvme1n1` (`d` -> `3` -> `n` -> `3` -> тот же начальный сектор `1639974912` -> `+2G` -> `w`, без удаления сигнатуры ФС) — изменение границ раздела в таблице GPT;
   - `sudo e2fsck -f /dev/nvme1n1p3` — принудительная проверка целостности ФС;
   - `sudo resize2fs /dev/nvme1n1p3` — расширение структур `ext4` (`262144` -> `524288` блоков по `4 КиБ`);
   - `sudo mount /dev/nvme1n1p3 /mnt/disk1` — повторное монтирование и проверка файла.

   Суть действий в том, что таблица разделов задаёт лишь диапазон секторов блочного устройства и не затирает данные внутри него; сохранение прежнего начального сектора (`1639974912`) удерживает суперблок `ext4` (смещение `1024` байта от начала раздела) и все группы блоков на исходных позициях. Порядок действий критичен: сначала размонтируют ФС, затем расширяют контейнер (раздел), затем проверяют целостность (`e2fsck -f`) и только после этого расширяют ФС (`resize2fs`) до нового размера раздела; расширить ФС раньше раздела невозможно, а смена начального сектора приводит к потере ФС.

4. **Почему лучше указывать в `fstab` `UUID` или имя LVM-тома, а не `/dev/sdX`? Для чего нужна опция `nofail`?**

   Имена блочных устройств (`/dev/sdX`, `/dev/nvmeXn1`) формируются ядром динамически при обнаружении контроллеров и дисков и могут измениться после перезагрузки или переподключения дисков (в ходе данной работы после перезагрузки `nvme0n1` и `nvme1n1` поменялись именами, однако все разделы и LVM-тома смонтировались без ошибок). `UUID` хранится непосредственно в суперблоке ФС, а имена `/dev/mapper/<VG>-<LV>` строятся LVM по UUID метаданных PV и VG, поэтому они не зависят от порядка обнаружения дисков.

   Опция `nofail` позволяет системе завершить загрузку в штатном режиме, даже если указанное устройство отсутствует или не смогло смонтироваться (без перехода в аварийную оболочку `emergency mode`).

5. **Чем различаются линейный, чередующийся и зеркальный тома? Для каждого укажите, что произойдёт при отказе одного диска.**

   | Тип тома | Принцип отображения экстентов | Объём и особенности | Поведение при отказе 1 диска |
   | :--- | :--- | :--- | :--- |
   | **Линейный (`linear`)** | Экстенты выделяются подряд: сначала заполняется первый PV, затем следующий. | Сумма объёмов PV; простая схема расширения. | Теряются данные, попавшие на отказавший диск; целостность ФС поверх тома нарушается. |
   | **Чередующийся (`striped`, RAID 0)** | Данные записываются полосами (`-I 64` КиБ) по очереди на несколько PV (`-i 2`). | Сумма объёмов; выше скорость параллельного чтения/записи. | Разрушается весь том, теряются все данные. |
   | **Зеркальный (`raid1`, `-m 1`)** | Каждый экстент дублируется на двух разных PV. | Полезный объём равен одной копии (плюс метаданные `rmeta`). | Данные сохраняются на уцелевшем диске; том переходит в режим `degraded`, остаётся доступным и восстанавливается заменой PV. |

6. **Предположим, вы хотите расширить том `lv_stripe` из Части 4 ещё одним диском с единственным разделом. Получится ли это? Почему нет и что для этого нужно?**

   Расширить чередующийся том `lv_stripe` (`-i 2`) с сохранением чередования, добавив только **один** диск (при отсутствии свободного места на исходных PV в `gr02`, где `VFree = 0`), **не получится**. Чередующийся сегмент с `2` полосами требует одновременно выделять экстенты на `2` разных физических томах. Для штатного расширения с сохранением чередования необходимо добавить в `gr02` число новых PV, кратное числу полос (то есть минимум **2** новых диска/раздела).

7. **Почему при расширении тома в Части 4 не потребовалось размонтировать ФС, а при изменении раздела в Части 3 потребовалось (для безопасной работы)?**

   В Части 4 логический том LVM (`gr01/lv_linear`) расширялся средствами `device-mapper` (`lvextend -r`): ядро динамически дописывает новые экстенты в таблицу отображения тома без пересоздания таблицы разделов GPT, а драйвер `ext4` поддерживает онлайн-расширение (`on-line resizing`) смонтированной ФС утилитой `resize2fs`. В Части 3 изменение границ обычного раздела в GPT выполнялось удалением и пересозданием записи раздела в `fdisk` с последующей обязательной проверкой `e2fsck -f`, которую нельзя безопасно выполнять на смонтированной для записи ФС.

8. **Вы создали снапшот в 1 ГБ для тома большего объёма, и его хватило. Почему? Что произойдёт, если снапшот заполнится?**

   Снапшот LVM работает по механизму **copy-on-write (CoW)**: при создании данные исходного тома (`4 GiB`) не копируются; в область снапшота (`1 GiB`) копируются только оригинальные версии тех блоков, которые были изменены на исходном томе после создания снапшота (в эксперименте занято `Data% = 0.01`). Если объём изменённых блоков превысит размер снапшота (`100 %`), снапшот станет недействительным (`Invalid`, флаг `I`), доступ к нему прекратится и его потребуется удалить (`lvremove`), при этом исходный том `lv_linear` и его данные не пострадают.

9. **Отличались ли файлы в снапшоте и в оригинале в Части 6? Почему?**

   Да, отличались: `/mnt/snap/live.txt` содержал `4` строки (по `16:43:13`), а `/mnt/vol1/live.txt` — `7` строк (до `16:43:22`), что подтверждено `wc -l` и `diff -u`. Снапшот зафиксировал согласованное состояние ФС в момент `lvcreate -s`; последующие дозаписи в оригинал вызывали сохранение прежних блоков в область copy-on-write снапшота, поэтому срез в `/mnt/snap` остался неизменным.

10. **Почему зеркало (`raid1`) не заменяет резервное копирование?**

    Зеркало защищает только от физического отказа одного накопителя, синхронно повторяя любую операцию записи на обе копии. Ошибочное удаление файлов, случайная перезапись, повреждение данных программой, шифровальщик, логический сбой ФС или физическая утрата всего узла мгновенно затрагивают все копии в зеркале. Резервная копия должна храниться отдельно от рабочего массива и сохранять исторические срезы состояния.

11. **Как ваш скрипт определяет, что в системе нет LVM? Как он поведёт себя без прав `root`?**

    В [script_passport_v4.sh](script_passport_v4.sh) утилиты `pvs`, `vgs`, `lvs` проверяются через `check_tool` в режиме `optional`: если утилит нет, сбрасывается флаг `HAS_LVM_TOOLS=0` без аварийного выхода. Если утилиты установлены, скрипт запускает `pvs`, `vgs` и `lvs` с `--noheadings` и проверяет, есть ли непустые строки во временных файлах. При `HAS_LVM_TOOLS=0` или пустых таблицах устанавливается `has_lvm_data=0`, и в раздел `18. LVM` выводится строка `LVM не используется`.

    Без прав `root` функция `check_privileges` проверяет `EUID == 0`, наличие `sudo`, членство пользователя в группе `sudo` или `wheel` и подтверждение `sudo -v`. Непривилегированному пользователю (например, `nobody`) скрипт выводит сообщение об ошибке в `stderr` и завершается с кодом возврата `1`, не формируя отчёт.

12. **Чем LVM отличается от программного RAID `mdadm`? В каких случаях вы выберете каждый из них?**

    `mdadm` реализует программный RAID на уровне блочных устройств (`/dev/mdX`) и ориентирован прежде всего на отказоустойчивость и производительность массивов (RAID 0/1/5/6/10, диски горячего резерва, мониторинг `mdadm --monitor`, битовые карты синхронизации). **LVM** работает поверх `device-mapper` и ориентирован на гибкое логическое управление пространством: объединение дисков в пулы (`VG`), произвольное создание и онлайн-расширение томов (`LV`), перенос экстентов между дисками (`pvmove`), снапшоты copy-on-write и тонкое выделение.

    - `mdadm` целесообразно выбирать, когда требуется классический отказоустойчивый массив с предсказуемой диагностикой и восстановлением (включая загрузочный `/boot` на RAID 1 или массивы RAID 5/6/10 с hot-spare).
    - `LVM` выбирают, когда важны гибкое перераспределение объёмов между разделами без простоя, онлайн-расширение ФС и снапшоты для консистентного резервного копирования.
    - В типовых серверных конфигурациях оба механизма комбинируют: снизу собирают отказоустойчивый массив `mdadm` (`/dev/md0`), а поверх него создают `PV -> VG -> LV` средствами LVM.

## Вывод

В ходе выполнения практической работы №4 были освоены и проверены на практике основные компоненты подсистемы хранения Linux:

- выполнена разметка свободного пространства диска в таблице GPT (`fdisk`, `sfdisk`), создание ФС `ext4`, монтирование и проверка параметров диска (`lsblk`, `blockdev`, `blkid`, `df`);
- изучены параметры суперблока корневой ФС (`tune2fs -l`, `df -i`), изменена доля резервных блоков суперпользователя (`5 % -> 1 %`), выполнено расширение раздела (`1 GiB -> 2 GiB`) и ФС `ext4` (`e2fsck -f`, `resize2fs`) с сохранением данных;
- построены физические тома, три группы томов (`gr01`, `gr02`, `gr03`) и три типа логических томов LVM (`lv_linear`, `lv_stripe`, `lv_mirror`), выполнено онлайн-расширение `lv_linear` и ФС (`vgextend`, `lvextend -r`);
- настроено автоматическое монтирование трёх томов в `/etc/fstab` по `UUID` с опцией `nofail`, проверенное через `mount -a`, `findmnt --verify` и реальную перезагрузку системы;
- отработаны сценарий восстановления зеркала `gr03/lv_mirror` после потери диска (`degraded`, `vgextend`, `lvconvert --repair`, `vgreduce --removemissing`) и создание read-only снапшота `snap1` для согласованного среза активно изменяемых данных;
- разработан и протестирован скрипт [script_passport_v4.sh](script_passport_v4.sh) (формат `v4`), дополняющий системный паспорт разделами о дисках, разделах, файловых системах, точках монтирования со сверкой `/etc/fstab` и LVM, с проверкой режимов работы с LVM, без LVM, без прав и при прерывании `SIGINT`, после чего все учебные разделы, тома LVM и временные записи `/etc/fstab` были полностью очищены.
