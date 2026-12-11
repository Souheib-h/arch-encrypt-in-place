# 5. TPM + PIN

⬜ Pas encore fait.

Le TPM garde la clé de la racine et ne la libère que si la chaîne de démarrage n'a pas été modifiée (PCR 7, l'état de Secure Boot). Le PIN est indispensable : sans lui, la machine se déverrouillerait toute seule pour n'importe qui.

Mon TPM est une puce Infineon séparée du processeur. Le PIN compte encore plus dans ce cas : sans lui, la clé circulerait sur un bus qu'on peut écouter physiquement.

J'utiliserai `systemd-cryptenroll`.
