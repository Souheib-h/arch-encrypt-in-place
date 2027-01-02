# Modifier Horizon

Le principe : modifier les sources, générer dans `/tmp`, regarder, puis installer. Rien ne touche le système avant l'étape 4.

## 1. Préparer

```bash
sudo pacman -S --needed python-pillow python-cairo noto-fonts-cjk ttf-dejavu
cd ~/system-scripts/horizon/sources
```

## 2. Changer ce qu'on veut

| Ce que je veux changer | Fichier | Où |
|---|---|---|
| Les mots du démarrage, leur taille, leur couleur | `sources/generer.py` | `MOTS` |
| Le vert, le rouge, le gris | `sources/generer.py` | `VERT`, `ROUGE`, `GRIS`… |
| Les caractères de la pluie | `sources/generer.py` | `SIGNES_PLUIE` |
| La disposition de la pluie | `sources/generer.py` | `GRAINE`, n'importe quel nombre |
| La vitesse et le nombre de colonnes | `sources/generer.py` | `dessiner_pluie`, `"v"` en pixels par seconde |
| La force des vagues | `sources/generer.py` | `AMPLITUDE_MER`, `AMPLITUDE_HOULE` |
| La forme du voilier | `sources/generer.py` | `dessiner_bateau` |
| La durée de l'arrivée du voilier | `sources/modele.script` | `TRAJET`, 50 = une seconde |
| La durée du logo Arch | `sources/modele.script` | `LOG_FIN` (50 = une seconde), et le `22` de `avancer_logo`, à garder 26 en dessous |
| Le nombre de lignes de log | `sources/modele.script` | `NL`, et une valeur `LL[...]` par ligne |
| Quelles lignes de log s'affichent, et leur rythme | `/usr/lib/my-ship/logs` | `garder`, et les deux `sleep` |
| Les mots de l'écran de connexion | `/usr/share/sddm/themes/my-ship/Main.qml` | les lignes `text:` |
| L'écran de verrouillage | `~/.config/dms/plugins/myShipHorizon/Scene.qml` | |
| La demande de mot de passe | `~/.config/dms/plugins/myShipAuth/Fenetre.qml` | |

Deux pièges :

- Si l'amplitude des vagues change, mettre les mêmes valeurs dans `avancer_mer` (`modele.script`) : le voilier calcule sa hauteur avec la même formule.
- La couleur du fond est écrite à plusieurs endroits : `FOND` dans `generer.py`, les deux premières couleurs de `modele.script` (de 0 à 1 : diviser par 255), et `#101419` dans les deux fichiers `.qml`.

## 3. Générer et regarder

```bash
python3 generer.py /tmp/horizon
./essai-fenetre.sh demarrage /tmp/horizon/plymouth
./essai-fenetre.sh phrase /tmp/horizon/plymouth
./essai-fenetre.sh extinction /tmp/horizon/plymouth
```

Taper n'importe quoi dans la fenêtre, jamais un vrai code. La première validation est refusée exprès, pour voir l'écran d'erreur.

L'écran de connexion se teste aussi dans une fenêtre :

```bash
cp -r /usr/share/sddm/themes/my-ship /tmp/connexion
cp -r /tmp/horizon/connexion/. /tmp/connexion/
sddm-greeter-qt6 --test-mode --theme /tmp/connexion
```

## 4. Installer

Le démarrage :

```bash
sudo cp -r /tmp/horizon/plymouth/. /usr/share/plymouth/themes/my-ship/
sudo cp /tmp/horizon/splash-my-ship.bmp /usr/share/my-ship/
sudo mkinitcpio -P
sudo sbctl verify
```

`mkinitcpio -P` est obligatoire : le thème est copié dans l'UKI, changer les fichiers ne suffit pas. Même chose après une modification de `/usr/lib/my-ship/logs`.

L'écran de connexion, effet immédiat :

```bash
sudo cp -r /tmp/horizon/connexion/. /usr/share/sddm/themes/my-ship/
```

L'écran de verrouillage :

```bash
cp -r /tmp/horizon/verrou/. ~/.config/dms/plugins/myShipHorizon/
dms restart
```

La demande de mot de passe :

```bash
cp -r /tmp/horizon/motdepasse/. ~/.config/dms/plugins/myShipAuth/
dms restart
```

## 5. Garder

```bash
bash ~/system-scripts/horizon/ranger.sh
cd ~ && dot add system-scripts/horizon && dot commit -m "Horizon : ce qui change" && dot push
```

## Le bandeau de fastfetch

Ses réglages sont en haut de `sources/bandeau.py` : vitesse, vagues, disposition de la pluie. Le contenu des lignes est dans `~/.config/fastfetch/config.jsonc`, leur répartition en colonnes dans `DISPOSITIONS`, en haut de `~/.local/bin/fastfetch`.

```bash
python3 ~/system-scripts/horizon/sources/bandeau.py /tmp/bandeau
```

Le script affiche ensuite les commandes pour regarder le résultat et l'installer. Il part des images du thème de démarrage : après un changement de couleur ou de voilier, le relancer.

## Revenir à la version du dépôt

```bash
cd ~ && dot checkout HEAD -- system-scripts/horizon
sudo cp -r --no-preserve=ownership ~/system-scripts/horizon/systeme/usr/. /usr/
sudo mkinitcpio -P
```

## Un autre écran

Changer `LARGEUR` et `HAUTEUR` dans `generer.py` ne suffit pas. L'animation est pensée pour 1920 de large et s'adapte en étirant la mer, mais les textes et le voilier gardent leur taille. Pour un écran proche, comme 1920 par 1080, changer `HAUTEUR`, générer, et vérifier surtout que le logo du départ ne saute pas. Pour un écran 4K, il faut aussi agrandir les tailles dans `MOTS`, les signes et le voilier. Je ne l'ai jamais essayé.
