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

✅ Terminé.

Avant de démonter, il faut arrêter libvirt, sinon la partition reste occupée.

J'ai oublié le `umount`. Pas de dégât : `e2fsck` et `resize2fs` refusent de toucher une partition montée.

`e2fsck` m'a ensuite proposé d'optimiser les « extent trees » de dizaines de fichiers. Ce n'est pas une erreur : mes images de VM étaient très fragmentées, et il propose de compacter leur index.

Le chiffrement a pris **3 h 29 min** pour 600 Go, contre 25 min pour les vidéos sur l'autre disque :

![Les deux chiffrements terminés](img/03-chiffrement-termine.png)

*En haut les VMs (49 Mio/s), en bas les vidéos (186 Mio/s).*

Le NVMe des VMs écrit vite tant que son cache rapide tient, puis tombe très bas sur une réécriture complète. Et `reencrypt` journalise chaque bloc avant de l'écrire, pour pouvoir reprendre en cas de coupure.

À la réouverture, j'ai tapé les commandes dans un autre terminal, où la variable `$VM` n'existait pas. Tout a échoué proprement, sauf une ligne ajoutée à `crypttab` avec un UUID vide. Supprimée avant de redémarrer.

    vm-storage UUID=<UUID LUKS> none luks,discard

![VMs rouvertes](img/03-vms-rouverte.png)

*La partition est en LUKS2 (AES-XTS 512 bits), montée sur le dossier de libvirt, et les deux partitions sont dans `crypttab`.*

### Les vidéos

✅ Terminé.

Rien de particulier à arrêter : fermer le lecteur vidéo et Dolphin, puis démonter. `e2fsck` a juste recréé `lost+found`, absent depuis longtemps.

`Tout` est sur l'autre NVMe, donc je l'ai chiffrée pendant que les VMs tournaient encore : chaque disque travaille de son côté, sans ralentir l'autre.

274 Gio en 25 minutes, 186 Mio/s en moyenne. Le débit a commencé à 480 Mio/s, puis il est tombé une fois le cache rapide du SSD rempli : la vitesse annoncée d'un SSD n'est pas celle d'une réécriture complète.

Ensuite, ouverture et remontage :

    sudo cryptsetup open $TOUT tout
    sudo e2fsck -f /dev/mapper/tout
    sudo resize2fs /dev/mapper/tout
    sudo mount /dev/mapper/tout ~/Videos

Et une ligne dans `/etc/crypttab` pour l'ouvrir au démarrage :

    tout UUID=<UUID LUKS> none luks,discard

![Tout rouverte après chiffrement](img/03-tout-rouverte.png)

*La partition est maintenant `crypto_LUKS`, ouverte avec la passphrase commune, puis agrandie et remontée sur ~/Videos.*

### Timeshift

⬜ Pas encore fait.

## Ce qui reste à régler

**Les keyfiles.** Ils doivent être rangés sur une racine **chiffrée**. Tant que la racine ne l'est pas, n'importe qui pourrait les lire sur le disque. En attendant, les partitions s'ouvrent avec la passphrase commune.

**Debian.** Arch et Debian partagent la partition Timeshift, et Debian monte aussi la partition des VMs. Sa racine est en clair : un keyfile y serait lisible par tous. Décision : Debian sera chiffré à son tour, avec TPM + PIN, et gardera ses snapshots Timeshift sur sa propre racine. En attendant, il démarre sans ses VMs (son fstab a `nofail`).
