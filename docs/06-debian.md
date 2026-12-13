# 6. Chiffrer Debian

Debian est mon hôte KVM sans écran, en dual boot sur le même SSD qu'Arch. Il monte aussi les partitions des VMs et des ISO. Tant que sa racine restait en clair, il ne pouvait pas avoir de keyfiles pour ces partitions : ils auraient été lisibles par n'importe qui. Il fallait donc le chiffrer à son tour.

Le prix à payer : avec un PIN, chaque redémarrage de ce serveur sans écran demande d'être devant la machine.

## GRUB ou UKI

| | GRUB avec un `/boot` séparé en clair | UKI signée, comme Arch |
|---|---|---|
| Principe | Garder la chaîne shim et GRUB de Debian | Le firmware lance directement une UKI signée avec ma clé |
| Point faible | L'initramfs reste en clair et n'est pas vérifié : on pourrait le piéger pour voler le PIN | La clé de signature doit être copiée sur Debian |

J'ai choisi l'UKI : le noyau et l'initramfs sont signés, et c'est la même mécanique que sur Arch. La clé de signature n'est copiée sur Debian qu'**après** le chiffrement de sa racine.

## Préparer Debian depuis Arch

Tout s'est fait depuis Arch, sans démarrer Debian. D'abord une sauvegarde complète de sa racine, sur une partition chiffrée :

```bash
sudo mount -o ro $DEB /mnt/debian
sudo tar --xattrs --acls --numeric-owner -C /mnt/debian -cpzf debian-root-avant-luks.tgz .
```

Puis, en chroot (`arch-chroot` fonctionne avec n'importe quelle distribution) :

```bash
apt install --no-install-recommends dracut systemd-ukify systemd-cryptsetup cryptsetup-bin tpm2-tools sbsigntool systemd-boot-efi
printf 'layout=uki\ninitrd_generator=dracut\nuki_generator=ukify\n' > /etc/kernel/install.conf
```

`initramfs-tools`, l'outil par défaut de Debian, ne sait pas utiliser le TPM : dracut le remplace. `systemd-boot-efi` fournit seulement le stub dont ukify a besoin pour fabriquer l'UKI. J'ai aussi désactivé le swap de Debian, qui était en clair, puis supprimé sa partition.

## Le chiffrement

Même méthode que pour les autres partitions ext4 : réduire de 64 MiB, chiffrer sur place, rendre l'espace.

```bash
sudo e2fsck -f $DEB
sudo resize2fs $DEB <taille - 64>M
sudo cryptsetup reencrypt --encrypt --type luks2 --reduce-device-size 32M $DEB
```

Avec une passphrase propre à Debian. Durée : 8 minutes pour 48 GiB, à 105 MiB/s.

![Chiffrement de la racine Debian terminé](img/06-debian-chiffree.png)

## Faire démarrer Debian en UKI

Toujours en chroot depuis Arch, une fois la racine chiffrée ouverte et montée :

| Fichier | Rôle |
|---|---|
| `/etc/kernel/secureboot/db.key` et `db.pem` | Ma clé de signature, copiée depuis Arch, en `600` |
| `/etc/kernel/cmdline` | `rd.luks.name=<UUID>=root rd.luks.options=discard,tpm2-device=auto root=/dev/mapper/root rw systemd.gpt_auto=0 loglevel=3 rd.udev.log_level=3 i8042.reset=1` |
| `/etc/dracut.conf.d/90-luks-tpm.conf` | Force les modules `systemd`, `crypt` et `tpm2-tss`, avec `hostonly_cmdline="no"` pour que dracut n'ajoute pas ses propres paramètres |
| `/etc/kernel/uki.conf` | Dit à ukify de signer avec ma clé |
| `/etc/kernel/postinst.d/zz-kernel-install` | Régénère et signe l'UKI à chaque mise à jour du noyau |

```bash
kernel-install add $KVER /boot/vmlinuz-$KVER
sbverify --list /boot/efi/EFI/Linux/*.efi
```

Avant de redémarrer, j'ai vérifié depuis Arch que l'UKI contient bien la cmdline et les modules LUKS et TPM :

```bash
sudo objcopy -O binary --only-section=.cmdline "$U" /tmp/cmdline
sudo objcopy -O binary --only-section=.initrd "$U" /tmp/initrd.img
sudo lsinitcpio -l /tmp/initrd.img | grep -E 'systemd-cryptsetup|tpm2'
```

Puis une entrée de démarrage, avec `--create-only` pour ne pas toucher à l'ordre : Arch reste le système par défaut, Debian se choisit avec F12.

```bash
sudo efibootmgr --create-only --disk /dev/nvmeXn1 --part 1 --label "Debian (UKI)" --loader '\EFI\Linux\<fichier>.efi'
```

## Les VMs, les ISO et Timeshift

J'ai simplement copié les keyfiles d'Arch pour ces trois partitions : ce sont déjà des clés valides, pas besoin de nouveaux slots. Une ligne chacune dans le crypttab de Debian, et `x-systemd.device-timeout=30s` dans son fstab.

Debian ouvre aussi la partition Timeshift avec le keyfile d'Arch : ses snapshots restent en dehors de sa racine, comme ceux d'Arch. Sa config Timeshift n'a pas eu à changer, car l'UUID du btrfs survit au chiffrement sur place.

![Timeshift sur Debian : partition chiffrée, premier snapshot](img/06-timeshift-debian.jpg)

Un piège : Timeshift affiche les snapshots des deux systèmes dans la même liste. Restaurer un snapshot d'Arch depuis Debian écraserait Debian. Je préfixe donc les commentaires des snapshots Debian par « Headless ».

## Premier essai : TPM + PIN enrôlé depuis Arch

L'UKI de Debian est signée avec la même clé que celles d'Arch, et démarre par le même chemin. Le PCR 7 est donc identique pour les deux systèmes, et j'ai pu enrôler le TPM depuis Arch :

```bash
sudo systemd-cryptenroll --recovery-key $DEB
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes $DEB
```

La preuve : le `tpm2-policy-hash` affiché par `luksDump` est exactement le même pour Arch et pour Debian.

Et un test du déverrouillage par TPM, sans redémarrer :

```bash
sudo /usr/lib/systemd/systemd-cryptsetup attach debtest $DEB - tpm2-device=auto
sudo cryptsetup close debtest
```

Sur le papier, tout était bon. Au premier démarrage, non : voir plus bas.

## Ce qui a mal tourné pendant la préparation

- Le paquet s'appelle `sbsigntool` sous Debian, `sbsigntools` sous Arch.
- L'ESP est montée en `fmask=0077` : un `ls` avec joker, lancé sans `sudo`, ne trouve rien.
- `/etc/crypttab` n'est lisible que par root : mon premier `grep` sans `sudo` a laissé le crypttab de Debian vide.
- Les commandes collées après un `exit` de chroot se perdent : Debian est resté monté.

## Ce qui a coincé au premier démarrage

**Le PIN refusé.** J'avais enrôlé le TPM depuis Arch, avec son systemd 262. Debian démarre avec systemd 257, qui n'a pas su utiliser ce jeton : le PIN était refusé, et Debian retombait sur la passphrase. Le test fait depuis Arch passait, justement parce qu'il utilisait la même version de systemd des deux côtés.

La correction : enrôler le TPM **depuis Debian lui-même**. Pour éviter de taper la longue passphrase à la console, j'ai ajouté depuis Arch une passphrase temporaire courte (la longue se colle depuis le gestionnaire de mots de passe), puis lancé sur Debian un petit script qui vérifie que la temporaire est bien dans le slot attendu, enrôle le TPM avec `PASSWORD=` pour ne la taper qu'une fois, et supprime ce slot avec `luksKillSlot -q`.

| Slot | Rôle |
|---|---|
| 0 | Passphrase Debian, en secours |
| 1 | Clé de récupération, en secours |
| 4 | TPM + PIN, au quotidien |

**L'entrée de démarrage invisible.** Créée avec `--create-only`, elle n'apparaissait pas dans le menu F12 : le firmware Lenovo n'y affiche que les entrées présentes dans le `BootOrder`. Il a fallu l'y ajouter avec `efibootmgr -o`. Pour démarrer Debian une seule fois depuis Arch : `sudo efibootmgr --bootnext <numéro>`.

**Un démarrage illisible.** Les avertissements du noyau s'imprimaient par-dessus l'invite du PIN. Je voulais garder le défilement des lignes de systemd, donc pas de `quiet` : seulement `loglevel=3 rd.udev.log_level=3`, qui masque les messages du noyau sans toucher à ceux de systemd. Même réglage sur Arch.

**Le clavier bloqué.** De temps en temps, le message `atkbd serio0: Failed to enable keyboard` apparaissait, et le clavier interne ne répondait plus à l'invite. Il fallait éteindre de force. `i8042.reset=1` dans la cmdline des deux systèmes réinitialise le contrôleur du clavier au démarrage. En attendant, un clavier USB fonctionne toujours à cette étape.

**Un piège évité.** L'entrée de démarrage pointait vers un fichier portant le numéro de version du noyau. Après une mise à jour suivie d'un `autoremove`, elle aurait pointé vers un fichier supprimé. Un petit script, appelé par les hooks du noyau, copie maintenant la dernière UKI vers un nom fixe, `EFI/Linux/debian.efi`, et l'entrée `Debian (stable)` pointe vers ce fichier.

Ces réglages sont faits par un script unique, lancé sur Debian, qui commence par un diagnostic et finit par un bilan.

## Le résultat

![Menu F12 : Arch zen, Arch lts, Debian](img/06-menu-demarrage.jpg)

Au démarrage, les lignes de systemd défilent, et l'invite du PIN reste lisible :

![Invite du PIN au démarrage de Debian](img/06-invite-pin-debian.jpg)

## La première mise à jour

Avant le premier `apt full-upgrade`, j'ai retiré GRUB et shim de Debian : une mise à jour de GRUB aurait relancé `grub-install` et pu remettre une entrée « debian » devant Arch dans l'ordre de démarrage. Sur Debian 13, `grub-efi-amd64-signed` est protégé, il a fallu `--allow-remove-essential`. J'ai ensuite supprimé `EFI/debian` et `EFI/BOOT` de l'ESP.

La mise à jour elle-même s'est faite en chroot depuis Arch, avec l'ESP montée dans le chroot pour que la nouvelle UKI arrive au bon endroit. Le hook a généré et signé l'UKI du nouveau noyau, et mis à jour `debian.efi`. Le TPM n'a pas eu besoin d'être réenrôlé : le PCR 7 mesure les clés Secure Boot, pas le contenu de l'UKI.
