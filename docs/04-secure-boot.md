# 4. Secure Boot

Le Secure Boot fait vérifier par le firmware la signature de tout ce qu'il démarre. J'utilise mes propres clés, générées avec `sbctl`, et je garde celles de Microsoft à côté : sans elles, le shim de Debian et certains firmwares de composants seraient refusés.

## Ce qui démarre depuis l'ESP

```bash
sudo efibootmgr
sudo find /boot/EFI -iname '*.efi' | sort
```

| Fichier | Rôle | Action |
|---|---|---|
| `EFI/Linux/arch-linux-zen.efi`, `arch-linux-lts.efi` | Mes UKI, lancées directement par le firmware | Signées avec ma clé |
| `EFI/debian/*`, `EFI/BOOT/*` | Shim, GRUB et MokManager de Debian | Pas touchés : déjà signés par Microsoft et Debian |
| `EFI/BOOT/BOOTX64.EFI` sur la clé Ext-access | Le chargeur Limine de ma clé de secours | Signé avec ma clé |

Avant de commencer, une sauvegarde de l'ESP :

```bash
sudo tar -C /boot -czf ~/esp-avant-sb.tgz .
```

## Créer les clés et signer

```bash
sudo pacman -S sbctl
sudo sbctl create-keys
sudo sbctl sign -s /boot/EFI/Linux/arch-linux-zen.efi
sudo sbctl sign -s /boot/EFI/Linux/arch-linux-lts.efi
sudo sbctl sign /mnt/extesp/EFI/BOOT/BOOTX64.EFI
```

Avec `-s`, sbctl enregistre les fichiers dans sa base (`sbctl list-files`), et son hook mkinitcpio les re-signe à chaque mise à jour du noyau. Les clés restent dans `/var/lib/sbctl/keys`, sur la racine chiffrée.

Pour Ext-access, il y a deux limites. Si Limine est mis à jour depuis la clé, sa signature saute, et il faut la refaire depuis My-ship. Et Limine ne vérifie pas le noyau qu'il charge : la clé démarre, mais sa chaîne de confiance est moins stricte que celle de My-ship.

## Qui fait confiance à qui

```mermaid
flowchart TD
    PK["PK : ma clé maître"] -- "autorise les changements de" --> KEK["KEK : ma clé + Microsoft"]
    KEK -- "autorise les changements de" --> DB["db : ma clé + certificats Microsoft"]
    DB -- "le firmware démarre" --> U["Mes UKI Arch et Debian,<br/>Limine d'Ext-access"]
    DB -- "le firmware démarre" --> M["Firmwares de composants,<br/>tout ce que Microsoft a signé"]
```

La **db** est la liste que le firmware consulte avant de lancer quoi que ce soit. La **KEK** et la **PK** servent seulement à protéger cette liste : sans la clé du dessus, impossible d'y ajouter une clé pirate.

## Enrôler les clés

Dans le BIOS, Security → Secure Boot → **Reset to Setup Mode**. Le firmware efface sa clé maître et accepte de nouvelles clés.

![Confirmation du passage en Setup Mode](img/04-bios-reset-confirmation.jpg)

![Firmware en Setup Mode](img/04-bios-setup-mode.jpg)

De retour dans Arch :

```bash
sudo chattr -i /sys/firmware/efi/efivars/{KEK,db}-*
sudo sbctl enroll-keys -m
```

Le `chattr -i` est nécessaire : le noyau protège certaines variables EFI contre l'écriture. `-m` ajoute les certificats Microsoft à côté des miens.

![Clés enrôlées](img/04-cles-enrolees.png)

Pour vérifier que le certificat qui signe le shim de Debian est bien présent :

```bash
mokutil --db | grep -E 'Subject:.*CN='
```

On doit y trouver `Database Key` (ma clé), `Microsoft Corporation UEFI CA 2011` et `Microsoft UEFI CA 2023`.

## Activer

Dans le BIOS : Secure Boot sur **On**, et un **mot de passe superviseur**. Sans ce mot de passe, n'importe qui pourrait désactiver le Secure Boot en deux clics.

![Secure Boot actif, en User Mode avec des clés personnalisées](img/04-bios-secure-boot-on.jpg)

À l'entrée dans le BIOS, le mot de passe superviseur est maintenant demandé :

![Le BIOS demande le mot de passe superviseur](img/04-bios-mot-de-passe.jpg)

```bash
sudo sbctl status
```

![Secure Boot actif dans Arch](img/04-secure-boot-actif.png)

## Est-ce que tout démarre encore ?

Debian démarre toujours, via son shim :

![Debian démarre sous Secure Boot](img/04-debian-secure-boot.jpg)

La clé Ext-access aussi :

![Ext-access démarre sous Secure Boot](img/04-ext-access-secure-boot.jpg)

Depuis l'étape 6, Debian ne passe plus par son shim : il démarre une UKI signée avec ma clé, comme Arch.
