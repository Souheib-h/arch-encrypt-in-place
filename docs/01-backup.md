# 1. Tout sauvegarder

Chiffrer sur place, c'est réécrire chaque bloc d'une partition. Une coupure au mauvais moment et les données sont perdues. Avant de commencer, je voulais que chaque donnée importante existe à au moins deux endroits, dont un sur un disque externe.

## Le disque externe

J'avais un HDD Toshiba de 2 To que je croyais mort : il ne se détectait plus. C'était le câble.

![Le HDD avec le nouveau câble](img/01-hdd-cable.jpeg)

*Le Toshiba (2 To, SMR) avec le nouveau câble USB 3, branché via un hub.*

SMART le confirmait : aucun secteur abîmé, mais 189 erreurs de transmission (`UDMA_CRC_Error_Count`), toutes laissées par l'ancien câble. Après des heures d'écriture avec le nouveau, le compteur n'a pas bougé.

Une surprise quand même : c'est un disque **SMR**. Il écrit vite au début, puis tombe à quelques Mo/s quand il réorganise ses pistes. Rien de cassé, juste de la patience : ça m'a coûté des heures sur toutes les copies.

## Préparer le HDD

Le disque avait deux partitions : une vieille copie de mes vidéos et une partition vide. J'ai supprimé la vide et réduit l'autre avec GParted.

![Le HDD après réduction](img/01-sda-shrink-ok.png)

*GParted : la partition réduite de 983 à 578 Go, vérification e2fsck sans erreur.*

Dans l'espace libéré : une partition LUKS2 avec un btrfs compressé dedans. Une sauvegarde de mes données en clair aurait recréé exactement le problème que je voulais régler.

```bash
sudo sgdisk -n 2:0:0 -t 2:8309 -c 2:backup /dev/sdX
sudo cryptsetup luksFormat --type luks2 --label backup-luks /dev/sdX2
sudo cryptsetup open /dev/sdX2 backup-luks
sudo mkfs.btrfs -L backup /dev/mapper/backup-luks
sudo mount -o compress=zstd,noatime /dev/mapper/backup-luks /mnt/backup
```

`sgdisk -n 2:0:0` prend tout l'espace libre après la première partition, sans calcul. Pas de risque de déborder sur la partition voisine.

## Ce que j'ai sauvegardé, et où

| Données | Sur la machine | Sur le HDD |
|---|---|---|
| Système (racine) | Snapshot Timeshift | `btrfs send` de la racine |
| Mon home | Borg (Pika) | Un deuxième dépôt Borg |
| VMs, ISOs, vidéos | Les originaux | Copies rsync |

**Racine.** `btrfs send` envoie un snapshot complet, sous-volume compris. Il n'affiche aucune progression : je suivais l'espace occupé avec `watch df`.

**Home.** Un deuxième dépôt Pika sur le HDD, avec les mêmes exclusions que le premier :

![Pika : sauvegarde vers le HDD vérifiée](img/02-pika-hdd-ok.png)

*Pika : le dépôt du HDD, sauvegarde et vérification d'intégrité terminées.*

**VMs, ISOs, vidéos.** Copiées avec rsync, puis vérifiées :

```bash
sudo rsync -aHAX --dry-run --itemize-changes <source>/ <destination>/
```

Aucune ligne de fichier : la copie est complète.

## Ce qui a mal tourné

**J'ai rempli ma racine à 100 %.** Le bureau avait déjà ouvert le HDD sous un autre nom. Mon `mount` a échoué sans que je le voie, `/mnt/backup` est resté un simple dossier sur la racine, et rsync y a copié mes ISOs jusqu'à saturation. Depuis, chaque copie commence par une vérification :

```bash
mountpoint -q /mnt/backup && sudo rsync ...
```

**Timeshift annonçait « disque plein » avec 8,8 Go libres**, pour un snapshot de 33 Mo. Sa partition btrfs était pleine de liens durs, et ce sont sans doute les métadonnées qui manquaient. Supprimer de vieux snapshots a suffi.

**Les noms de disques changent.** Mes deux NVMe échangent `nvme0` et `nvme1` d'un démarrage à l'autre, et le HDD passe de `sda` à `sdb` selon ce qui est branché. Avant une commande destructive, je désigne toujours une partition par son PARTUUID ou son label.

**Le hub USB a décroché pendant un scrub.** Après 20 minutes de lecture intense, l'adaptateur USB du HDD a redémarré. SMART était propre (aucun secteur réalloué ni en attente), mais le scrub a relevé 256 erreurs de lecture : 255 corrigées grâce aux métadonnées en double, et une irrécupérable, dans une image de VM. J'ai réécrit la zone abîmée depuis l'original, synchronisé le fichier avec `rsync --inplace`, puis tout relu. Depuis, le HDD se branche directement sur le portable, sans hub.
