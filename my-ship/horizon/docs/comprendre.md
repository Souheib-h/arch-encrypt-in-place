# Comment Horizon fonctionne

## Du bouton d'allumage au bureau

| Ordre | Ce qu'on voit | Qui l'affiche | Fichier |
|---|---|---|---|
| 1 | Logo Lenovo | BIOS | aucun |
| 2 | Logo Arch sur fond sombre | `systemd-stub`, le début de l'UKI | `/usr/share/my-ship/splash-my-ship.bmp` |
| 3 | Le même logo, puis la pluie et le voilier | Plymouth | `/usr/share/plymouth/themes/my-ship/` |
| 4 | Les lignes `[  OK  ]` en bas | service `my-ship-logs` | `/usr/lib/my-ship/logs` |
| 5 | Le code du TPM | `systemd-cryptsetup` demande, Plymouth dessine | thème Plymouth |
| 6 | « Bienvenue à bord » | Plymouth, quand la racine est ouverte | thème Plymouth |
| 7 | Bureau niri | SDDM, connexion automatique | `/etc/sddm.conf.d/` |

L'écran de connexion n'apparaît qu'après une fermeture de session. L'extinction rejoue la scène à l'envers : la pluie remonte et le voilier s'en va.

## Les entrées de démarrage

Il n'y a ni GRUB ni systemd-boot : le BIOS lance directement une image noyau unifiée (UKI). Un UKI réunit le noyau, l'initramfs, la ligne de commande et l'image de départ dans un seul fichier signé.

| Entrée | Fichier dans `/boot/EFI/Linux` | À quoi elle sert |
|---|---|---|
| My-ship | `arch-linux-lts-myship.efi` | Tous les jours |
| My-ship (zen) | `arch-linux-zen-myship.efi` | Même thème, autre noyau |
| Arch Linux (linux-lts) | `arch-linux-lts.efi` | Sans thème, si Horizon casse |
| Arch Linux (linux-zen) | `arch-linux-zen.efi` | Sans thème, si le noyau LTS casse |
| Arch Linux (secours) | `arch-linux-lts-secours.efi` | Sans thème, avec Plymouth coupé |

Chaque preset de `/etc/mkinitcpio.d/` décrit ses variantes. Une variante « myship » a trois réglages : sa configuration (`/etc/mkinitcpio-myship.conf`), sa ligne de commande (`/etc/kernel/cmdline-myship`) et son image de départ. Les entrées normales n'utilisent aucun fichier d'Horizon.

Dans `/etc/mkinitcpio-myship.conf`, l'ordre des hooks compte : `kms` avant `plymouth` pour que l'écran soit prêt, et `plymouth` avant `sd-encrypt` pour que le code soit demandé dans le thème.

## Plymouth

Le thème utilise le module `script` de Plymouth. Une fonction, `tic()`, est appelée 50 fois par seconde et déplace les images. Rien n'est calculé en 3D : la mer est une suite de 36 images, le voilier en a 21, une par angle.

Aucune animation ne retient le démarrage : dès que le système est prêt, Plymouth s'arrête.

Les lettres des lignes `[  OK  ]` sont des images, une par caractère. Le thème n'a donc besoin d'aucune police dans l'initramfs.

Le script reçoit ses informations par `plymouth update --status` :

| Message | Effet |
|---|---|
| `log:TEXTE` | Affiche une ligne en bas |
| `systemd-cryptsetup@root...` ou `sysroot.mount` | La racine est ouverte, affiche « Bienvenue à bord » |

## Les lignes de log

Ce sont les vraies lignes du journal, pas un décor. `/usr/lib/my-ship/logs` suit `journalctl`, garde seulement les étapes de systemd (Started, Finished, Mounted, Reached target, Failed) et les envoie à Plymouth. Il tourne une première fois dans l'initramfs, grâce au hook `my-ship-logs`, puis une seconde fois après l'ouverture de la racine. Les lignes qui contiennent un UUID sont écartées.

Le journal complet reste disponible avec `journalctl -b`.

## SDDM

`zz-wayland.conf` lance SDDM sous Wayland avec KWin. Sans lui, SDDM démarre d'abord un serveur X, ce qui ajoutait 1,5 seconde avant niri.

SDDM lit les fichiers de `/etc/sddm.conf.d/` par ordre alphabétique, et le dernier gagne. Le préfixe `zz-` garantit que ces réglages passent après ceux de Plasma.

## Le verrou

C'est toujours DMS qui verrouille et qui vérifie le mot de passe. Horizon est un greffon de type `desktop`, affiché derrière le champ de DMS. Il lit seulement deux états : mot de passe refusé, session déverrouillée. Il ne voit jamais ce qui est tapé.

`verrou.py` enregistre les réglages précédents dans `~/.local/share/my-ship-verrou/avant.json`, pour pouvoir les remettre.

## La demande de mot de passe

Quand une application demande les droits administrateur, polkit s'adresse à DMS. DMS reste l'agent polkit : le greffon `myShipAuth` affiche seulement sa propre fenêtre et cache celle de DMS.

- `Gardien.qml` surveille les demandes. Il ne cache la fenêtre de DMS que si la sienne est bien chargée. Si elle est cassée, celle de DMS reste.
- `Fenetre.qml` dessine et reçoit ce qui est tapé. Le mot de passe est donné à une seule fonction, `demande.submit()`, puis effacé. Il n'est ni enregistré, ni écrit dans un journal.

Les mises à jour système lancées depuis la barre gardent la fenêtre de DMS.

## Pourquoi c'est fait comme ça

| Choix | Raison |
|---|---|
| Des entrées séparées plutôt qu'une seule | Un thème cassé ne doit jamais empêcher de démarrer |
| Pas de `plymouth quit --retain-splash` | Avec le serveur X de SDDM, l'écran restait figé alors que le système tournait |
| Même fond et même place pour les deux logos | L'UKI affiche le premier, Plymouth reprend au même endroit : on ne voit qu'un seul logo |
| Logo sans pluie au départ | Une image fixe de la pluie avant l'animation donnait l'impression d'un blocage |
| Peu de lignes de log | Le journal complet défilait trop vite pour être lu |
| Horloge et date de DMS désactivées sur le verrou | DMS les plaçait lui-même et cassait la composition, c'est la scène qui les dessine |
| Une horloge commune pour la pluie du verrou | DMS crée le greffon avec une taille de zéro : une durée calculée à ce moment laissait la pluie immobile |

## Les couleurs

| Rôle | Couleur |
|---|---|
| Fond | `#101419` |
| Vert principal | `#78dba9` |
| Vert clair, éclats | `#d5f5e4` |
| Texte | `#d3dae3` |
| Texte discret | `#8a94a3` |
| Erreur | `#f08a8a` |
| Attention | `#f1cf8a` |
