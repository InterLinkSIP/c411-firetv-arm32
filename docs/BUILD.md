# Compilation exp�rimentale (Debian x86_64)

Ce d�p�t contient des correctifs incr�mentaux, pas un fork complet de l'application ni une cha�ne de compilation officielle. Les scripts ont servi au d�veloppement local de la V5 ; la proc�dure ci-dessous rassemble les �tapes de travail. La copie publique a �t� relue et normalis�e mais **n'a pas encore �t� reconstruite de z�ro** dans un environnement vierge. Les �ventuels ajustements suppl�mentaires de d�pendances Rust dans l'environnement historique doivent �tre document�s avant de pr�tendre � une reproduction int�grale.

## Base et environnement utilis�s

- Archive source utilisateur : `c411-app-beta-v0.36.0.zip` (projet d'origine sous GPL-3.0).
- SHA-256 attendu : `d38d9643a1ed118228645088c613d7fe593b17aec620dd0a2be9c1e3e44b83f8`.
- Debian 13 x86_64 ; Flutter 3.50.4 ; Rust 1.100.1 ; JDK 21 ; Android SDK/NDK 28.2.13676358 ; API 29 pour les biblioth�ques natives. Les scripts r�utilisent les pins amont.
- Stockage de d�veloppement conseill� : au moins 40 Go libres. La VM de 8 Gio RAM et 4 Gio swap a rencontr� un arr�t du daemon Gradle par manque de m�moire ; r�duire la concurrence de compilation ou augmenter la RAM/swap avant de relancer. Ne pas modifier les versions Gradle/AGP/Kotlin juste pour faire dispara�tre les avertissements.
- Les tests Flutter sont ex�cut�s sur Linux, d'o� les d�pendances GTK/X11/Xi requises par un hook natif.

Installer les pr�requis, en plus de ceux document�s dans le d�p�t d'origine :

```bash
sudo apt update
sudo apt install git curl unzip zip python3 make gcc g++ cmake ninja-build \
  pkg-config clang libgtk-3-dev libx11-dev libxi-dev
```

Les scripts t�l�chargent des d�pendances de d�veloppement : examinez-les avant ex�cution. Le code source original doit �tre obtenu aupr�s du projet c411, dans la version attendue ; aucune archive n'est fournie ici. La compilation requiert �galement l'acc�s aux d�pendances amont �pingl�es.

## 1. Premier build ARM32

Depuis un clone de ce d�p�t, copier les scripts dans le dossier utilisateur de la VM (les correctifs historiques V2+ s'appuient sur les noms et chemins de leurs pr�d�cesseurs).

```bash
cp scripts/*.sh "$HOME/"
sha256sum /chemin/vers/c411-app-beta-v0.36.0.zip
bash ~/build-c411-firetv.sh /chemin/vers/c411-app-beta-v0.36.0.zip prepare
bash ~/build-c411-firetv.sh /chemin/vers/c411-app-beta-v0.36.0.zip native
bash ~/build-c411-firetv.sh /chemin/vers/c411-app-beta-v0.36.0.zip build
```

La phase `prepare` applique les adaptations ABI. La phase `native` compile crypto et link pour ARM32, avec v�rification d'alignement ; la phase `build` pr�pare Flutter et compile l'APK. La copie publique du script rend le `chmod` du wrapper Android conditionnel : le fichier `android/gradlew` est absent de l'archive initiale et une �tape Flutter peut le g�n�rer plus tard. En cas d'erreur de r�solution d'une d�pendance ou de compilation Rust ARM32, conserver le journal ; ne pas d�sactiver les v�rifications de s�curit� ou substituer des d�pendances sans examen.

Les caches et le code pr�par� sont dans `$HOME/c411-firetv-build-0360`. Le script g�n�re une cl� de signature de test priv�e locale et demande son mot de passe. Conserver cette cl� localement pour les mises � jour successives. Ne jamais la mettre sur GitHub.

## 2. Versions de navigation (ordre obligatoire)

Chaque correctif s'appuie sur le build pr�c�dent. Sur un environnement neuf, construire les versions **dans l'ordre**, car certaines v�rifications attendent l'APK sign� du stade pr�c�dent et les scripts suivants r�utilisent les pilotes de build g�n�r�s par leurs pr�d�cesseurs.

```bash
bash ~/patch-c411-firetv-navigation.sh build
bash ~/patch-c411-firetv-navigation-v2.sh build
bash ~/patch-c411-firetv-navigation-v3.sh build
bash ~/patch-c411-firetv-navigation-v4.sh build
bash ~/patch-c411-firetv-navigation-v5.sh build
```

Modes disponibles : `patch` pour la transformation du code, `test` pour les tests cibl�s (apr�s pr�paration des d�pendances), `build` pour les tests et la compilation/signature locale. Ne pas les appliquer dans le d�sordre. Chaque correctif sauvegarde les fichiers modifi�s et v�rifie les ancres textuelles. Si les ancres ne correspondent plus, arr�ter et examiner les diff�rences au lieu de forcer.

Le build V5 produit `c411-beta-v0.36.0-firetv-nav5-armeabi-v7a.apk` dans le dossier de travail. Les scripts v�rifient la pr�sence, l'architecture ELF et l'inventaire des biblioth�ques, les empreintes des biblioth�ques crypto/link ainsi que la continuit� du certificat local.

## 3. Validation sur appareil de test

Utiliser ADB sur un appareil dont on est propri�taire, apr�s avoir autoris� la connexion de d�bogage sur l'appareil. V�rifier l'ABI avant d'installer :

```bash
adb devices
adb shell getprop ro.product.cpu.abilist
adb install -r "$HOME/c411-firetv-build-0360/c411-beta-v0.36.0-firetv-nav5-armeabi-v7a.apk"
```

Une application officielle sign�e par une autre cl� ne peut pas �tre mise � jour par cet APK de test ; une d�sinstallation effacerait potentiellement ses donn�es. Ne pas la d�sinstaller automatiquement. Une fois les tests termin�s, d�sactiver le d�bogage ADB si inutile.

L'ABI observ�e sur l'appareil historique �tait `armeabi-v7a,armeabi`. Le port ne pr�tend pas couvrir les appareils Fire TV 64 bits, les autres versions d'Android ou les nouveaux appareils non Android.
