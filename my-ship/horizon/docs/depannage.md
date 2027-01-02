# Réparer, mettre à jour, retirer

## La machine ne démarre plus comme d'habitude

Dans cet ordre :

1. Attendre une minute, puis essayer Échap : Plymouth montre le texte.
2. Redémarrer, appuyer sur F12, choisir **Arch Linux (linux-lts)**. Cette entrée n'utilise rien d'Horizon.
3. Si elle échoue aussi, choisir **Arch Linux (linux-zen)** : l'autre noyau.
4. Si le code du TPM est refusé, taper la phrase de secours LUKS.
5. En dernier recours, une clé USB d'Arch. La marche à suivre est dans `arch-encrypt-in-place`.

## Symptômes

| Symptôme | Cause probable | Que faire |
|---|---|---|
| Écran figé au démarrage | Thème ou affichage | F12, entrée normale, puis `journalctl -b -1 -u 'plymouth*' -u sddm` |
| « Phrase de secours » à la place du code | L'état de Secure Boot a changé, souvent après une mise à jour du BIOS ou de `dbx` | Taper la phrase LUKS, puis réenregistrer le TPM (`arch-encrypt-in-place`) |
| Clavier muet au moment du code | Problème connu du clavier interne | Brancher un clavier USB |
| L'ancien thème s'affiche encore | L'UKI n'a pas été reconstruit | `sudo mkinitcpio -P` |
| Pas de lignes de log | Service arrêté ou absent de l'UKI | `systemctl status my-ship-logs`, puis `sudo mkinitcpio -P` |
| « Secure Boot violation » | UKI non signé | F12, une autre entrée, puis `sudo sbctl verify` et `sudo sbctl sign -s FICHIER` |
| Entrée « My-ship » disparue du menu | Le BIOS a effacé ses entrées | [README](../README.md), étape 4 |
| Écran de connexion bloqué | Thème SDDM ou KWin | Voir plus bas |
| Verrou sans champ de mot de passe | Greffon ou mise à jour de DMS | Voir plus bas |
| Pluie immobile sur le verrou | DMS n'a pas rechargé le greffon | `dms restart` |

### Demande de mot de passe bloquée

Échap annule toujours. Si rien ne répond, `Ctrl+Alt+F3`, se connecter, puis :

```bash
mv ~/.config/dms/plugins/myShipAuth ~/myShipAuth.casse
systemctl reboot
```

La fenêtre de DMS revient. `sudo` dans un terminal ne dépend pas de ce greffon.

### Compte bloqué

« Compte bloqué, encore N minutes » : trois échecs de mot de passe. `sudo` et le verrou refusent aussi le bon mot de passe pendant ce temps.

```bash
faillock --user "$USER"            # quand, et par quel programme
faillock --user "$USER" --reset    # débloquer, sans sudo
```

`motdepasse/annulation.sh` crée `/etc/pam.d/polkit-1`, une copie des règles de `system-auth`. Si une mise à jour change `system-auth`, relancer `sudo bash ~/system-scripts/horizon/motdepasse/annulation.sh installer`. En cas de doute, le retirer : `sudo rm /etc/pam.d/polkit-1`.

### Écran de connexion bloqué

`Ctrl+Alt+F3`, se connecter, puis retirer d'abord le thème, ensuite seulement Wayland :

```bash
sudo mv /etc/sddm.conf.d/zz-theme-my-ship.conf /root/
sudo systemctl restart sddm
```

Si ça ne suffit pas :

```bash
sudo mv /etc/sddm.conf.d/zz-wayland.conf /root/
sudo systemctl restart sddm
```

Redémarrer SDDM ferme la session graphique en cours.

### Verrou bloqué

`Ctrl+Alt+F3`, se connecter, puis :

```bash
python3 ~/system-scripts/horizon/verrou/verrou.py retirer
systemctl reboot
```

## Après une mise à jour

`sudo pacman -Syu` reconstruit et signe les UKI tout seul. Avant de redémarrer, je vérifie :

```bash
sudo sbctl verify
df -h /boot
```

| Ce qui a été mis à jour | Risque | Quoi faire |
|---|---|---|
| Noyau, systemd, Plymouth | Faible | Vérifier les signatures |
| BIOS ou `dbx` (fwupd) | Le TPM refuse son code | Avoir la phrase LUKS prête, puis réenregistrer le TPM |
| DMS | Le verrou ou la demande de mot de passe peut changer | Essayer `Mod+L` et `pkexec true` tout de suite, session encore ouverte |
| SDDM ou KWin | La connexion peut changer | Fermer la session une fois pour regarder |
| `/etc/mkinitcpio.conf.pacnew` | Les hooks normaux ont changé | Reporter le changement dans `mkinitcpio-myship.conf` et `mkinitcpio-secours.conf` |

Une nouvelle option ajoutée dans `/etc/kernel/cmdline` ne concerne que les entrées normales. La reporter dans `cmdline-myship` et `cmdline-secours`, puis relancer `sudo mkinitcpio -P`.

## Tout retirer

Le verrou :

```bash
python3 ~/system-scripts/horizon/verrou/verrou.py retirer && dms restart
```

La demande de mot de passe :

```bash
dms ipc call plugins disable myShipAuth
```

La connexion :

```bash
sudo rm /etc/sddm.conf.d/zz-theme-my-ship.conf /etc/sddm.conf.d/zz-wayland.conf
```

Le démarrage : passer d'abord sur une entrée normale et **vérifier qu'elle démarre**. Ensuite :

1. Dans les deux presets, enlever `'myship'` de la ligne `PRESETS=`.
2. Supprimer les entrées, avec les numéros donnés par `efibootmgr` :

```bash
sudo efibootmgr --delete-bootnum --bootnum 0006
sudo efibootmgr --delete-bootnum --bootnum 0005
sudo systemctl disable my-ship-logs.service
sudo rm /boot/EFI/Linux/arch-linux-lts-myship.efi /boot/EFI/Linux/arch-linux-zen-myship.efi
sudo mkinitcpio -P
```

Si `sbctl verify` réclame encore les fichiers supprimés : `sudo sbctl remove-file CHEMIN`.
