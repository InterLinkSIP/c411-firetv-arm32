# Journal de développement

## 2026-12-31 — Navigation V5

- Ajout de cibles de focus pour les sélecteurs segmentés et contrôles déclenchés habituellement au survol.
- Tentative de parcours spatial des boutons de la barre supérieure ; la validation sur Fire TV montre que les accès à gauche et à droite de la recherche restent incomplets.
- Sortie de la grille des transferts par la télécommande ; accès à Communauté confirmé sur l'appareil.
- Mode de navigation des commandes du lecteur : activation des outils au D-pad et gestion des menus de pistes et de vitesse. Validation matérielle encore attendue.
- 14 tests ciblés réussis ; compilation ARM32 et vérification de signature réussies.

## Navigation V4

- Prise en charge des touches de transport et de sélection dans le lecteur ; conserve les mécanismes de lecture et de pause existants.
- Tests associés au comportement de la télécommande vidéo.
- APK compilé et signé localement.

## Navigation V3

- Correction du défilement pour mieux afficher les cartes focalisées.
- Navigation entre les zones de l'application : rail latéral, réglages, barre d'état et sélecteur de machine.
- Amélioration du parcours horizontal des actions de la fiche détaillée.
- Suppression de l'invitation à installer une mise à jour officielle incompatible avec ce build expérimental (les autres avertissements sont conservés).
- Appairage et connexion à un serveur c411, puis lecture, confirmés sur la Fire TV.

## Navigation V2

- Passage entre zones de focus et accès amélioré au rail et à la navigation supérieure.
- Activation au D-pad de l'action de retour à la section dans le fil d'Ariane.
- Tests ciblés ajoutés ; compilation réussie.

## Navigation V1

- Mode Fire TV explicite via `C411_FIRE_TV`.
- Séparation du focus et de l'entrée en mode édition : clavier virtuel sur OK et non sur simple passage dans un champ.
- Navigation horizontale des affiches et des listes ; contour visible du focus.
- Le déplacement entre affiches et le comportement du clavier ont été confirmés sur l'appareil.

## Compilation initiale ARM32

- Adaptation de la liste des ABI Android et des scripts de construction Rust natifs.
- Compilation des bibliothèques crypto et link pour `armv7-linux-androideabi`, API Android 29, avec alignement ELF 16 Kio vérifié.
- Première compilation et installation d'un APK `armeabi-v7a`, signature locale et démarrage confirmé sur Fire TV Stick 4K Max.
