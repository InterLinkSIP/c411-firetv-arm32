# Journal de d�veloppement

## 2026-12-31 - Navigation V5

- Ajout de cibles de focus pour les s�lecteurs segment�s et contr�les d�clench�s habituellement au survol.
- Tentative de parcours spatial des boutons de la barre sup�rieure ; la validation sur Fire TV montre que les acc�s � gauche et � droite de la recherche restent incomplets.
- Sortie de la grille des transferts par la t�l�commande ; acc�s � Communaut� confirm� sur l'appareil.
- Mode de navigation des commandes du lecteur : activation des outils au D-pad et gestion des menus de pistes et de vitesse. Validation mat�rielle encore attendue.
- 14 tests cibl�s r�ussis ; compilation ARM32 et v�rification de signature r�ussies.

## Navigation V4

- Prise en charge des touches de transport et de s�lection dans le lecteur ; conserve les m�canismes de lecture et de pause existants.
- Tests associ�s au comportement de la t�l�commande vid�o.
- APK compil� et sign� localement.

## Navigation V3

- Correction du d�filement pour mieux afficher les cartes focalis�es.
- Navigation entre les zones de l'application : rail lat�ral, r�glages, barre d'�tat et s�lecteur de machine.
- Am�lioration du parcours horizontal des actions de la fiche d�taill�e.
- Suppression de l'invitation � installer une mise � jour officielle incompatible avec ce build exp�rimental (les autres avertissements sont conserv�s).
- Appairage et connexion � un serveur c411, puis lecture, confirm�s sur la Fire TV.

## Navigation V2

- Passage entre zones de focus et acc�s am�lior� au rail et � la navigation sup�rieure.
- Activation au D-pad de l'action de retour � la section dans le fil d'Ariane.
- Tests cibl�s ajout�s ; compilation r�ussie.

## Navigation V1

- Mode Fire TV explicite via `C411_FIRE_TV`.
- S�paration du focus et de l'entr�e en mode �dition : clavier virtuel sur OK et non sur simple passage dans un champ.
- Navigation horizontale des affiches et des listes ; contour visible du focus.
- Le d�placement entre affiches et le comportement du clavier ont �t� confirm�s sur l'appareil.

## Compilation initiale ARM32

- Adaptation de la liste des ABI Android et des scripts de construction Rust natifs.
- Compilation des biblioth�ques crypto et link pour `armv7-linux-androideabi`, API Android 29, avec alignement ELF 16 Kio v�rifi�.
- Premi�re compilation et installation d'un APK `armeabi-v7a`, signature locale et d�marrage confirm� sur Fire TV Stick 4K Max.
