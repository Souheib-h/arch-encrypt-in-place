# Sauvegarde

HDD externe Toshiba 2 To (MQ04UBD200) en USB. C'est un disque SMR, donc les grosses écritures continues finissent par ralentir fortement.

## État du disque

Le disque ne se détectait plus. C'était le câble.

![HDD Toshiba avec le nouveau câble, via un hub USB](img/01-hdd-cable.jpeg)

SMART :

- 0 secteur réalloué, 0 en attente, 0 non corrigible
- 189 erreurs `UDMA_CRC_Error_Count`, toutes de type `ICRC, ABRT` : des erreurs de transmission, pas de surface. Causées par l'ancien câble.
- Après le repartitionnement avec le nouveau câble : toujours 189. Le câble est bon.

Le test long SMART s'arrête tout seul derrière le boîtier USB (`Aborted by host`). Je m'en passe : la copie suivie d'un `btrfs scrub` relira de toute façon les données.

## Repartitionnement

Avant : `TOUT` (983 GiB, 175 GiB utilisés) et `PRO` (879 GiB, vide).

![État initial](img/01-sda-avant.png)

Suppression de `PRO`, réduction de `TOUT` à 578 GiB avec GParted.

![Opérations](img/01-sda-operations.png)

![Réduction terminée](img/01-sda-shrink-ok.png)

`e2fsck` a juste recréé `lost+found`, rien d'autre. J'ai fermé GParted sans sauvegarder le log, donc j'ai reconstruit l'état après coup :

    sudo parted /dev/sda unit GiB print
    sudo e2fsck -fn /dev/sda1

Résultat : 5 passes sans erreur. Il reste ~1 285 GiB libres pour la sauvegarde.

## Étapes

### Partition de sauvegarde sur le HDD

    sudo sgdisk -n 2:0:0 -t 2:8309 -c 2:backup /dev/sda
    sudo cryptsetup luksFormat --type luks2 --label backup-luks /dev/sda2
    sudo cryptsetup open /dev/sda2 backup
    sudo mkfs.btrfs -L backup /dev/mapper/backup
    sudo mount -o compress=zstd,noatime /dev/mapper/backup /mnt/backup
    sudo btrfs subvolume create /mnt/backup/root /mnt/backup/vm-storage /mnt/backup/tout

Premier `luksFormat` annulé : j'avais tapé `yes` en minuscules, il faut `YES`.

Après `partprobe`, `lsblk -f` n'affichait plus le système de fichiers de `sda1`. C'était juste le cache d'udev : `blkid` lisait bien `ext4 TOUT`.

### Copie des VMs

453 G réels pour 1,3 T apparents (images creuses). Une VM tournait encore au premier passage : arrêtée, puis rsync relancé.

Le HDD est SMR : 1,7 GB/s au début (zones vides et cache), puis des creux à quelques Mo/s quand il réorganise ses bandes. `iostat` montrait `%util` à 100 % et `w_await` au-dessus de 1 s, sans aucune erreur USB ni CRC.

### Timeshift et Pika

Snapshot Timeshift « avant LUKS racine » et sauvegarde Pika vérifiée, les deux sur le disque B (pas touché par la session 1).

Timeshift a d'abord échoué avec `No space left on device` alors qu'il restait 8,8 Go et qu'il fallait 33 Mo. Partition `system-backup` en btrfs pleine de liens durs, probablement les métadonnées. Résolu en supprimant 5 vieux snapshots.

Pika : nettoyage de 3 vieilles archives, de 2,8 à 33 Go libres.

![Vérification Pika](img/02-pika-check-ok.png)

Deuxième dépôt Borg sur le HDD externe (chiffré), avec les mêmes exclusions :

![Pika vers le HDD](img/02-pika-hdd-config.png)

