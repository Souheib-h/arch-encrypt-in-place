# Horizon

Le démarrage, l'écran de connexion et l'écran de verrouillage de My-ship : une pluie de caractères, une ligne de mer et un petit voilier.

Logo Arch, pluie, code du TPM, bureau, verrouillage, connexion, extinction : partout la même scène.

Tout ce qu'il faut pour refaire, modifier ou réparer Horizon est dans ce dossier.

## Par où commencer

| Je veux | Lire |
|---|---|
| Installer sur une machine neuve | La suite de cette page |
| Changer un mot, une couleur, une vitesse | [docs/modifier.md](docs/modifier.md) |
| Réparer, mettre à jour ou tout retirer | [docs/depannage.md](docs/depannage.md) |
| Savoir comment ça marche et pourquoi | [docs/comprendre.md](docs/comprendre.md) |

## Contenu

| Dossier | Rôle |
|---|---|
| `systeme/` | Fichiers à recopier à la racine, rangés comme sur la machine |
| `verrou/` | Greffon DMS pour l'écran de verrouillage, avec son installateur |
| `motdepasse/` | Greffon DMS pour les demandes de mot de passe des applications |
| `sources/` | `generer.py` dessine toutes les images, `modele.script` contient l'animation, `essai-fenetre.sh` la joue dans une fenêtre |
| `ranger.sh` | Recopie ici ce qui est installé sur la machine, avant un commit |

Ce qui n'est pas ici, volontairement : `crypttab`, les lignes de commande du noyau, les clés et les en-têtes LUKS. Le dépôt est public. Le chiffrement est expliqué dans `arch-encrypt-in-place`.

## Installer sur une machine neuve

### Avant de commencer

- Arch Linux avec `linux-lts` et `linux-zen`, mkinitcpio avec les hooks `systemd` et `sd-encrypt`.
- Images noyau unifiées (UKI) dans `/boot/EFI/Linux`, signées par sbctl, avec une entrée de démarrage normale **qui fonctionne**.
- Une ligne de commande du noyau dans `/etc/kernel/cmdline`.
- SDDM, KWin et DMS 2.2 ou plus récent.
- La phrase de secours LUKS sous la main.
- Un écran de 1920 par 1200. Pour une autre taille, voir [docs/modifier.md](docs/modifier.md).

### 1. Copier les fichiers

Les deux presets remplacent ceux de la machine : les comparer avant.

```bash
cd ~/system-scripts/horizon
sudo pacman -S --needed plymouth
diff -r systeme/etc/mkinitcpio.d /etc/mkinitcpio.d
sudo cp -a /etc/mkinitcpio.d /etc/mkinitcpio.d.avant-horizon
sudo cp -r --no-preserve=ownership systeme/. /
```

Les trois fichiers `disques.conf` font attendre libvirt jusqu'au montage de `/var/lib/libvirt/images` et de `/home/darkvador/ISOs`. Si ces montages n'existent pas, supprimer ces fichiers dans `/etc/systemd/system/`.

### 2. Lignes de commande du noyau

On part de celle qui fonctionne déjà.

```bash
sed '1s/^/quiet splash vt.global_cursor_default=0 /' /etc/kernel/cmdline | sudo tee /etc/kernel/cmdline-myship
sed '1s/$/ plymouth.enable=0/' /etc/kernel/cmdline | sudo tee /etc/kernel/cmdline-secours
```

### 3. Construire et vérifier

```bash
sudo systemctl daemon-reload
sudo systemctl enable my-ship-logs.service
sudo mkinitcpio -P
sudo sbctl verify
```

Résultat attendu : cinq fichiers `arch-linux-*.efi` signés. Si l'un d'eux ne l'est pas : `sudo sbctl sign -s /boot/EFI/Linux/FICHIER.efi`.

### 4. Créer les entrées de démarrage

`nvme0n1` et `nvme1n1` s'échangent d'un démarrage à l'autre. Le disque est donc retrouvé à partir de `/boot`.

```bash
part=$(findmnt -nvo SOURCE -t vfat /boot)
disque=/dev/$(lsblk -no PKNAME "$part")
num=$(cat /sys/class/block/"${part##*/}"/partition)
echo "$disque, partition $num"

entree() { sudo efibootmgr --quiet --create-only --disk "$disque" --part "$num" --label "$1" --loader "\\EFI\\Linux\\$2"; }
entree "My-ship"              arch-linux-lts-myship.efi
entree "My-ship (zen)"        arch-linux-zen-myship.efi
entree "Arch Linux (secours)" arch-linux-lts-secours.efi
efibootmgr
```

Ne lancer ces lignes qu'une fois : chaque appel ajoute une entrée.

### 5. Essayer une seule fois

Remplacer `0006` par le numéro de l'entrée « My-ship ».

```bash
sudo efibootmgr --bootnext 0006
systemctl reboot
```

Si quelque chose ne va pas, un simple redémarrage revient à l'entrée habituelle.

Quand tout va bien, mettre « My-ship » en premier. **La liste doit reprendre tous les numéros déjà présents**, sinon les autres entrées sortent du menu :

```bash
efibootmgr | grep BootOrder
sudo efibootmgr --bootorder 0006,0005,0000,0001,0004
```

### 6. Écran de verrouillage

Depuis la session niri, une fois DMS lancé au moins une fois, et sans sudo :

```bash
cd ~/system-scripts/horizon/verrou && python3 verrou.py installer && dms restart
```

### 7. Demande de mot de passe

La fenêtre qui s'ouvre quand une application veut les droits administrateur, comme Timeshift.

```bash
cp -r ~/system-scripts/horizon/motdepasse/myShipAuth ~/.config/dms/plugins/
dms restart && sleep 5
dms ipc call plugins enable myShipAuth
pkexec true
```

La dernière commande ouvre la fenêtre pour l'essayer. Elle ne fait rien d'autre.

Par défaut, Arch compte Échap comme un mauvais mot de passe, et trois échecs bloquent le compte dix minutes. Pour que seule une vraie erreur compte :

```bash
sudo bash ~/system-scripts/horizon/motdepasse/annulation.sh installer
```

### 8. Contrôler

```bash
systemctl --failed
efibootmgr | grep -E 'BootCurrent|My-ship'
```

Puis verrouiller avec `Mod+L`, et fermer la session pour voir l'écran de connexion.

## Garder ce dossier à jour

```bash
bash ~/system-scripts/horizon/ranger.sh
dot add ~/system-scripts/horizon && dot status
dot commit -m "Horizon : ce qui change" && dot push
```

`ranger.sh` s'arrête s'il trouve un UUID, une clé privée ou un paramètre `rd.luks`.

## Crédits

Le logo affiché au départ est celui d'Arch Linux, une marque de son projet.
