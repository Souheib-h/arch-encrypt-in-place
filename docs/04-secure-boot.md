# 4. Secure Boot

⬜ Pas encore fait.

Chiffrer les disques ne suffit pas si quelqu'un peut remplacer mon UKI par une version modifiée qui enregistre mon PIN. Secure Boot empêche le firmware de lancer un binaire que je n'ai pas signé.

J'utiliserai `sbctl`, en gardant les clés Microsoft : certains composants du firmware en ont besoin, et Debian démarre via shim, signé par Microsoft.
