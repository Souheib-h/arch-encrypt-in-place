# 2. Chiffrer la racine

🔄 Préparation faite, chiffrement pas encore fait.

La racine est la partie délicate : on ne peut pas chiffrer un système en train de tourner dessus. Il faut démarrer sur autre chose. Je vais utiliser ma clé USB d'administration (un Arch installé sur une clé Ventoy), plus pratique qu'une ISO : navigateur, tmux, mes alias.

## Ce que j'ai préparé avant

**Mes UKI étaient déjà en place.** Le firmware lançait directement `arch-linux-zen.efi` et `arch-linux-lts.efi`. Rien à changer côté EFI : il suffit de les régénérer avec la nouvelle ligne de démarrage.

**L'initramfs devait passer à systemd.** Mes hooks utilisaient l'ancien initramfs (busybox). Le déverrouillage par TPM a besoin de celui de systemd :

    HOOKS=(base systemd autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt filesystems fsck)

C'était le changement le plus risqué, alors je l'ai testé **seul**, avant tout chiffrement. D'abord seulement le noyau zen (lts gardé intact en secours), puis lts. Les deux ont démarré. Si le boot casse pendant le chiffrement, ce ne sera pas à cause des hooks.

**Arch utilisait le swap de Debian, en clair.** Il n'était même pas dans mon fstab : systemd l'activait tout seul parce que la partition a le type GPT « swap ». Une option sur la ligne de démarrage l'en empêche :

    systemd.gpt_auto=0

**LUKS a besoin de place pour son en-tête.** Btrfs se réduit à chaud :

    sudo btrfs filesystem resize -64M /

## Le chiffrement

⬜ Pas encore fait.

