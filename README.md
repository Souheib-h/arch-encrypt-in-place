# Chiffrer mon Arch sans réinstaller

Mon portable (ThinkPad E14 Gen 5) tourne sous Arch depuis des mois : deux disques NVMe, une trentaine de VMs pour mes labs, un dual-boot Debian. Rien n'était chiffré. Si on me le volait, n'importe qui pouvait lire mes disques depuis une clé USB.

Réinstaller voulait dire tout reconfigurer, et je n'en avais aucune envie. Alors j'ai chiffré le système existant, sur place, partition par partition. Ce dépôt est mon journal de bord : ce que j'ai fait, dans l'ordre, avec les erreurs.

> **Avertissement.** Ce n'est pas un tutoriel. Chiffrer sur place réécrit chaque bloc d'une partition : sans sauvegarde vérifiée, une coupure ou une erreur de partition détruit les données. Adaptez les commandes à votre matériel, et lisez la doc officielle avant de les lancer.

## Le résultat

J'allume, je tape un PIN court, et j'arrive sur mon bureau. Le TPM libère la clé de la racine, et les autres partitions s'ouvrent toutes seules. Si le TPM refuse (mise à jour du BIOS, disque dans une autre machine), une passphrase prend le relais.

[![Démarrage réel : PIN, puis le bureau](docs/img/05-demarrage-pin-bureau.gif)](docs/img/06-demarrage-pin.mp4)

*Démarrage réel. Clique sur l'animation pour la vidéo en HD.*

| Partie | Chiffrement | Au quotidien | En secours |
|---|---|---|---|
| Racine Arch (btrfs) | LUKS2 | TPM2 + PIN | Passphrase + clé de récupération |
| Racine Debian (ext4) | LUKS2 | TPM2 + PIN | Passphrase + clé de récupération |
| VMs, vidéos, Timeshift, ISO | LUKS2 | Keyfile sur la racine | Passphrase commune |
| Démarrage | UKI signée, Secure Boot | Automatique | Clé USB d'administration |

Ce qui reste en clair, exprès : le dépôt Borg (Borg chiffre déjà), la partition EFI (le firmware doit la lire, et Secure Boot vérifie la signature de ce qui s'y trouve), et une partition du HDD pour des fichiers sans rien de personnel (cours, installeurs).

## Comment ça marche, du bouton au bureau

```mermaid
flowchart TD
    A(["J'appuie sur le bouton"]) --> B{"Secure Boot :<br/>l'UKI est-elle signée<br/>par ma clé ?"}
    B -- non --> X["Refusée :<br/>Secure Boot Violation"]
    B -- oui --> C["UKI Arch par défaut,<br/>ou Debian avec F12"]
    C --> D["L'initramfs systemd<br/>me demande le PIN"]
    D --> E{"PCR 7 inchangé<br/>et PIN correct ?"}
    E -- oui --> F["Le TPM libère la clé :<br/>la racine s'ouvre"]
    E -- non --> G["Passphrase longue<br/>ou clé de récupération"]
    G --> F
    F --> H["crypttab : les keyfiles de la racine<br/>ouvrent les autres partitions"]
    H --> I{"Quel système ?"}
    I -- Arch --> J["SDDM ouvre ma session niri<br/>verrouillage au capot et à l'inactivité"]
    I -- Debian --> K["Hôte KVM :<br/>VMs et ISO montées"]
```

Le **PCR 7** est l'empreinte de l'état du Secure Boot. Si quelqu'un désactive le Secure Boot, change les clés ou démarre autre chose, l'empreinte change et le TPM ne lâche rien, même avec le bon PIN. Il reste alors la passphrase, que lui ne connaît pas.

## Qui ouvre quoi

```mermaid
flowchart TD
    P1["PIN + TPM"] --> RA[("Racine Arch")]
    L1["Passphrase longue"] -.-> RA
    R1["Clé de récupération"] -.-> RA
    P2["PIN + TPM"] --> RD[("Racine Debian")]
    L2["Passphrase Debian"] -.-> RD
    R2["Clé de récupération Debian"] -.-> RD
    RA -- "keyfiles : les quatre" --> S["Partitions secondaires<br/>VMs, vidéos, Timeshift, ISO"]
    RD -- "keyfiles : VMs, ISO, Timeshift" --> S
    C["Passphrase commune"] -.-> S
```

Trait plein : ce qui sert tous les jours. Pointillé : les secours.

Une fois une racine ouverte, ses keyfiles ouvrent le reste. Les secrets sont dans mon gestionnaire de mots de passe, les sauvegardes d'en-têtes LUKS sur un autre disque que le leur.

## Les étapes

1. [Tout sauvegarder](docs/01-backup.md)
2. [Chiffrer la racine](docs/02-luks-root.md)
3. [Chiffrer les autres partitions](docs/03-secondary-disks.md)
4. [Secure Boot](docs/04-secure-boot.md)
5. [TPM + PIN](docs/05-tpm.md)
6. [Chiffrer Debian](docs/06-debian.md)

Et si quelque chose casse : [En cas de problème](docs/recovery.md).

## Combien de temps ça a pris

Le chiffrement sur place lit et réécrit toute la partition. La durée dépend surtout du SSD, pas de la taille des données :

| Partition | Taille | Durée |
|---|---|---|
| Racine Arch | 150 GiB | 62 min |
| VMs | 600 Go | 3 h 29 |
| Vidéos | 274 GiB | 25 min |
| Timeshift | 114 GiB | 12 min |
| ISO | 99 GiB | 26 min |
| Racine Debian | 48 GiB | 8 min |

Les VMs ont été les plus lentes : leur NVMe s'effondre une fois son cache rapide plein. La racine, elle, a souffert d'un contrôleur monté à 83 °C.

## Ce que ça protège, et ce que ça ne protège pas

Ça protège contre le vol ou la perte de la machine éteinte, et contre quelqu'un qui modifierait la chaîne de démarrage pour récupérer mon PIN.

Ça ne protège pas une machine volée allumée ou en veille : la clé est alors en mémoire. D'où le verrouillage à la fermeture du capot.

## Ce que ce dépôt ne contient pas

Aucune passphrase, aucun keyfile, aucune clé de récupération, aucune sauvegarde d'en-tête LUKS, aucune clé privée Secure Boot. Les UUID et numéros de série sont remplacés par des étiquettes comme `<PARTUUID-racine>`.

## Matériel et versions

| | |
|---|---|
| Machine | ThinkPad E14 Gen 5, deux NVMe, TPM 2.0 Infineon séparé |
| Arch | Noyaux zen et lts, mkinitcpio, sbctl, systemd 262 |
| Debian | Debian 13, dracut, ukify, systemd 257 |

## Références

- [Arch Wiki : dm-crypt/Device encryption](https://wiki.archlinux.org/title/Dm-crypt/Device_encryption) (surtout « Encrypt an existing unencrypted file system »)
- [Arch Wiki : Unified kernel image](https://wiki.archlinux.org/title/Unified_kernel_image)
- [Arch Wiki : Secure Boot](https://wiki.archlinux.org/title/Unified_Extensible_Firmware_Interface/Secure_Boot)
- [Arch Wiki : Trusted Platform Module](https://wiki.archlinux.org/title/Trusted_Platform_Module)
- [systemd-cryptenroll(1)](https://www.freedesktop.org/software/systemd/man/latest/systemd-cryptenroll.html)

## Licence

Documentation sous licence [CC BY 4.0](LICENSE) : réutilisation libre, en citant la source.
