# C411 Fire TV ARM32 - port exp�rimental

Adaptation **non officielle** de l'application [c411](https://c411.org/app) pour les appareils Amazon Fire TV utilisant un environnement Android 32 bits (`armeabi-v7a`). Ce d�p�t ne remplace pas le projet d'origine ([c411-app](https://git.c411.org/c411/c411-app)) et n'est pas affili� � ses mainteneurs.

Le travail porte sur la compilation native ARM32 et l'accessibilit� de l'interface Flutter � la t�l�commande (D-pad, s�lection, retour, lecteur). La base utilis�e est **c411-app beta v0.36.0**. Derni�re version exp�rimentale construite : **navigation V5**, le 31 d�cembre 2026.

## �tat du port

| Fonction | �tat |
|---|---|
| Compilation Android `armeabi-v7a` et d�marrage sur Fire TV Stick 4K Max | Valid�s |
| Connexion � l'application | Valid�e |
| Navigation horizontale et verticale entre les affiches | Valid�e |
| Saisie : clavier uniquement apr�s s�lection par OK | Valid�e sur l'appareil |
| Appairage et connexion � un serveur c411 | Valid�s |
| Lecture via un serveur appair� | Valid�e avant la V5 |
| Menu Transferts : sortie de la grille | Valid�e en V5 |
| Menu Communaut� | Valid� en V5 |
| Boutons autour de la recherche et actions des bandeaux d'erreur | � corriger |
| Contr�les avanc�s du lecteur V5 | Tests automatis�s r�ussis, validation Fire TV en attente |
| Plugins | Non valid�s : le d�marrage du plugin test� �choue |

Les 14 tests cibl�s de la V5 ont r�ussi dans la VM de d�veloppement. L'APK de test (171 Mo) contenait 15 biblioth�ques ARM32 ; les biblioth�ques crypto et link ont �t� v�rifi�es inchang�es lors des recompilations de l'interface. La signature locale v3 a �t� v�rifi�e. Ces r�sultats ne constituent pas une certification g�n�rale ni une compatibilit� garantie avec tous les mod�les Fire TV.

## Contenu

- [`scripts/`](scripts/) : script de compilation et cinq correctifs incr�mentaux, avec tests Flutter int�gr�s.
- [`docs/BUILD.md`](docs/BUILD.md) : environnement et proc�dure de reproduction exp�rimentale.
- [`docs/TESTING.md`](docs/TESTING.md) : v�rifications � reproduire sur une t�l�commande r�elle, �tat des r�gressions et suite du travail.
- [`CHANGELOG.md`](CHANGELOG.md) : progression de la compilation initiale � la V5.

Les scripts sont destin�s � une archive source pr�cise, pas � une version quelconque de c411. Ils refusent une archive dont l'empreinte est diff�rente et appliquent des transformations ancr�es dans le code de cette version. Les modifications restent � adapter aux versions ult�rieures.

## D�veloppement

Le projet historique a �t� compil� sous Debian x86_64 dans une VM. Aucun APK, archive source compl�te, certificat priv�, compte, jeton d'appairage ou configuration personnelle n'est distribu� ici. L'installation et la signature �ventuelles sont locales, avec votre propre cl�. Lisez la proc�dure et les limites dans [BUILD](docs/BUILD.md) avant de lancer un script. Le d�p�t ne fournit ni contenus multim�dias, ni identifiants, ni acc�s � un service.

Les contributions et retours de tests sont les bienvenus. Pour les rapports de bogue, indiquez le mod�le de Fire TV, la version de Fire OS, la version du correctif et les �tapes de reproduction, sans donn�es personnelles ou secrets.

## Licence

GPL-3.0-only - voir [LICENSE](LICENSE). Le code de r�f�rence demeure celui du projet c411-app et ses notices de droit d'auteur et licences restent applicables. Les scripts contiennent des adaptations de cette base, modifi�es le 31 d�cembre 2026. Le nom c411 sert uniquement � identifier la compatibilit� recherch�e. Aucun logo, contenu ou APK officiel n'est redistribu�. Projet exp�rimental sans garantie.
