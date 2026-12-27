# Démarrage, disques et secours de My-ship

Ce document couvre ce que le dépôt `my-ship-dotfiles` ne dit pas : les disques chiffrés, le TPM et la réparation depuis une clé USB. Il ne contient ni UUID, ni clé, ni phrase. Les écrans du démarrage sont documentés dans le dépôt `my-ship-dotfiles`, dossier `horizon/`.

État décrit : 27 décembre 2026.

## Où se trouve quoi

| Quoi | Où |
|---|---|
| Phrases LUKS, clé de récupération, mot de passe du BIOS | Gestionnaire de mots de passe |
| Copies des en-têtes LUKS | Disque externe Toshiba, partition chiffrée |
| Configuration du démarrage avec les UUID | `~/sauvegarde-boot/horizon-complet.tar.gz`, à garder privé |
| Thème, presets, documentation | Dépôt public `my-ship-dotfiles`, dossier `horizon/` |
| Clés de signature Secure Boot | `/var/lib/sbctl` |
| Système entier | Timeshift, instantané « Horizon termine » |

**À vérifier une fois :** l'archive, les en-têtes et l'instantané doivent aussi exister ailleurs que dans le portable. Une copie sur la machine en panne ne sert à rien.

## 1. Les disques secondaires

`tout`, `vm-storage`, `system-backup` et `iso-storage` s'ouvrent avec un fichier de clé. Une ligne de `/etc/crypttab` ressemble à ceci :

```text
vm-storage  UUID=REMPLACER  /etc/cryptsetup-keys.d/vm-storage.key  luks,discard,nofail
```

`nofail` permet au bureau de s'ouvrir sans attendre ces disques, et à la machine de démarrer même si l'un d'eux manque. `lsblk -f` donne les UUID.

Comme les disques arrivent parfois après le bureau, libvirt doit les attendre. C'est le rôle des trois fichiers `disques.conf` du dossier `horizon/`.

### Pourquoi leur ouverture prenait dix secondes

LUKS2 protège chaque emplacement avec Argon2, un calcul volontairement lent. C'est utile contre quelqu'un qui devine une phrase. Un fichier de clé contient 512 octets aléatoires, impossibles à deviner : le calcul ne protège rien de plus.

Les emplacements des fichiers de clé sont donc passés à `pbkdf2` avec 1000 itérations, et sont essayés en premier. Durée : de 10 secondes à 0,25 seconde. L'emplacement 0, celui de la phrase, garde Argon2.

**Ne jamais faire ça sur un emplacement ouvert par une phrase.**

### Refaire la conversion

Sur une nouvelle installation, ou après l'ajout d'un disque :

```bash
sudo bash alleger-cles.sh tout iso-storage system-backup vm-storage
```

### Ajouter un disque

```bash
disque=/dev/REMPLACER
nom=REMPLACER
sudo dd if=/dev/urandom of=/etc/cryptsetup-keys.d/$nom.key bs=512 count=1
sudo chmod 400 /etc/cryptsetup-keys.d/$nom.key
sudo cryptsetup luksAddKey --pbkdf pbkdf2 --pbkdf-force-iterations 1000 "$disque" /etc/cryptsetup-keys.d/$nom.key
sudo cryptsetup open --test-passphrase --key-file /etc/cryptsetup-keys.d/$nom.key "$disque" && echo OK
```

La phrase du disque est demandée une fois. Ajouter ensuite les lignes dans `crypttab` et `fstab`, avec `nofail` dans les deux.

### Revenir en arrière

Trouver l'emplacement, puis le reconvertir :

```bash
disque=$(sudo cryptsetup status vm-storage | awk '/device:/{print $2}')
cle=/etc/cryptsetup-keys.d/vm-storage.key
sudo env LC_ALL=C cryptsetup open --test-passphrase -v --key-file $cle "$disque"
sudo cryptsetup luksConvertKey --key-slot NUMERO --key-file $cle --pbkdf argon2id "$disque"
sudo cryptsetup config --key-slot NUMERO --priority normal "$disque"
```

## 2. Sauvegarder les en-têtes LUKS

Un en-tête abîmé rend le disque illisible, même avec la bonne phrase. Refaire les copies après chaque changement de clé, de phrase ou de TPM.

```bash
dossier=/root/entetes-luks-$(date +%F)
sudo install -d -m 700 "$dossier"
for nom in root tout iso-storage system-backup vm-storage; do
  disque=$(sudo cryptsetup status "$nom" | awk '/device:/{print $2}')
  sudo cryptsetup luksHeaderBackup "$disque" --header-backup-file "$dossier/$nom.img"
done
sudo sh -c "cd $dossier && sha256sum *.img > SHA256SUMS && ls -l"
```

Copier ensuite ce dossier sur la partition chiffrée du disque externe. Une copie d'en-tête permet d'essayer des phrases sans avoir la machine : elle se garde comme une clé.

Restaurer un en-tête **remplace toutes les clés du disque** par celles du jour de la copie. Vérifier deux fois le disque, puis :

```bash
sudo cryptsetup luksHeaderRestore /dev/REMPLACER --header-backup-file FICHIER.img
```

## 3. Le TPM redemande la phrase

Le TPM donne la clé seulement si Secure Boot est dans le même état que le jour de l'enregistrement (PCR 7). Une mise à jour du BIOS ou de `dbx` change cet état. Une mise à jour du noyau, du thème ou de la ligne de commande ne le change pas.

Démarrer avec la phrase, vérifier que Secure Boot est actif, puis réenregistrer :

```bash
sbctl status
disque=$(sudo cryptsetup status root | awk '/device:/{print $2}')
sudo cryptsetup open --test-passphrase "$disque" && echo "phrase correcte"
sudo systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-with-pin=yes --tpm2-pcrs=7 "$disque"
sudo systemd-cryptenroll "$disque"
```

La dernière commande liste les emplacements : il doit rester au moins une phrase, la clé de récupération et un seul `tpm2`. Refaire ensuite la copie de l'en-tête.

Pour Debian, faire l'enregistrement **depuis Debian**. Un enregistrement fait par le systemd plus récent d'Arch ne marchait pas chez elle.

## 4. Réparer depuis une clé USB

À utiliser quand aucune entrée ne démarre.

1. F1, mot de passe du BIOS, désactiver Secure Boot. Ne pas effacer les clés Secure Boot.
2. F12, démarrer sur la clé Arch.
3. `loadkeys fr` si le clavier est en qwerty.
4. Repérer les partitions par leur taille : les noms `nvme0n1` et `nvme1n1` s'échangent.

```bash
lsblk -o NAME,SIZE,FSTYPE,PARTLABEL
cryptsetup open /dev/PARTITION_RACINE root
mount -o subvol=@ /dev/mapper/root /mnt
mount -o subvol=@home /dev/mapper/root /mnt/home
mount -o subvol=@log /dev/mapper/root /mnt/var/log
mount -o subvol=@pkg /dev/mapper/root /mnt/var/cache/pacman/pkg
mount /dev/PARTITION_EFI /mnt/boot
arch-chroot /mnt
```

Le nom `root` après `cryptsetup open` doit rester exactement celui-là.

Une fois à l'intérieur, selon la panne :

| Panne | Commandes |
|---|---|
| UKI absents, vides ou mal signés | `mkinitcpio -P`, puis `sbctl verify` |
| Mise à jour interrompue | `pacman -Syu`, puis `mkinitcpio -P` |
| Noyau cassé | `pacman -U /var/cache/pacman/pkg/linux-lts-VERSION.pkg.tar.zst` |
| `/boot` plein | `df -h /boot`, retirer un ancien `.efi`, puis `mkinitcpio -P` |
| Horizon en cause | Rien à réparer ici : utiliser l'entrée Arch Linux normale |

Pour finir :

```bash
exit
umount -R /mnt
cryptsetup close root
reboot
```

**Réactiver Secure Boot.** Tant qu'il est coupé, le TPM demande la phrase : c'est normal. Une fois réactivé avec les mêmes clés, le code du TPM remarche sans nouvel enregistrement.

## 5. Le BIOS a perdu les entrées

Démarrer une entrée restante, ou passer par la clé USB (partie 4, dans `arch-chroot`), puis :

```bash
part=$(findmnt -nvo SOURCE -t vfat /boot)
disque=/dev/$(lsblk -no PKNAME "$part")
num=$(cat /sys/class/block/"${part##*/}"/partition)
entree() { sudo efibootmgr --quiet --create-only --disk "$disque" --part "$num" --label "$1" --loader "\\EFI\\Linux\\$2"; }

entree "My-ship"                arch-linux-lts-myship.efi
entree "My-ship (zen)"          arch-linux-zen-myship.efi
entree "Arch Linux (linux-lts)" arch-linux-lts.efi
entree "Arch Linux (linux-zen)" arch-linux-zen.efi
entree "Arch Linux (secours)"   arch-linux-lts-secours.efi
efibootmgr
```

Ne recréer que celles qui manquent. Celle de Debian se recrée de la même façon, avec son propre fichier : `sudo find /boot/EFI -name '*.efi'`.

Choisir ensuite l'ordre avec `sudo efibootmgr --bootorder`, en reprenant tous les numéros existants.

## 6. Tout remonter sur un disque neuf

1. Installer Arch chiffré : le reste de ce dépôt.
2. Remettre les dotfiles et les paquets : `my-ship-dotfiles`, `README.md` puis `system-scripts/GUIDE.md`.
3. Vérifier qu'une entrée normale démarre avec le code du TPM.
4. Recréer les disques secondaires : partie 1.
5. Installer Horizon : `horizon/README.md`.
6. Copier les nouveaux en-têtes : partie 2.

Les anciennes lignes de commande et l'ancien `crypttab` sont dans `horizon-complet.tar.gz`, mais **leurs UUID ne valent plus rien sur un disque neuf**. Les lire comme modèle, ne pas les recopier :

```bash
mkdir /tmp/ancien && tar -xzf horizon-complet.tar.gz -C /tmp/ancien
```

## 7. À faire de temps en temps

| Quand | Quoi |
|---|---|
| Après un changement de clé, de phrase ou de TPM | Refaire la copie des en-têtes |
| Avant une mise à jour du BIOS | Avoir la phrase sous la main, prendre un instantané |
| Tous les trois mois | Taper la phrase LUKS une fois au démarrage, et démarrer l'entrée de secours |
| Vers le 10 janvier 2027 | Supprimer `/root/entetes-luks-2026-12-27`, une fois les nouvelles copies sur le disque externe |
