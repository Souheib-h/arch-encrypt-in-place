# 3. Chiffrer les autres partitions

🔄 En cours.

Trois partitions contiennent des données personnelles : mes VMs, mes vidéos et les snapshots Timeshift.

## Recréer ou chiffrer sur place ?

Le plus simple aurait été d'effacer chaque partition, de la recréer en LUKS et de restaurer depuis le HDD. Mais restaurer 450 Go de VMs depuis un disque SMR prend des heures, et les snapshots Timeshift auraient été perdus.

J'ai choisi de chiffrer **sur place**, comme pour la racine. Le chiffrement parcourt la partition à la vitesse du NVMe, et rien n'est perdu. Les copies du HDD restent là au cas où.

Pas besoin de clé USB : ce ne sont pas des partitions système, on peut les démonter depuis Arch.

## La méthode pour une partition ext4

    sudo umount <point de montage>
    sudo e2fsck -f $PART
    sudo resize2fs $PART <taille - 64 Mo>
    sudo cryptsetup reencrypt --encrypt --type luks2 --reduce-device-size 32M $PART
    sudo cryptsetup open $PART <nom>
    sudo resize2fs /dev/mapper/<nom>

Le système de fichiers est réduit de 64 Mo pour faire de la place à l'en-tête LUKS, puis agrandi à nouveau une fois chiffré.

Le fstab ne change pas : l'UUID du système de fichiers reste le même. Il suffit d'ajouter la partition dans `/etc/crypttab` pour qu'elle s'ouvre au démarrage.

## Partition par partition

### Les VMs

🔄 En cours.

Avant de démonter, il faut arrêter libvirt, sinon la partition reste occupée.

J'ai oublié le `umount`. Pas de dégât : `e2fsck` et `resize2fs` refusent de toucher une partition montée.

`e2fsck` m'a ensuite proposé d'optimiser les « extent trees » de dizaines de fichiers. Ce n'est pas une erreur : mes images de VM étaient très fragmentées, et il propose de compacter leur index.

Le chiffrement de 600 Go tourne à ~127 Mo/s, soit un peu plus d'une heure : `reencrypt` journalise chaque bloc avant de l'écrire, pour pouvoir reprendre en cas de coupure.

### Les vidéos

⬜ Pas encore fait.

### Timeshift

⬜ Pas encore fait.

## Ce qui reste à régler

**Les keyfiles.** Ils doivent être rangés sur une racine **chiffrée**. Tant que la racine ne l'est pas, n'importe qui pourrait les lire sur le disque. En attendant, les partitions s'ouvrent avec la passphrase commune.

**Debian.** Arch et Debian partagent la même partition Timeshift. Une fois chiffrée, Arch l'ouvrira avec son keyfile, mais Debian n'en aura pas : sa racine est en clair, un keyfile y serait lisible par tous. À trancher avant de chiffrer cette partition.
