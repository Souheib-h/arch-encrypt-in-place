# En cas de problème

Secours testés le 12 décembre 2026 : chaque passphrase a été vérifiée sur son propre slot.

## Où sont les secours

| Secours | Où |
|---|---|
| Passphrase longue de la racine, clé de récupération, passphrase commune, passphrase et clé de récupération de Debian, passphrase d'Ext-access, passphrase du HDD | Gestionnaire de mots de passe |
| Mot de passe superviseur du BIOS | Gestionnaire de mots de passe |
| En-têtes LUKS de My-ship (Arch, Debian, partitions secondaires) et d'Ext-access, sauvegarde de l'ESP | HDD chiffré, `luks-headers/` |
| En-tête LUKS du HDD, sauvegarde de l'ESP | Partition ISO (deuxième SSD), `.luks-headers/` |

Règle : l'en-tête d'un disque n'est jamais rangé sur ce même disque.

## Le TPM refuse le PIN

Après une mise à jour du BIOS ou de la liste de révocation Secure Boot, le PCR 7 change et le TPM refuse de libérer la clé. Ce n'est pas une panne.

1. À l'invite, taper le PIN normalement. S'il est refusé, systemd finit par proposer la passphrase. Ne jamais valider un PIN vide : le TPM le compte comme un essai raté.
2. Taper la passphrase longue, ou la clé de récupération.
3. Une fois dans le système, réenrôler le TPM :

```bash
sudo systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes $ROOT
```

Attention : le TPM bloque après plusieurs PIN faux d'affilée. Ne pas insister, passer directement à la passphrase.

Pour Debian, c'est la même commande, mais lancée **depuis Debian** : un jeton enrôlé avec le systemd d'Arch (262) n'a pas fonctionné avec celui de Debian (257). Voir [l'étape 6](06-debian.md).

## Une partition secondaire ne s'ouvre pas

Le système démarre quand même, grâce à `nofail`. Pour l'ouvrir à la main avec la passphrase commune :

```bash
sudo cryptsetup open /dev/disk/by-partuuid/<PARTUUID> <nom>
sudo mount -a
```

Si le keyfile a disparu de `/etc/cryptsetup-keys.d/`, en recréer un :

```bash
sudo dd if=/dev/urandom of=/etc/cryptsetup-keys.d/<nom>.key bs=512 count=1
sudo chmod 400 /etc/cryptsetup-keys.d/<nom>.key
sudo cryptsetup luksAddKey /dev/disk/by-partuuid/<PARTUUID> /etc/cryptsetup-keys.d/<nom>.key
```

Puis supprimer l'ancien slot du keyfile perdu avec `luksKillSlot`, après avoir repéré le bon numéro avec `--test-passphrase --key-slot`.

Si une partition met plus de 30 secondes à s'ouvrir au démarrage, augmenter `x-systemd.device-timeout` dans `/etc/fstab`.

## Un en-tête LUKS est abîmé

Symptôme : `Device is not a valid LUKS device`, alors que la passphrase est bonne. Restaurer la sauvegarde, depuis Ext-access :

```bash
sudo cryptsetup luksHeaderRestore /dev/disk/by-partuuid/<PARTUUID> --header-backup-file <nom>.img
```

Une sauvegarde d'en-tête contient les slots du jour où elle a été faite. Après chaque changement de passphrase, il faut refaire les sauvegardes et supprimer les anciennes.

## Secure Boot Violation au démarrage

Une UKI n'est pas signée, en général après une mise à jour où le hook sbctl n'a pas tourné.

1. F12, démarrer sur l'autre noyau (zen ou lts) s'il est signé.
2. Sinon, entrer dans le BIOS (mot de passe superviseur), désactiver temporairement le Secure Boot, démarrer.
3. Re-signer, puis réactiver le Secure Boot :

```bash
sudo sbctl verify
sudo sbctl sign-all
```

Désactiver le Secure Boot change le PCR 7 : le PIN ne marchera pas pendant ce démarrage, il faut la passphrase longue.

## Ext-access ne démarre plus

Après une mise à jour de Limine depuis la clé, sa signature saute. Depuis My-ship, avec la clé branchée :

```bash
sudo mount /dev/disk/by-uuid/<UUID-ESP-clé> /mnt/extesp
sudo sbctl sign /mnt/extesp/EFI/BOOT/BOOTX64.EFI
sudo umount /mnt/extesp
```

## Réparer My-ship depuis Ext-access

```bash
ROOT=/dev/disk/by-partuuid/<PARTUUID-racine>
sudo cryptsetup open $ROOT myship
sudo mount -o subvol=@ /dev/mapper/myship /mnt
sudo mount /dev/disk/by-uuid/<UUID-ESP> /mnt/boot
sudo arch-chroot /mnt
```

En sortant : `exit`, `sudo umount -R /mnt`, `sudo cryptsetup close myship`.

## Diagnostic rapide

```bash
sudo sbctl status
lsblk -o NAME,TYPE,FSTYPE,MOUNTPOINTS
sudo cryptsetup luksDump $ROOT | grep -E '^\s+[0-9]+: '
systemd-analyze blame | grep cryptsetup
systemctl --failed
journalctl -b -p err
```

Un script complet de diagnostic en lecture seule existe à part : il n'est pas dans le dépôt, car il contient les identifiants des partitions.
