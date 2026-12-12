# 5. TPM + PIN

Au démarrage, je tape un PIN. Le TPM libère la clé de la racine, mais seulement si le Secure Boot est dans l'état attendu. Les autres partitions s'ouvrent ensuite avec leurs keyfiles, et SDDM m'ouvre directement la session.

## Pourquoi un PIN, et pourquoi le PCR 7

Mon TPM est une puce séparée (Infineon), reliée au processeur par un bus. Sans PIN, il y a deux problèmes. Le TPM libère la clé à quiconque allume la machine : avec mon autologin, un voleur arriverait directement sur mon bureau. Et la clé passe sur ce bus, où des attaques par écoute ont déjà été démontrées sur des machines en TPM seul. Avec un PIN, le TPM ne libère rien sans lui, et il bloque les essais répétés.

Le **PCR 7** enregistre l'état du Secure Boot et les clés qui ont servi à vérifier le démarrage. Si quelqu'un désactive le Secure Boot ou change les clés, le TPM refuse de libérer la clé.

## Ce qui se passe au démarrage

```mermaid
sequenceDiagram
    participant F as Firmware
    participant I as Initramfs (dans l'UKI)
    participant T as TPM
    participant M as Moi
    F->>T: enregistre l'état du Secure Boot dans le PCR 7
    F->>I: lance l'UKI, après avoir vérifié sa signature
    I->>M: demande le PIN
    M->>I: PIN
    I->>T: PIN, et demande la clé de la racine
    alt PCR 7 attendu et PIN correct
        T->>I: clé de la racine
        I->>I: ouvre la racine, le système ouvre ensuite le reste avec les keyfiles
    else PCR 7 différent ou PIN faux
        T-->>I: refus, un PIN faux compte comme un essai raté
        I->>M: demande la passphrase longue
    end
```

## Prérequis

```bash
systemd-analyze has-tpm2
sudo systemd-cryptenroll --tpm2-device=list
sudo pacman -S --needed tpm2-tss
```

`tpm2-tss` est nécessaire pour que l'initramfs puisse parler au TPM.

## La clé de récupération

Avant le TPM, une clé de récupération, en plus de ma passphrase longue :

```bash
sudo systemd-cryptenroll --recovery-key $ROOT
sudo cryptsetup open --test-passphrase --key-slot 2 $ROOT
```

Elle est rangée dans mon gestionnaire de mots de passe, jamais en photo. Pour la même raison, j'ai fermé le log `script` avant de la générer : elle y aurait été enregistrée en clair.

## Enrôler le TPM avec un PIN

```bash
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes $ROOT
```

Puis j'indique à l'initramfs d'utiliser le TPM, dans `/etc/kernel/cmdline` :

```text
rd.luks.options=discard,tpm2-device=auto
```

```bash
sudo mkinitcpio -P
```

Le hook `sbctl` re-signe les UKI tout seul après la régénération.

Au démarrage, l'invite demande maintenant le PIN :

![Invite du PIN au démarrage](img/05-invite-pin.jpg)

## Le ménage

Une fois le PIN validé au démarrage, je supprime la passphrase temporaire :

```bash
sudo cryptsetup luksRemoveKey $ROOT
```

| Slot | Rôle |
|---|---|
| 1 | Passphrase longue, en secours |
| 2 | Clé de récupération, en secours |
| 3 | TPM + PIN, au quotidien |

## Autologin

Le PIN protège déjà la machine éteinte. Un deuxième mot de passe à l'ouverture de session n'apporte pas grand-chose de plus, donc SDDM ouvre directement la session :

```bash
printf '[Autologin]\nUser=darkvador\nSession=niri.desktop\nRelogin=false\n' | sudo tee /etc/sddm.conf.d/zz-autologin.conf
```

**Ce qui a mal tourné :** la première fois, le fichier s'appelait `autologin.conf`, et rien ne se passait. SDDM lit `/etc/sddm.conf.d/` dans l'ordre alphabétique, et le dernier fichier lu l'emporte. Un reste de mon ancienne configuration HyDE, `the_hyde_project.conf`, passait après le mien avec un `User=` vide. Je l'ai supprimé, et j'ai préfixé mon fichier par `zz-` pour qu'il soit toujours lu en dernier.

En contrepartie, le verrouillage de l'écran devient la seule protection quand la machine est allumée : il doit se déclencher à la fermeture du capot et après quelques minutes d'inactivité.

![Démarrage : PIN, puis bureau directement](img/05-demarrage-pin-bureau.gif)

## Quand le TPM refuse

Une mise à jour du BIOS ou de la liste de révocation Secure Boot change le PCR 7. Le TPM refuse alors de libérer la clé, et je démarre avec la passphrase longue. Ensuite, je réenrôle le TPM :

```bash
sudo systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes $ROOT
```

## Verrouiller à la fermeture du capot

Avec l'autologin, le verrouillage de l'écran ne se déclenchait pas à la fermeture du capot. J'ai ajouté un événement dans la configuration de niri :

```kdl
switch-events {
    lid-close { spawn "dms" "ipc" "call" "lock" "lock"; }
}
```

Dans les logs, la session se verrouille 0,1 seconde après la fermeture du capot :

```text
laptop lid closed
locking session
```

Dans les réglages de DMS, j'ai aussi activé « Lock before suspend » et un verrouillage après quelques minutes d'inactivité.
