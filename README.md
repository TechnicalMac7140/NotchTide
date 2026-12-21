# NotchTide

Une app macOS qui ajoute une île dynamique en haut de l'écran, dans l'esprit d'Alcove et de Canapé.

Sur un Mac avec encoche, l'île épouse l'encoche. Sur un écran sans encoche, une pilule flottante prend sa place au centre du haut de l'écran. Par défaut, l'île apparaît sur l'écran avec encoche ; les Réglages permettent de l'afficher sur tous les écrans (expérimental). Pendant la musique, la pochette et une onde animée apparaissent. Passez la souris sur l'île : un panneau noir s'ouvre sous la barre de menus.
Le code est écrit de zéro : aucun code d'Alcove ni de Canapé n'est utilisé.

> **Nouveau nom.** Le code et l'app compilée s'appellent maintenant **NotchTide**. La 3.1 est le premier fichier publié sous ce nom : `NotchTide-3.1.dmg` installe `NotchTide.app`. Les fichiers plus anciens (1.0, 2.0 et 3.0) gardent l'ancien nom et installent encore `NotchFlow.app`.

La version 3.1 est publiée en « Pre-release » : elle répare Safari (YouTube), Podcasts et VLC, que macOS cache aux apps depuis sa version 15.4, et elle élargit un peu la pilule. Elle supprime aussi le retard des paroles : la position de Musique et Spotify n'est plus arrondie à la seconde entière, et l'affichage se met à jour toutes les 0,1 s. Elle garde l'île par écran (expérimental), le décalage des paroles gardé par morceau et la recherche de paroles plus fiable pour Apple Music et Spotify. La 3.0 reste la dernière version stable (« Latest »).

La version 4.0 est publiée en « Pre-release » : elle permet de choisir un autre jour dans le calendrier pour voir ses rendez-vous, et elle agrandit la pilule au repos sur les écrans sans encoche (plus haute, un peu plus étroite).

## Vidéo

[![Aperçu animé de la vidéo de présentation de NotchTide](Media/notchtide-publicite-apercu.gif)](Media/notchtide-publicite.mp4)

L'aperçu ci-dessus est muet et ne montre que quelques extraits. La vidéo complète dure 35 secondes, en français et avec le son : l'île, le panneau, la musique et ses paroles, les cinq pages, les fonctions et les écrans sans encoche. Cliquez sur l'aperçu, puis sur **Download raw file** pour télécharger [`notchtide-publicite.mp4`](Media/notchtide-publicite.mp4) (MP4, 22 Mo).

## Contact

Pour me contacter, écrivez à **Technicalmac.Github.911@outlook.com**.

Écrivez-moi pour demander une fonctionnalité ou pour signaler un bug.

## Télécharger

La dernière version stable est `NotchFlow-3.0.dmg`, marquée « Latest » sur la [page des versions](https://github.com/TechnicalMac7140/NotchTide/releases). La 4.0 est publiée sur la même page en « Pre-release » sous le nom `NotchTide-4.0.dmg` ; la 3.1 reste disponible (`NotchTide-3.1.dmg`). Les deux installent `NotchTide.app`. Ouvrez le fichier, puis glissez l'app dans Applications. Xcode n'est pas nécessaire.

L'app n'est pas signée par un compte développeur Apple. Au premier lancement, macOS peut la bloquer. Ouvrez **Réglages Système → Confidentialité et sécurité**, puis cliquez sur **Ouvrir quand même**. Ou dans le Terminal (pour la 3.0, remplacez `NotchTide.app` par `NotchFlow.app`) :

```bash
xattr -dr com.apple.quarantine /Applications/NotchTide.app
```

## Ce que fait l'app

### L'île fermée

- **Musique** : pochette à gauche, onde animée à droite.
- **Volume** : quand vous changez le son, un HUD apparaît dans l'île (haut-parleur, barre, pourcentage) comme dans Alcove. Il disparaît après 1,6 s.
- **Charge** : quand vous branchez le chargeur, l'île s'élargit et montre un éclair vert, une jauge et le niveau de batterie. L'alerte disparaît après 2 s.
- **Batterie faible ou pleine** : à 20 % puis à 10 %, la même alerte passe en orange. À 100 %, elle montre une batterie pleine en vert. Chaque seuil ne s'affiche qu'une fois par cycle de charge.
- **Notifications** : quand une bannière macOS arrive, l'île grandit vers le bas pendant 5 s et montre le titre et le texte. Si le panneau est ouvert, le même bandeau apparaît en bas du panneau. Il faut autoriser l'accès Accessibilité.
- **Plein écran** : l'île s'efface quand une app passe en plein écran sur son écran, puis revient.
- Au repos, une petite onde grise discrète.

### Le panneau ouvert

Cinq pages, comme les widgets d'Alcove. Balayez à deux doigts sur le panneau, ou cliquez sur les points en bas, pour changer de page.

1. **Duo** : pochette, titre, artiste, progression, boutons et onde à gauche ; heure, date, prochain rendez-vous et batterie à droite. C'est la page d'ouverture quand la musique joue.
2. **Musique** (style Canapé) : grande pochette avec un halo de ses couleurs, titre en gras, contrôles ronds, onde large. Sous le titre, les paroles synchronisées défilent, pour Spotify comme pour Musique ; les boutons **−** et **+** les décalent de 0,25 s. Les paroles restent disponibles hors ligne après une première écoute. Faites glisser la barre pour avancer dans le morceau, cliquez sur le cœur pour aimer un titre de Musique, et choisissez la sortie audio avec le bouton AirPlay.
3. **Calendrier** (style Alcove) : mois en cours avec aujourd'hui en blanc et un point sur les jours qui ont un rendez-vous. Cliquez sur un jour : la liste de droite montre ses rendez-vous. C'est la page d'ouverture quand rien ne joue.
4. **Minuteur** : 1, 5, 10 ou 25 minutes, avec départ, pause et remise à zéro. Le compte à rebours continue quand le panneau est fermé.
5. **Dépôt** : glissez des fichiers sur le panneau pour les garder sous la main. Cliquez pour ouvrir, glissez pour les sortir. L'app garde un lien vers le fichier, sans le déplacer.

Le panneau se ferme seul quand la souris le quitte, et revient sur la **même page** à la prochaine ouverture.

## Configuration requise

- macOS 14 (Sonoma) ou plus récent.
- Un ou plusieurs écrans. Sans encoche, l'app dessine une pilule noire flottante au centre du haut de l'écran.
- Xcode 15 ou plus récent, pour construire l'app. L'app téléchargée n'en a pas besoin.

## Construire et lancer

### Avec Xcode

1. Ouvrez `NotchTide.xcodeproj`.
2. Choisissez le schéma **NotchTide** (déjà sélectionné).
3. Appuyez sur **Cmd+R**.

Le projet compile les sources de `Sources/NotchTide` et utilise `Resources/Info.plist`. La signature est « Sign to Run Locally » : aucun compte développeur n'est nécessaire.

### Avec le script

```bash
./Scripts/build-app.sh
open NotchTide.app
```

Si le script n'est pas exécutable :

```bash
chmod +x Scripts/build-app.sh
```

Pour le développement, sans bundle :

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift run
```

La ligne `DEVELOPER_DIR` est nécessaire : les macros SwiftUI des vues viennent d'Xcode, pas des seuls outils en ligne de commande. Le script `build-app.sh` la pose tout seul.
Le calendrier reste alors désactivé (EventKit demande un vrai bundle).

## Autorisations

Au premier lancement, macOS demande :

1. **Automatisation** pour contrôler Spotify ou Musique. Acceptez.
2. **Calendrier** pour lire les rendez-vous.
3. **Accessibilité** pour lire les notifications affichées.

Si vous refusez, le reste de l'app continue de fonctionner. Le volume, la batterie et le calendrier ne dépendent pas de l'Accessibilité.
Après une recompilation, macOS peut redemander l'autorisation d'automatisation : la signature ad hoc change à chaque build.

Il arrive que l'Accessibilité reste cochée dans Réglages Système mais que l'app ne voie plus l'autorisation : l'entrée pointe vers l'ancienne signature. Dans ce cas, dans le Terminal :

```bash
tccutil reset Accessibility com.notchtide.app
```

Relancez ensuite l'app et acceptez la nouvelle demande.

## Réglages

Menu de l'icône → **Réglages…** (ou Cmd+,), ou l'engrenage en bas à droite du panneau ouvert.

- **Lancer au démarrage** : l'app démarre avec la session.
- **Taille de l'île** : petite, normale ou grande.
- **Écrans** : « Un seul écran » (par défaut) ou « Tous les écrans » (expérimental), avec la liste des écrans disponibles.
- **Pages** : activez ou masquez chaque page. La dernière page ne peut pas être retirée.
- **Mises à jour** : vérifie la dernière version sur GitHub, au lancement (une fois par jour) ou à la demande. La vérification lit la page publique des versions.

## Lecteurs

Spotify et Musique passent par AppleScript : l'app garde le cœur, la sortie audio et la barre de progression.

Safari (YouTube), Podcasts, VLC et les autres lecteurs passent par la session « Lecture en cours » de macOS : titre, artiste, pochette, durée et position quand le lecteur les fournit. Lecture, pause et déplacement dans la piste passent aussi par le pont.

Depuis macOS 15.4, Apple ne donne cette session qu'aux processus signés par Apple. NotchTide embarque donc un petit pont open source, MediaRemoteAdapter (licence BSD 3-Clause). L'app lance `/usr/bin/perl`, qui a le droit de lire la session, et reçoit les informations en JSON. Sans ce pont, Safari et les autres lecteurs resteraient invisibles.

Testé le 13 décembre 2026 avec une vidéo YouTube dans Safari : le titre, la pochette et la position (1:33 sur 3:33) s'affichent. La pause et le déplacement dans la piste ont été testés sur le service de l'app.

## Vérifications

Les contrôles de l'alerte batterie et du lecteur de paroles sont dans `Tests/NotchTideTests` :

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
```

Dans Xcode, **Cmd+U** lance les mêmes 62 vérifications avec le schéma NotchTide. L'app sert alors d'hôte de test et ne démarre pas l'île.

62 vérifications : 9 pour `PowerAlert` (charge, seuils de 20 % et 10 %, batterie pleine, silence au lancement), 6 pour `LyricsParser` (horodatages, métadonnées, tri, lignes invalides), 6 pour `PanelState` (pages, navigation, mémoire), 5 pour `TimerModel`, 4 pour le décalage des paroles, 4 pour le nettoyage des titres avant la recherche de paroles, 4 pour la position de lecture lue dans Musique et Spotify (virgule ou point, position envoyée au glissement), 4 pour le choix du jour dans le calendrier (grille, jour même, autre jour), 10 pour le choix d'écran, la détection du plein écran et le pas du décalage, et 10 pour le pont « Lecture en cours » (lecture, pause, diffs, noms des lecteurs, déplacement dans la piste).

## Intégration continue

`.github/workflows/ci.yml` lance à chaque envoi, sur GitHub Actions :

- les 62 vérifications (`xcodebuild test`) ;
- la compilation Release.

## Structure

```
NotchTide.xcodeproj           projet Xcode (Cmd+R)
Sources/NotchTide/
  main.swift                  point d'entrée (app sans icône dans le Dock)
  AppDelegate.swift           icône de la barre de menus
  Panel/
    PanelState.swift          état partagé (ouvert / fermé, page, taille de l'encoche)
    NotchPanel.swift          panneau flottant au-dessus de la barre de menus
    NotchPanelController.swift position, survol, gestes, ouverture et fermeture
    IslandLayout.swift        métriques, cadre, survol, détection du plein écran
    IslandWindow.swift        fenêtre de l'île (clic au premier clic)
  Views/
    NotchRootView.swift       île, alertes, pages et paroles
    WelcomeView.swift         fenêtre de bienvenue du premier lancement
    CalendarPage.swift        page calendrier (mois + rendez-vous du jour choisi)
    TimerPage.swift           page minuteur
    ShelfPage.swift           page dépôt de fichiers
    SettingsView.swift        fenêtre de réglages
    PlayerCard.swift          pochette, progression, boutons, onde
    InfoColumn.swift          horloge, date, agenda, batterie
    ArtworkBackdrop.swift     fond animé avec les couleurs de la pochette
    IslandShape.swift         forme noire arrondie en bas
    Theme.swift               couleurs et tailles
  Services/
    NowPlayingModel.swift     Spotify/Musique (AppleScript) + session système
    MediaRemoteService.swift  lecture « en cours » et commandes système
    SettingsStore.swift       pages, taille, écran, lancement au démarrage
    TimerModel.swift          compte à rebours
    ShelfModel.swift          fichiers du dépôt
    UpdateChecker.swift       vérification des versions GitHub
    SystemModel.swift         batterie (IOKit) et calendrier (EventKit)
    VolumeMonitor.swift       volume de sortie (CoreAudio) et HUD
    PowerAlert.swift          charge, batterie faible et batterie pleine
    NotificationMonitor.swift bannières macOS via l'API Accessibilité
    LyricsParser.swift        lecture du format LRC
    LyricsService.swift       paroles synchronisées (lrclib.net), cache et décalage
Resources/Info.plist          bundle de l'app
Resources/AppIcon.icns        icône de l'app
Resources/MediaRemote/        pont « Lecture en cours » (MediaRemoteAdapter, BSD 3-Clause)
Scripts/build-app.sh          compilation + bundle .app
Tests/NotchTideTests/         vérifications batterie, paroles, pages, minuteur, écrans, lecteurs
Media/                        vidéo de présentation et son aperçu animé
```

## Personnaliser

- Taille du panneau et rayon des coins : `Sources/NotchTide/Views/Theme.swift`.
- Pages et gestes : `PanelState.Mode`, `NotchPanelController.handleGesture`.
- Cadence des mises à jour : `NowPlayingModel` (2 s), `SystemModel` (30 s), HUD de volume (1,6 s), alerte de charge (2 s).
- Largeur de l'île sans encoche : `Theme.notchlessIdleWidth` et `Theme.notchlessLiveWidth`.
- Seuils de batterie faible : `PowerAlert.lowThresholds` (20 et 10).
- Durée de l'alerte de notification : `NotificationMonitor.visibleSeconds` (5 s).
- Pages activées, taille de l'île, écran et lancement : menu **Réglages…** (stockés dans UserDefaults).
- Décalage des paroles : boutons − et + sur la page Musique (0,25 s, ±10 s).
- Durées du minuteur : `TimerModel.presets`.

## Limites connues

- La pochette vient du lecteur : Spotify, Musique, ou la session « Lecture en cours » pour Safari et les autres. Certains lecteurs n'en donnent pas ; l'île montre alors une note de musique.
- Le cœur (favori) marche avec Musique seulement : Spotify expose son étoile en lecture seule, donc le cœur y reste grisé.
- Les notifications passent par l'API Accessibilité. Après une recompilation, macOS peut redemander l'autorisation. Une seule bannière est affichée à la fois.
- Les paroles viennent de lrclib.net : elles peuvent manquer ou être décalées. Sans réseau, le titre et l'album restent affichés.
- Apple Music ne donne pas ses paroles aux autres apps. L'app cherche donc un fichier synchronisé sur lrclib.net et le suit avec la position de lecture.
- Sur un écran externe, macOS peut garder la pilule hors de l'espace visible quand cet écran utilise un espace différent.
- Le menu de sortie audio liste les périphériques du Mac. Il ne change pas le mode des AirPods (réduction de bruit).
- La session « Lecture en cours » reste une API non documentée. Le pont MediaRemoteAdapter peut cesser de marcher après une mise à jour de macOS. L'app se rabat alors sur Spotify et Musique.
- Safari peut mettre une à deux secondes à apparaître. Les boutons suivant et précédent ne marchent pas avec Safari : YouTube ne les expose pas.
- Safari ne publie pas toujours sa vidéo dans la session « Lecture en cours ». Dans ce cas, l'île montre Spotify ou Musique, ou rien.
- Les mises à jour : au lancement, au plus une fois par jour, l'app lit la liste des versions sur GitHub. Elle n'installe pas la mise à jour elle-même ; les bêta (Pre-release) comptent aussi. La 3.0 est la dernière version stable ; la 4.0 est une Pre-release, donc les apps 3.0 la proposent comme mise à jour.
- Le calendrier montre le mois en cours : on peut choisir un jour du mois, pas encore passer au mois suivant.
- Le minuteur ne joue pas de son : le panneau affiche « Terminé ».
- Le dépôt de fichiers garde un lien vers le fichier. Si le fichier est déplacé ou supprimé, le lien ne marche plus.
- Pas de HUD de luminosité. Le HUD de volume dépend du périphérique de sortie : certains écrans et cartes USB n'exposent pas de volume réglable.

## Composants tiers

`Resources/MediaRemote` contient [MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter) (BSD 3-Clause, © 2025 Jonas van den Berg and contributors). Ce pont lit la session « Lecture en cours » de macOS depuis `/usr/bin/perl`. Le fichier `LICENSE` est livré avec le composant. Le reste du code de NotchTide est écrit de zéro.

## Dépôt

Le code est sur GitHub : https://github.com/TechnicalMac7140/NotchTide (dépôt public).

Les versions : https://github.com/TechnicalMac7140/NotchTide/releases

Les fichiers `.dmg` 1.0, 2.0 et 3.0 gardent le nom NotchFlow et installent encore `NotchFlow.app`. La 3.1 et les versions suivantes s'appellent NotchTide.
