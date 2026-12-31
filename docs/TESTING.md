# Tests de navigation Fire TV

## Résultats observés

- Matériel : Fire TV Stick 4K Max avec environnement Android ARM32.
- V5 : 14 tests Flutter ciblés réussis, compilation release terminée, 15 bibliothèques ARM32 contrôlées, crypto/link identiques à la compilation initiale, signature locale vérifiée.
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
- [ ] Toutes les actions de la barre supérieure, des deux côtés de la recherche, sont accessibles et activables.
- [ ] Les boutons Réessayer/Déconnecter des bandeaux et Réessayer de la page d'erreur sont accessibles.
- [ ] Tous les onglets Accueil (Exclusivités / Quoi de neuf) et leurs actions fonctionnent au D-pad.
- [ ] Haut puis bas dans une longue grille maintient des affiches entières visibles lorsque la hauteur disponible le permet.
- [ ] Le lecteur V5 permet d'afficher ses outils et d'atteindre chaque commande (pistes audio, sous-titres, vitesse, plein écran).
- [ ] Lecture/pause, avance/recul, retour, reprise et fermeture du lecteur sont vérifiés en usage réel avec la V5.
- [ ] Les plugins peuvent démarrer dans un environnement ARM32 compatible et sécurisé.

## Prochaine étape : V6 (non publiée)

1. Corriger l'accès aux boutons situés à gauche et à droite du champ de recherche sans ouvrir son clavier au simple focus.
2. Rendre les actions des bandeaux d'erreur et des écrans d'état vide accessibles avec OK, quel que soit le focus courant.
3. Vérifier le lecteur V5 sur l'appareil ; corriger uniquement les régressions reproduites.
4. Ajouter des tests de parcours (barre supérieure, bandeau, sortie des listes et retour vers le rail).

## Plugins : investigation distincte

Un plugin installé et activé depuis le marketplace est resté « En veille » et son journal a indiqué `did not start`. Sa contribution à l'accueil n'était pas visible. Le moteur `c411-pluginhost` n'a pas été retrouvé dans l'inventaire de l'APK de test. Vérifier l'architecture de lancement des plugins, les dépendances et la compatibilité ARM32 avant toute modification. Ne pas contourner les permissions, le sandboxing ou les garanties d'isolation des plugins pour les faire démarrer.

Pour un rapport de test, fournir le modèle, la version du système, la version du port, la séquence de touches et le résultat attendu/observé. Ne jamais joindre des mots de passe, codes d'appairage, adresses personnelles, clés privées, journaux de compte ou captures non expurgées.
