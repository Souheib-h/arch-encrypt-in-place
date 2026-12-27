#!/usr/bin/env bash
# Rend rapide l'ouverture des disques secondaires par fichier de clé.
#
# Usage : sudo bash alleger-cles.sh NOM...
# Exemple : sudo bash alleger-cles.sh tout iso-storage system-backup vm-storage
#
# NOM est le nom du disque dans /etc/crypttab. Le disque doit être ouvert, et sa
# clé se trouver dans /etc/cryptsetup-keys.d/NOM.key.
#
# Pour chaque disque : sauvegarde de l'en-tête, conversion du seul emplacement
# utilisé par le fichier de clé, contrôle. L'emplacement 0, celui de la phrase,
# n'est jamais modifié. Peut être relancé sans risque.
set -euo pipefail
export LC_ALL=C
[ $# -gt 0 ] || { sed -n '2,13s/^# \{0,1\}//p' "$0"; exit 1; }
[ "$(id -u)" = 0 ] || { echo "À lancer avec sudo."; exit 1; }
sauvegardes=${SAUVEGARDES:-/root/entetes-luks-avant-$(date +%F)}
cles=${CLES:-/etc/cryptsetup-keys.d}
install -d -m 700 "$sauvegardes"

emplacement() {   # numéro de l'emplacement ouvert par la clé $1 sur le disque $2
  cryptsetup open --test-passphrase -v --key-file "$1" "$2" </dev/null | sed -n 's/^Key slot \([0-9]*\) unlocked.*/\1/p'
}

for nom in "$@"; do
  cle=$cles/$nom.key
  disque=$(cryptsetup status "$nom" | awk '/device:/{print $2}')
  [ -b "$disque" ] || { echo "$nom : disque fermé ou introuvable, arrêt."; exit 1; }
  # 1000 itérations ne suffisent que pour une vraie clé aléatoire, jamais pour une phrase.
  [ "$(stat -c %s "$cle")" -ge 64 ] && [ "$(gzip -c "$cle" | wc -c)" -ge "$(stat -c %s "$cle")" ] ||
    { echo "$nom : la clé ne semble pas aléatoire, arrêt."; exit 1; }
  numero=$(emplacement "$cle" "$disque")
  [ -n "$numero" ] && [ "$numero" != 0 ] || { echo "$nom : emplacement inattendu ($numero), arrêt."; exit 1; }
  [ -e "$sauvegardes/$nom.img" ] || cryptsetup luksHeaderBackup "$disque" --header-backup-file "$sauvegardes/$nom.img"
  cryptsetup luksConvertKey -q --key-slot "$numero" --key-file "$cle" \
    --pbkdf pbkdf2 --pbkdf-force-iterations 1000 "$disque" </dev/null
  cryptsetup config --key-slot "$numero" --priority prefer "$disque"
  debut=$(date +%s%N); controle=$(emplacement "$cle" "$disque"); duree=$(( ($(date +%s%N) - debut) / 1000000 ))
  [ "$controle" = "$numero" ] || { echo "$nom : ÉCHEC après conversion. Ne pas redémarrer, restaurer l'en-tête."; exit 1; }
  echo "$nom : emplacement $numero, ouverture en $duree ms"
done
