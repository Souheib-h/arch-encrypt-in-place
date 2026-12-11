# 2. Chiffrer la racine

✅ Terminé.

La racine est la partie délicate : on ne peut pas chiffrer un système qui tourne dessus. Il faut démarrer sur autre chose. Je vais utiliser ma clé USB d'administration (un Arch installé sur une clé Ventoy), plus pratique qu'une ISO : navigateur, tmux, mes alias.

## Préparation

✅ Terminé.

**Mes UKI étaient déjà en place.** Le firmware lançait directement `arch-linux-zen.efi` et `arch-linux-lts.efi`. Rien à changer côté EFI : il suffit de les régénérer avec la nouvelle ligne de démarrage.

**L'initramfs devait passer à systemd.** Mes hooks utilisaient l'ancien initramfs (busybox). Le déverrouillage par TPM a besoin de celui de systemd :

    HOOKS=(base systemd autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt filesystems fsck)

C'était le changement le plus risqué, alors je l'ai testé **seul**, avant tout chiffrement : d'abord le noyau zen (lts gardé intact en secours), puis lts. Les deux ont démarré. Si le boot casse pendant le chiffrement, ce ne sera pas à cause des hooks.

**Arch utilisait le swap de Debian, en clair.** Il n'était même pas dans mon fstab : systemd l'activait tout seul parce que la partition a le type GPT « swap ». Une option sur la ligne de démarrage l'en empêche :

    systemd.gpt_auto=0

**LUKS a besoin de place pour son en-tête.** Btrfs se réduit à chaud :

    sudo btrfs filesystem resize -64M /

## Le chiffrement

Fait depuis Ext-access, mon Arch de secours sur clé USB, avec la racine de My-ship démontée. Avant de lancer, j'ai vérifié trois choses :

- `btrfs check --readonly` : aucune erreur
- la marge entre la partition et le système de fichiers : exactement 64 MiB, ce qu'il faut pour l'en-tête LUKS
- le chargeur branché

```bash
ROOT=/dev/disk/by-partuuid/<PARTUUID-racine>
sudo cryptsetup reencrypt --encrypt --type luks2 --reduce-device-size 32M $ROOT
```

Durée : 62 minutes pour 150 GiB, soit 41 MiB/s. C'est plus lent que pour la partition des vidéos, parce que le contrôleur du SSD a chauffé jusqu'à 83 °C et s'est bridé.

![Chiffrement de la racine terminé](img/02-racine-chiffree.png)

**Erreur faite :** à l'invite, j'ai tapé la passphrase commune des partitions secondaires au lieu de celle de la racine. Pas grave, on la remplace sans rien rechiffrer :

```bash
sudo cryptsetup luksAddKey $ROOT        # ajoute la bonne passphrase
sudo cryptsetup open --test-passphrase $ROOT && echo OK
sudo cryptsetup luksRemoveKey $ROOT     # supprime la commune
sudo cryptsetup luksDump $ROOT | grep -E '^\s+[0-9]+: luks2'
```

## Faire démarrer My-ship sur la racine chiffrée

Toujours depuis Ext-access, en chroot dans My-ship :

```bash
sudo cryptsetup open $ROOT myship
sudo mount -o subvol=@ /dev/mapper/myship /mnt
sudo mount /dev/disk/by-uuid/<UUID-ESP> /mnt/boot
sudo arch-chroot /mnt
```

La ligne de commande du noyau indique à l'initramfs quel volume ouvrir :

```bash
LUKS=$(cryptsetup luksUUID $ROOT)
echo "rd.luks.name=$LUKS=root rd.luks.options=discard root=/dev/mapper/root rootflags=subvol=@ rw rootfstype=btrfs zswap.enabled=0 systemd.gpt_auto=0" > /etc/kernel/cmdline
mkinitcpio -P
```

Les hooks systemd (`sd-encrypt`) étaient déjà en place depuis la préparation. `mkinitcpio -P` régénère les deux UKI, zen et lts.

## Premier démarrage

La passphrase longue est pénible à taper à chaque démarrage. J'ai donc ajouté une passphrase temporaire, plus courte, dans un deuxième slot. Elle sera supprimée quand le TPM avec PIN sera en place. La longue reste dans son slot, pour les secours.

Au démarrage, une seule invite, celle de la racine :

![Invite de la passphrase au démarrage](img/02-invite-passphrase.jpg)

Une fois dans My-ship, je rends au système de fichiers les 64 MiB retirés avant le chiffrement, puis je vérifie :

```bash
sudo btrfs filesystem resize max /
lsblk -f
sudo cryptsetup status root | head -3
systemctl --failed
```

Tout est ouvert et monté, aucun service en échec.
