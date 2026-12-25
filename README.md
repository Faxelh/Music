<p align="center"><img src="assets/music.png" width="108" alt="Icône de Music"></p>

# Music 🎶

**Music** lit la musique qui est dans votre téléphone, sur **iPhone et Android** : une bibliothèque soignée, un lecteur complet et des mix qui se font tout seuls.

Gratuit, sans publicité, sans compte à créer. En français, anglais, espagnol, allemand et russe.

| Appareil | Fichier | Installation |
|---|---|---|
| 🍎 iPhone | `Music.ipa` | [Avec SideStore](#-iphone-ios-16-ou-plus) |
| 🤖 Android et Google TV | `Music.apk` | [Directement sur le téléphone](#-android-8-ou-plus-téléphone-tablette-et-google-tv) |

Tous les fichiers sont dans les [**Releases**](https://github.com/Faxelh/Music/releases).

## ✨ Fonctionnalités

### 📚 Bibliothèque

- Morceaux, albums, artistes, favoris et playlists
- Sélection multiple pour partager, exporter, ranger ou supprimer d'un coup
- Pochettes et artistes complétés d'après le nom du fichier

### 🧭 Découvrir

- Mix automatiques : favoris, en boucle, nouveautés, à redécouvrir, jamais écoutés
- Radio sans fin autour d'un titre, parcours par genres et par décennies
- Statistiques d'écoute : minutes de la semaine, jours d'affilée, artiste et titre préférés

### 🎧 Lecteur

- Égaliseur, vitesse et tonalité, boucle A-B, fondu entre les morceaux
- **Paroles synchronisées**, avec réglage du décalage, et mode karaoké
- Pochettes et visualiseurs animés au choix
- Minuteur, mode voiture, commandes sur l'écran verrouillé
- Extrait d'un morceau en **sonnerie**

### ⚙️ À votre goût

- Thème, couleurs, police, taille du texte, nom et icône de l'application

Certaines fonctions dépendent de l'appareil : l'historique des nouveautés, dans l'app, précise à chaque fois lequel est concerné.

## 📲 Installation

Music n'est ni sur l'App Store, ni sur le Play Store : on l'installe soi-même. Les mises à jour suivantes se proposent toutes seules dans l'application.

### 🤖 Android (8 ou plus, téléphone, tablette et Google TV)

1. Sur le téléphone, ouvrez les [**Releases**](https://github.com/Faxelh/Music/releases) et téléchargez **`Music.apk`** depuis la version `android-…` la plus récente.
2. Ouvrez le fichier. Si Android le demande, activez **Autoriser depuis cette source**, puis revenez en arrière.
3. Touchez **Installer**. Si Play Protect affiche un avertissement, choisissez **Installer quand même** : l'app n'est pas sur le Play Store, Google ne la connaît donc pas.

### 🍎 iPhone (iOS 16 ou plus)

**Le plus simple : SideStore**, qui installe Music, le met à jour et le renouvelle sans ordinateur. Dans SideStore, ouvrez **Sources**, touchez **+** et collez cette adresse :

```
https://github.com/Faxelh/Music/releases/download/ios-source/source.json
```

Installez ensuite Music depuis **Browse**. Vous n'avez pas encore SideStore ? Suivez le [guide d'installation](docs/INSTALLATION-SIDESTORE.md) : il faut un PC Windows une seule fois.

<details>
<summary>Autre méthode : Sideloadly, avec un ordinateur</summary>

1. Téléchargez **`Music.ipa`** depuis la version `ios-…` la plus récente des [Releases](https://github.com/Faxelh/Music/releases).
2. Installez [Sideloadly](https://sideloadly.io/) sur l'ordinateur. Sous Windows, installez aussi iTunes et iCloud depuis le site d'Apple, pas depuis le Microsoft Store.
3. Branchez l'iPhone et touchez **Se fier**.
4. Glissez le fichier `.ipa` dans Sideloadly, saisissez votre identifiant Apple, puis cliquez sur **Start**.
5. Sur l'iPhone : **Réglages › Général › VPN et gestion de l'appareil**, touchez votre identifiant, puis **Faire confiance**.
6. Activez **Réglages › Confidentialité et sécurité › Mode développeur**, puis redémarrez l'iPhone.

</details>

> Avec un identifiant Apple gratuit, une app installée soi-même expire au bout de **7 jours**. SideStore la renouvelle tout seul ; avec Sideloadly, il faut la réinstaller.

## 🔢 Versions

Les numéros suivent la forme **année.mois.numéro** : `26.12.188` est la mise à jour n° 188 de décembre 2026. Le numéro installé s'affiche dans **Réglages**.

- Ce qui change pour vous : **Réglages › Historique des nouveautés**, dans l'application.
- Le journal technique : [`HISTORIQUE.json`](HISTORIQUE.json).

## 📁 Structure du dépôt

```
├── ios/                Application iPhone (Swift, SwiftUI)
├── android/            Application Android (Kotlin, Jetpack Compose)
├── docs/               Guide SideStore
├── assets/             Icônes
├── .github/workflows/  Compilation et publication automatiques
└── HISTORIQUE.json     Journal technique
```

Chaque modification envoyée sur `main` est compilée par GitHub Actions, puis publiée dans les Releases. Aucun Mac n'est nécessaire.

## 🚀 Mes autres projets

| Projet | Description | Appareils |
|---|---|---|
| 🎬 [**Cinevo**](https://github.com/Faxelh/Cinevo) | Téléchargement de vidéos et de sons, lecteur avec sous-titres, navigateur intégré | iPhone · Android · Windows |
| 📺 [**Fremote**](https://github.com/Faxelh/fremote) | Télécommande Google TV / Android TV, avec clavier et envoi de vidéos vers la télé | iPhone · Android |
| 💻 [**Nyx Downloader**](https://github.com/Faxelh/Nyx-Downloader-3.0.0) | Téléchargement de vidéos et de sons, avec convertisseur MP3 et MP4 | Windows |

## 👤 Auteur

Créé par **Faxel Kwadio** ([@Faxelh](https://github.com/Faxelh)), développeur autodidacte : je crée des applications utiles pour mon quotidien et celui des autres.

Un problème, une idée ? **Réglages › Évaluer l'application**, ou une [issue](https://github.com/Faxelh/Music/issues).
