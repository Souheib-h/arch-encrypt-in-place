# arch-luks-tpm-secureboot

Notes sur le chiffrement de mon portable Arch (ThinkPad E14 Gen 5) après coup, sans réinstaller.

Au boot je tape un PIN, le TPM libère la clé de la racine, et les autres partitions s'ouvrent avec des keyfiles. Si le TPM refuse (BIOS mis à jour, disque dans une autre machine), une passphrase prend le relais.

## Setup final

- Racine btrfs : LUKS2, TPM2 + PIN (PCR 7), passphrase et clé de récupération en secours
- Partitions secondaires (VMs, vidéos, Timeshift) : LUKS2, keyfiles dans `crypttab`
- Boot : UKI signée avec sbctl, Secure Boot actif, clés Microsoft gardées pour le dual-boot Debian
- Pas chiffré : la partition des ISOs, et le dépôt Borg (déjà chiffré par Borg)

## Ce que ça couvre, et ce que ça ne couvre pas

Protège contre le vol ou la perte de la machine éteinte, et contre une modification de la chaîne de boot. Ne protège pas une machine volée allumée ou en veille.

## Étapes

1. [Sauvegarde](docs/01-backup.md)
2. [LUKS sur la racine + UKI](docs/02-luks-root.md)
3. [Partitions secondaires](docs/03-secondary-disks.md)
4. [Secure Boot](docs/04-secure-boot.md)
5. [TPM + PIN](docs/05-tpm.md)
6. [Secours](docs/recovery.md)

## Liens

- https://wiki.archlinux.org/title/Dm-crypt/Device_encryption
- https://wiki.archlinux.org/title/Unified_kernel_image
- https://wiki.archlinux.org/title/Unified_Extensible_Firmware_Interface/Secure_Boot
- https://wiki.archlinux.org/title/Trusted_Platform_Module
- https://www.freedesktop.org/software/systemd/man/latest/systemd-cryptenroll.html
