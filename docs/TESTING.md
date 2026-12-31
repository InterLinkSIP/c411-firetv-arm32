# Tests de navigation Fire TV

## R�sultats observ�s

- Mat�riel : Fire TV Stick 4K Max avec environnement Android ARM32.
- V5 : 14 tests Flutter cibl�s r�ussis, compilation release termin�e, 15 biblioth�ques ARM32 contr�l�es, crypto/link identiques � la compilation initiale, signature locale v�rifi�e.
- Les tests automatis�s couvrent notamment l'entr�e/sortie du mode �dition, le focus horizontal des cartes et actions, la sortie de grille, la s�lection au D-pad et le mode outils du lecteur. Ils ne remplacent pas les tests sur la t�l�commande physique.

## Matrice de validation sur appareil

Utiliser des donn�es fictives ou des m�dias librement licenci�s (le projet amont dispose d'un backend de test).

- [x] L'application s'ouvre sur le Fire TV ARM32.
- [x] L'�cran de connexion permet de saisir les champs.
- [x] Haut/bas et gauche/droite naviguent entre les cartes du catalogue.
- [x] Le clavier reste ferm� au focus passif ; OK permet l'�dition.
- [x] Le contour de focus est visible.
- [x] L'appairage � un serveur et la lecture ont �t� r�alis�s avant la V5.
- [x] En V5, le menu Transferts ne pi�ge plus le focus dans les lignes et Communaut� est accessible.
- [ ] Toutes les actions de la barre sup�rieure, des deux c�t�s de la recherche, sont accessibles et activables.
- [ ] Les boutons R�essayer/D�connecter des bandeaux et R�essayer de la page d'erreur sont accessibles.
- [ ] Tous les onglets Accueil (Exclusivit�s / Quoi de neuf) et leurs actions fonctionnent au D-pad.
- [ ] Haut puis bas dans une longue grille maintient des affiches enti�res visibles lorsque la hauteur disponible le permet.
- [ ] Le lecteur V5 permet d'afficher ses outils et d'atteindre chaque commande (pistes audio, sous-titres, vitesse, plein �cran).
- [ ] Lecture/pause, avance/recul, retour, reprise et fermeture du lecteur sont v�rifi�s en usage r�el avec la V5.
- [ ] Les plugins peuvent d�marrer dans un environnement ARM32 compatible et s�curis�.

## Prochaine �tape : V6 (non publi�e)

1. Corriger l'acc�s aux boutons situ�s � gauche et � droite du champ de recherche sans ouvrir son clavier au simple focus.
2. Rendre les actions des bandeaux d'erreur et des �crans d'�tat vide accessibles avec OK, quel que soit le focus courant.
3. V�rifier le lecteur V5 sur l'appareil ; corriger uniquement les r�gressions reproduites.
4. Ajouter des tests de parcours (barre sup�rieure, bandeau, sortie des listes et retour vers le rail).

## Plugins : investigation distincte

Un plugin install� et activ� depuis le marketplace est rest� � En veille � et son journal a indiqu� `did not start`. Sa contribution � l'accueil n'�tait pas visible. Le moteur `c411-pluginhost` n'a pas �t� retrouv� dans l'inventaire de l'APK de test. V�rifier l'architecture de lancement des plugins, les d�pendances et la compatibilit� ARM32 avant toute modification. Ne pas contourner les permissions, le sandboxing ou les garanties d'isolation des plugins pour les faire d�marrer.

Pour un rapport de test, fournir le mod�le, la version du syst�me, la version du port, la s�quence de touches et le r�sultat attendu/observ�. Ne jamais joindre des mots de passe, codes d'appairage, adresses personnelles, cl�s priv�es, journaux de compte ou captures non expurg�es.
