# Tests de navigation Fire TV

## Résultats observés

- Matériel : Fire TV Stick 4K Max avec environnement Android ARM32.
- V10 : 29 tests Flutter ciblés réussis, compilation release terminée, 15 bibliothèques ARM32 contrôlées, crypto/link identiques à la compilation initiale, signature locale v3 vérifiée ; APK de 169,9 Mo.
- Dernier retour sur télécommande réelle (1er janvier 2027) : aucun bug apparent en V10 après correction des régressions de navigation de la V9. Ce constat est limité à l'appareil et aux parcours testés.
- Les tests automatisés couvrent notamment l'entrée/sortie du mode édition, le focus horizontal des cartes et actions, la sortie de grille, la sélection au D-pad et le mode outils du lecteur. Ils ne remplacent pas les tests sur la télécommande physique.

## Matrice de validation sur appareil

Utiliser des données fictives ou des médias librement licenciés (le projet amont dispose d'un backend de test).

- [x] L'application s'ouvre sur le Fire TV ARM32.
- [x] L'écran de connexion permet de saisir les champs.
- [x] Haut/bas et gauche/droite naviguent entre les cartes du catalogue.
- [x] Le clavier reste fermé au focus passif ; OK permet l'édition.
- [x] Le contour de focus est visible.
- [x] L'appairage à un serveur et la lecture ont été réalisés avant la V5.
- [x] En V5, le menu Transferts ne piège plus le focus dans les lignes et Communauté est accessible.
- [x] Accueil : focus initial sur le menu ; droite rejoint la première carte Reprendre lorsque présente, sans sauter en bas.
- [x] Accès aux actions de la barre supérieure (Free, compteurs, cloche et compte) rétabli en V10.
- [x] Transferts : le panneau de droite est accessible au D-pad et peut défiler ; retour permet de quitter le panneau.
- [ ] Les boutons Réessayer/Déconnecter des bandeaux et Réessayer de la page d'erreur sont accessibles.
- [ ] Tous les onglets Accueil (Exclusivités / Quoi de neuf) et leurs actions fonctionnent au D-pad.
- [ ] Haut puis bas dans une longue grille maintient des affiches entières visibles lorsque la hauteur disponible le permet.
- [x] Lecteur : navigation entre les commandes, menu de sélection d'épisodes, focus visible et déplacement sans avance/recul involontaire.
- [x] Retour masque les commandes puis ferme le lecteur ; ouverture du lecteur et indication de chargement (V9).
- [ ] Vérifier exhaustivement les pistes audio, sous-titres, vitesse, plein écran et la lecture prolongée.
- [ ] Les plugins peuvent démarrer dans un environnement ARM32 compatible et sécurisé.

## Régression corrigée en V10

Les règles de parcours ne doivent pas dépendre de `FocusNode.debugLabel`, qui disparaît en release Flutter. Les identités de focus explicites rendent les cibles de l'accueil et de la barre supérieure accessibles même sans libellé de débogage. Les tests incluent ce cas.

La V10 sert de référence pour la prochaine étape. Conserver les tests de navigation existants.

## Plugins : investigation distincte

Un plugin installé et activé depuis le marketplace est resté « En veille » et son journal a indiqué `did not start`. Sa contribution à l'accueil n'était pas visible. Le moteur `c411-pluginhost` n'a pas été retrouvé dans l'inventaire de l'APK de test. Le code de référence embarque le moteur Rust Wasmtime dans un processus isolé et documente les chemins de distribution Windows, Linux et macOS. Android nécessite une investigation spécifique : architecture du runtime ARM32, empaquetage, résolution du chemin et confinement. Vérifier ces points avant toute modification. Ne pas contourner les permissions, le sandboxing ou les garanties d'isolation des plugins pour les faire démarrer.

Pour un rapport de test, fournir le modèle, la version du système, la version du port, la séquence de touches et le résultat attendu/observé. Ne jamais joindre des mots de passe, codes d'appairage, adresses personnelles, clés privées, journaux de compte ou captures non expurgées.
