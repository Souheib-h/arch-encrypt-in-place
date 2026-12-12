# 3. Chiffrer les autres partitions

Quatre partitions restaient en clair : mes VMs, mes vidéos, les snapshots Timeshift et mes ISO.

## Recréer ou chiffrer sur place ?

Le plus simple aurait été d'effacer chaque partition, de la recréer en LUKS et de restaurer depuis le HDD. Mais restaurer 450 Go de VMs depuis un disque SMR prend des heures, et les snapshots Timeshift auraient été perdus.

J'ai choisi de chiffrer **sur place**, comme pour la racine. Le chiffrement parcourt la partition à la vitesse du NVMe, et rien n'est perdu. Les copies du HDD restent là au cas où.

Pas besoin de clé USB : ce ne sont pas des partitions système, on peut les démonter depuis Arch.

## La méthode pour une partition ext4

```bash
sudo umount <point de montage>
sudo e2fsck -f $PART
sudo resize2fs $PART <taille - 64 Mo>
sudo cryptsetup reencrypt --encrypt --type luks2 --reduce-device-size 32M $PART
sudo cryptsetup open $PART <nom>
sudo resize2fs /dev/mapper/<nom>
```

Le système de fichiers est réduit de 64 Mo pour faire de la place à l'en-tête LUKS, puis agrandi à nouveau une fois chiffré.

Le fstab ne change pas : l'UUID du système de fichiers reste le même. Il suffit d'ajouter la partition dans `/etc/crypttab` pour qu'elle s'ouvre au démarrage.

## Partition par partition

### Les VMs

Avant de démonter, il faut arrêter libvirt, sinon la partition reste occupée.

J'ai oublié le `umount`. Pas de dégât : `e2fsck` et `resize2fs` refusent de toucher une partition montée.

`e2fsck` m'a ensuite proposé d'optimiser les « extent trees » de dizaines de fichiers. Ce n'est pas une erreur : mes images de VM étaient très fragmentées, et il propose de compacter leur index.

Le chiffrement a pris **3 h 29 min** pour 600 Go, contre 25 min pour les vidéos sur l'autre disque :

![Les deux chiffrements terminés](img/03-chiffrement-termine.png)

*En haut les VMs (49 Mio/s), en bas les vidéos (186 Mio/s).*

Le NVMe des VMs écrit vite tant que son cache rapide tient, puis tombe très bas sur une réécriture complète. Et `reencrypt` journalise chaque bloc avant de l'écrire, pour pouvoir reprendre en cas de coupure.

À la réouverture, j'ai tapé les commandes dans un autre terminal, où la variable `$VM` n'existait pas. Tout a échoué proprement, sauf une ligne ajoutée à `crypttab` avec un UUID vide. Supprimée avant de redémarrer.

```text
vm-storage UUID=<UUID LUKS> none luks,discard
```

![VMs rouvertes](img/03-vms-rouverte.png)

*La partition est en LUKS2 (AES-XTS 512 bits), montée sur le dossier de libvirt, et les deux partitions sont dans `crypttab`.*

### Les vidéos

Rien de particulier à arrêter : fermer le lecteur vidéo et Dolphin, puis démonter. `e2fsck` a juste recréé `lost+found`, absent depuis longtemps.

`Tout` est sur l'autre NVMe, donc je l'ai chiffrée pendant que les VMs tournaient encore : chaque disque travaille de son côté, sans ralentir l'autre.

274 Gio en 25 minutes, 186 Mio/s en moyenne. Le débit a commencé à 480 Mio/s, puis il est tombé une fois le cache rapide du SSD rempli : la vitesse annoncée d'un SSD n'est pas celle d'une réécriture complète.

Ensuite, ouverture et remontage :

```bash
sudo cryptsetup open $TOUT tout
sudo e2fsck -f /dev/mapper/tout
sudo resize2fs /dev/mapper/tout
sudo mount /dev/mapper/tout ~/Videos
```

Et une ligne dans `/etc/crypttab` pour l'ouvrir au démarrage :

```text
tout UUID=<UUID LUKS> none luks,discard
```

![Tout rouverte après chiffrement](img/03-tout-rouverte.png)

*La partition est maintenant `crypto_LUKS`, ouverte avec la passphrase commune, puis agrandie et remontée sur ~/Videos.*

### Timeshift

La partition des snapshots Timeshift : btrfs, 114 GiB, partagée avec Debian. Elle n'est montée par Timeshift qu'au moment d'un snapshot, donc je l'ai chiffrée directement depuis My-ship, sans clé USB. J'ai seulement coupé `cronie` pendant l'opération, pour qu'aucun snapshot planifié ne la monte en plein chiffrement.

Pour du btrfs, la réduction de 64 MiB se fait partition montée :

```bash
sudo systemctl stop cronie
sudo btrfs check --readonly $SB
sudo mount $SB /mnt
sudo btrfs filesystem resize -64M /mnt
sudo umount /mnt
sudo systemd-inhibit --what=sleep:idle:handle-lid-switch \
  cryptsetup reencrypt --encrypt --type luks2 --reduce-device-size 32M $SB
```

`systemd-inhibit` empêche la mise en veille pendant le chiffrement, même écran fermé.

Durée : 12 minutes, à 164 MiB/s. C'est beaucoup plus rapide que les autres, parce que la partition n'était remplie qu'à 40 %.

![Chiffrement de la partition Timeshift terminé](img/03-system-backup-chiffree.png)

Ensuite, je rouvre la partition, je rends les 64 MiB et je vérifie les données avec un scrub :

```bash
sudo cryptsetup open $SB system-backup
sudo mount /dev/mapper/system-backup /mnt
sudo btrfs filesystem resize max /mnt
sudo btrfs scrub start -B /mnt
```

![Scrub sans erreur, snapshots présents](img/03-system-backup-scrub.png)

Comme pour les deux autres partitions, un keyfile sur la racine chiffrée et une ligne dans `/etc/crypttab`. Timeshift n'a rien eu à reconfigurer : il retrouve son disque grâce à l'UUID du btrfs, qui ne change pas avec un chiffrement sur place. `sudo timeshift --list` affiche `Status : OK` et les 8 snapshots.

**Mon erreur :** j'ai collé deux fois le bloc du keyfile. Le deuxième `dd` a écrasé le premier keyfile, et un slot LUKS s'est retrouvé avec une clé qui n'existait plus. Il faut repérer le bon slot, puis supprimer l'autre :

```bash
for s in 0 1 2; do sudo cryptsetup open --test-passphrase --key-file /etc/cryptsetup-keys.d/system-backup.key --key-slot $s $SB 2>/dev/null && echo "slot $s = keyfile actuel"; done
sudo cryptsetup luksKillSlot $SB 1
```

**Pour Debian :** une fois chiffré, il a reçu le même keyfile et a retrouvé ses snapshots. Ses anciens snapshots restent intacts et lisibles depuis Arch.

### Les ISO

Au départ, je voulais laisser cette partition en clair : elle ne contient que des ISO publiques. Mais la liste des images en dit long sur ce que je fais, et le chiffrement ne coûte presque rien. Même méthode que pour les vidéos, directement depuis My-ship.

Durée : 26 minutes pour 99 GiB, à 65 MiB/s.

![Chiffrement de la partition des ISO terminé](img/03-iso-chiffree.png)

**Mon erreur :** j'ai collé `script` et les commandes de préparation dans le même bloc. `script` ouvre un nouveau shell, qui a avalé les lignes suivantes. Le chiffrement a donc démarré sur une partition encore montée, et `cryptsetup` a refusé : `Failed to open ... in exclusive mode`. Rien n'a été écrit. Ces lignes avalées ont fini par tourner plus tard, au moment du `exit`, dans l'ancien shell. La leçon : lancer `script` seul, puis coller la suite.

## Ouverture automatique au démarrage

**Ce qui a mal tourné d'abord :** au premier redémarrage après le chiffrement des vidéos et des VMs, deux invites de passphrase sont apparues en même temps et se sont mélangées. `vm-storage` n'a pas pu s'ouvrir, et comme la ligne du fstab n'avait pas `nofail`, le système est parti en mode urgence.

**La correction**, faite en chroot depuis Ext-access : un fichier de clé par partition, rangé sur la racine chiffrée.

```bash
dd if=/dev/urandom of=/etc/cryptsetup-keys.d/tout.key bs=512 count=1
dd if=/dev/urandom of=/etc/cryptsetup-keys.d/vm-storage.key bs=512 count=1
chmod 700 /etc/cryptsetup-keys.d
chmod 400 /etc/cryptsetup-keys.d/*.key
cryptsetup luksAddKey <partition-tout> /etc/cryptsetup-keys.d/tout.key
cryptsetup luksAddKey <partition-vm-storage> /etc/cryptsetup-keys.d/vm-storage.key
```

Dans `/etc/crypttab`, le champ clé reste à `none` : systemd va chercher tout seul `/etc/cryptsetup-keys.d/<nom>.key`.

```text
tout        UUID=<UUID-LUKS-tout>        none luks,discard
vm-storage  UUID=<UUID-LUKS-vm-storage>  none luks,discard
```

Dans `/etc/fstab`, j'ai ajouté `nofail,x-systemd.device-timeout=30s` à chaque ligne : si une partition ne s'ouvre pas, le système démarre quand même. J'avais d'abord mis 10 s, mais la partition des ISO a mis un jour 10,3 s à s'ouvrir.

Résultat : une seule passphrase au démarrage, celle de la racine. Les autres partitions s'ouvrent seules : Timeshift et les ISO ont suivi la même méthode. La passphrase commune reste dans leurs slots, en secours.

## Et Debian ?

Arch et Debian partagent la partition Timeshift, et Debian monte aussi les partitions des VMs et des ISO. Tant que sa racine était en clair, un keyfile y aurait été lisible par tous. Debian a donc été chiffré à son tour : voir [l'étape 6](06-debian.md). Il a aussi le keyfile de la partition Timeshift : ses snapshots restent en dehors de sa racine.
