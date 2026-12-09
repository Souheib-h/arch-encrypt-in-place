# Sauvegarde

HDD externe Toshiba 2 To (MQ04UBD200) en USB. C'est un disque SMR, donc les grosses écritures continues finissent par ralentir fortement.

## État du disque

Le disque ne se détectait plus. C'était le câble.

SMART :

- 0 secteur réalloué, 0 en attente, 0 non corrigible
- 189 erreurs `UDMA_CRC_Error_Count`, toutes de type `ICRC, ABRT` : des erreurs de transmission, pas de surface. Causées par l'ancien câble.
- Après le repartitionnement avec le nouveau câble : toujours 189. Le câble est bon.

Le test long SMART s'arrête tout seul derrière le boîtier USB (`Aborted by host`). Je m'en passe : la copie suivie d'un `btrfs scrub` relira de toute façon les données.

## Repartitionnement

Avant : `TOUT` (983 GiB, 175 GiB utilisés) et `PRO` (879 GiB, vide).

![État initial](img/01-sda-avant.png)

Suppression de `PRO`, réduction de `TOUT` à 578 GiB avec GParted.

![Opérations](img/01-sda-operations.png)

![Réduction terminée](img/01-sda-shrink-ok.png)

`e2fsck` a juste recréé `lost+found`, rien d'autre. J'ai fermé GParted sans sauvegarder le log, donc j'ai reconstruit l'état après coup :

    sudo parted /dev/sda unit GiB print
    sudo e2fsck -fn /dev/sda1

Résultat : 5 passes sans erreur. Il reste ~1 285 GiB libres pour la sauvegarde.

## Étapes

## Notes