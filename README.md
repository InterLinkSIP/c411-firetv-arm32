# C411 Fire TV ARM32 — port expérimental

Adaptation **non officielle** de l’application [c411](https://c411.org/app) pour les appareils Amazon Fire TV utilisant un environnement Android 32 bits (`armeabi-v7a`). Ce dépôt ne remplace pas le projet d’origine ([c411-app](https://git.c411.org/c411/c411-app)) et n'est pas affilié à ses mainteneurs.

Le travail porte sur la compilation native ARM32 et l’accessibilité de l’interface Flutter à la télécommande (D-pad, sélection, retour, lecteur). La base utilisée est **c411-app beta v0.36.0**. Dernière version expérimentale construite : **navigation V5**, le 31 décembre 2026.

## État du port

| Fonction | État |
|---|---|
| Compilation Android `armeabi-v7a` et démarrage sur Fire TV Stick 4K Max | Validés |
| Connexion à l’application | Validée |
| Navigation horizontale et verticale entre les affiches | Validée |
| Saisie : clavier uniquement après sélection par OK | Validée sur l'appareil |
| Appairage et connexion à un serveur c411 | Validés |
| Lecture via un serveur appairé | Validée avant la V5 |
| Menu Transferts : sortie de la grille | Validée en V5 |
| Menu Communauté | Validé en V5 |
| Boutons autour de la recherche et actions des bandeaux d'erreur | À corriger |
| Contrôles avancés du lecteur V5 | Tests automatisés réussis, validation Fire TV en attente |
| Plugins | Non validés : le démarrage du plugin testé échoue |

Les 14 tests ciblés de la V5 ont réussi dans la VM de développement. L'APK de test (171 Mo) contenait 15 bibliothèques ARM32 ; les bibliothèques crypto et link ont été vérifiées inchangées lors des recompilations de l'interface. La signature locale v3 a été vérifiée. Ces résultats ne constituent pas une certification générale ni une compatibilité garantie avec tous les modèles Fire TV.

## Contenu

- [`scripts/`](scripts/) : script de compilation et cinq correctifs incrémentaux, avec tests Flutter intégrés.
- [`docs/BUILD.md`](docs/BUILD.md) : environnement et procédure de reproduction expérimentale.
- [`docs/TESTING.md`](docs/TESTING.md) : vérifications à reproduire sur une télécommande réelle, état des régressions et suite du travail.
- [`CHANGELOG.md`](CHANGELOG.md) : progression de la compilation initiale à la V5.

Les scripts sont destinés à une archive source précise, pas à une version quelconque de c411. Ils refusent une archive dont l'empreinte est différente et appliquent des transformations ancrées dans le code de cette version. Les modifications restent à adapter aux versions ultérieures.

## Développement

Le projet historique a été compilé sous Debian x86_64 dans une VM. Aucun APK, archive source complète, certificat privé, compte, jeton d'appairage ou configuration personnelle n'est distribué ici. L'installation et la signature éventuelles sont locales, avec votre propre clé. Lisez la procédure et les limites dans [BUILD](docs/BUILD.md) avant de lancer un script. Le dépôt ne fournit ni contenus multimédias, ni identifiants, ni accès à un service.

Les contributions et retours de tests sont les bienvenus. Pour les rapports de bogue, indiquez le modèle de Fire TV, la version de Fire OS, la version du correctif et les étapes de reproduction, sans données personnelles ou secrets.

## Licence

GPL-3.0-only — voir [LICENSE](LICENSE). Le code de référence demeure celui du projet c411-app et ses notices de droit d’auteur et licences restent applicables. Les scripts contiennent des adaptations de cette base, modifiées le 31 décembre 2026. Le nom c411 sert uniquement à identifier la compatibilité recherchée. Aucun logo, contenu ou APK officiel n'est redistribué. Projet expérimental sans garantie.
