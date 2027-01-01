# Compilation expérimentale (Debian x86_64)

Ce dépôt contient des correctifs incrémentaux, pas un fork complet de l'application ni une chaîne de compilation officielle. Les scripts ont servi au développement local de la V10 ; la procédure ci-dessous rassemble les étapes de travail. La chaîne publique de préparation et de correctifs V1 à V10 a été rejouée sur une extraction neuve de l'archive : 87 fichiers de code comparés et le pilote final sont identiques à l'arbre de développement V10. Ce contrôle est limité au code source (des marqueurs locaux temporaires satisfaisaient les vérifications d'existence des APK historiques en mode `patch`) ; **aucun build complet de zéro n'a été reproduit** dans un environnement vierge. Les éventuels ajustements supplémentaires de dépendances Rust dans l'environnement historique doivent être documentés avant de prétendre à une reproduction intégrale.

## Base et environnement utilisés

- Archive source utilisateur : `c411-app-beta-v0.36.0.zip` (projet d'origine sous GPL-3.0).
- SHA-256 attendu : `d38d9643a1ed118228645088c613d7fe593b17aec620dd0a2be9c1e3e44b83f8`.
- Debian 13 x86_64 ; Flutter 3.50.4 ; Rust 1.100.1 ; JDK 21 ; Android SDK/NDK 28.2.13676358 ; API 29 pour les bibliothèques natives. Les scripts réutilisent les pins amont.
- Stockage de développement conseillé : au moins 40 Go libres. La VM de 8 Gio RAM et 4 Gio swap a rencontré un arrêt du daemon Gradle par manque de mémoire ; réduire la concurrence de compilation ou augmenter la RAM/swap avant de relancer. Ne pas modifier les versions Gradle/AGP/Kotlin juste pour faire disparaître les avertissements.
- Les tests Flutter sont exécutés sur Linux, d'où les dépendances GTK/X11/Xi requises par un hook natif.

Installer les prérequis, en plus de ceux documentés dans le dépôt d'origine :

```bash
sudo apt update
sudo apt install git curl unzip zip python3 make gcc g++ cmake ninja-build \
  pkg-config clang libgtk-3-dev libx11-dev libxi-dev
```

Les scripts téléchargent des dépendances de développement : examinez-les avant exécution. Le code source original doit être obtenu auprès du projet c411, dans la version attendue ; aucune archive n'est fournie ici. La compilation requiert également l'accès aux dépendances amont épinglées.

## 1. Premier build ARM32

Depuis un clone de ce dépôt, copier les scripts dans le dossier utilisateur de la VM (les correctifs historiques V2+ s'appuient sur les noms et chemins de leurs prédécesseurs).

```bash
cp scripts/*.sh "$HOME/"
sha256sum /chemin/vers/c411-app-beta-v0.36.0.zip
bash ~/build-c411-firetv.sh /chemin/vers/c411-app-beta-v0.36.0.zip prepare
bash ~/build-c411-firetv.sh /chemin/vers/c411-app-beta-v0.36.0.zip native
bash ~/build-c411-firetv.sh /chemin/vers/c411-app-beta-v0.36.0.zip build
```

La phase `prepare` applique les adaptations ABI. La phase `native` compile crypto et link pour ARM32, avec vérification d'alignement ; la phase `build` prépare Flutter et compile l'APK. La copie publique du script rend le `chmod` du wrapper Android conditionnel : le fichier `android/gradlew` est absent de l'archive initiale et une étape Flutter peut le générer plus tard. En cas d'erreur de résolution d'une dépendance ou de compilation Rust ARM32, conserver le journal ; ne pas désactiver les vérifications de sécurité ou substituer des dépendances sans examen.

Les caches et le code préparé sont dans `$HOME/c411-firetv-build-0360`. Le script génère une clé de signature de test privée locale et demande son mot de passe. Conserver cette clé localement pour les mises à jour successives. Ne jamais la mettre sur GitHub.

## 2. Versions de navigation (ordre obligatoire)

Chaque correctif s'appuie sur le build précédent. Sur un environnement neuf, construire les versions **dans l'ordre**, car certaines vérifications attendent l'APK signé du stade précédent et les scripts suivants réutilisent les pilotes de build générés par leurs prédécesseurs.

```bash
bash ~/patch-c411-firetv-navigation.sh build
bash ~/patch-c411-firetv-navigation-v2.sh build
bash ~/patch-c411-firetv-navigation-v3.sh build
bash ~/patch-c411-firetv-navigation-v4.sh build
bash ~/patch-c411-firetv-navigation-v5.sh build
bash ~/patch-c411-firetv-navigation-v6.sh build
bash ~/patch-c411-firetv-navigation-v7.sh build
bash ~/patch-c411-firetv-navigation-v8.sh build
bash ~/patch-c411-firetv-navigation-v9.sh build
bash ~/patch-c411-firetv-navigation-v10.sh build
```

Modes disponibles : `patch` pour la transformation du code, `test` pour les tests ciblés (après préparation des dépendances), `build` pour les tests et la compilation/signature locale. Ne pas les appliquer dans le désordre. Chaque correctif sauvegarde les fichiers modifiés et vérifie les ancres textuelles. Si les ancres ne correspondent plus, arrêter et examiner les différences au lieu de forcer.

Les scripts V7 et V8 acceptent uniquement les empreintes exactes des pilotes précédents, y compris celles dérivées des deux commentaires de licence ajoutés à la V1 publique. Les payloads des V7 à V10 restent vérifiés avant application. Le build V10 produit `c411-beta-v0.36.0-firetv-nav10-armeabi-v7a.apk` dans le dossier de travail. Les scripts vérifient la présence, l'architecture ELF et l'inventaire des bibliothèques, les empreintes des bibliothèques crypto/link ainsi que la continuité du certificat local.

## 3. Validation sur appareil de test

Utiliser ADB sur un appareil dont on est propriétaire, après avoir autorisé la connexion de débogage sur l'appareil. Vérifier l'ABI avant d'installer :

```bash
adb devices
adb shell getprop ro.product.cpu.abilist
adb install -r "$HOME/c411-firetv-build-0360/c411-beta-v0.36.0-firetv-nav10-armeabi-v7a.apk"
```

Une application officielle signée par une autre clé ne peut pas être mise à jour par cet APK de test ; une désinstallation effacerait potentiellement ses données. Ne pas la désinstaller automatiquement. Une fois les tests terminés, désactiver le débogage ADB si inutile.

L'ABI observée sur l'appareil historique était `armeabi-v7a,armeabi`. Le port ne prétend pas couvrir les appareils Fire TV 64 bits, les autres versions d'Android ou les nouveaux appareils non Android.
