# Installer SideStore sur iPhone (avec un PC Windows)

Procédure complète, testée en décembre 2026 sur iPhone (iOS 27), avec un identifiant Apple gratuit.
SideStore permet ensuite d'installer Cinevo et Music, et de les mettre à jour sans câble.

## Ce qu'il faut

- Un PC Windows avec **iloader** et un câble USB.
- Le fichier **SideStore.ipa** : page [Releases de SideStore](https://github.com/SideStore/SideStore/releases),
  version **0.7.0-alpha** ou **nightly** (fichier `.ipa` dans « Assets »). La 0.6.4 ne se connecte plus.
- Sur l'iPhone, une app de **VPN local** (voir plus bas : LocalDevVPN ou son remplaçant).
- L'identifiant Apple, son mot de passe, et un appareil ou un numéro pour recevoir le code à 6 chiffres.

## Étape 1 — Installer SideStore depuis le PC

1. Branchez l'iPhone en USB, déverrouillez-le et touchez **Se fier**.
2. Dans iloader : **Ajouter un compte** → connectez l'identifiant Apple. Vérifiez que l'iPhone est **Sélectionné**.
3. **Importer IPA** → choisissez `SideStore.ipa`, attendez la fin.
4. **Gérer le fichier de jumelage** → placez le fichier dans **SideStore**.
   Ne partagez jamais ce fichier : il donne accès à votre iPhone.
5. Sur l'iPhone, si SideStore refuse de s'ouvrir : Réglages › Général › VPN et gestion de l'appareil →
   faites confiance à votre identifiant.

## Étape 2 — Le VPN local

SideStore a besoin d'un VPN local pour parler à l'iPhone sans le PC.

- **LocalDevVPN** (recommandé par SideStore) : installez-le, puis touchez **Connect** (état « Connected »).
- **Si LocalDevVPN n'est plus sur l'App Store** dans votre pays :
  - s'il a déjà été installé avec ce compte Apple, essayez de le retélécharger depuis
    App Store › votre profil › **Achats** ;
  - sinon, utilisez l'app **WireGuard** (App Store) avec le fichier de configuration fourni par SideStore :
    suivez la page VPN de la [documentation SideStore](https://docs.sidestore.io), puis importez le
    fichier dans WireGuard et activez le tunnel ;
  - **StosVPN**, l'ancien VPN de SideStore, peut aussi fonctionner s'il est encore disponible.

Le VPN doit être allumé **à chaque fois** que SideStore installe ou renouvelle une app.

## Étape 3 — Réglages Anisette dans SideStore

1. SideStore › **Settings › User Customizations** : **On-Device Anisette** sur **OFF**.
2. **Anisette Client Configuration** (onglet Interactive) : remplacez seulement ces deux champs.
   - **Client Info** :
     `<MacBookPro13,3> <Mac OS X;27.2;26B118> <com.apple.AuthKit/1 (com.apple.akd/1.0)>`
   - **User Agent** :
     `akd/1.0 CFNetwork/811.5.4 Darwin/16.7.0`

   Ne touchez à aucun autre champ, puis **enregistrez** (bouton en bas).
3. Retour dans User Customizations : **Reset adi.pb**, en **décochant** « Keep Headers ».
4. Rouvrez Anisette Client Configuration : si les deux lignes ont disparu, recollez-les et enregistrez.
5. Fermez SideStore complètement (balayez-le vers le haut), puis rouvrez-le.

## Étape 4 — Connexion

1. Settings › **Sign in with Apple ID** → identifiant et mot de passe → **Sign in**.
2. Validez sur l'appareil Apple et tapez le code **immédiatement**.
3. Si « **Revoke Certificates** » apparaît : gardez le certificat **iloader**, révoquez l'autre
   (Sideloadly ou ancien PC).
4. Un « MacBook Pro » apparaît dans les appareils du compte Apple : **ne le supprimez pas**.

## Étape 5 — Ajouter Cinevo et Music

Dans SideStore › **Sources** › **+**, ajoutez :

- Cinevo : `https://github.com/Faxelh/Cinevo/releases/download/ios-source/source.json`
- Music : `https://github.com/Faxelh/Music/releases/download/ios-source/source.json`

Puis installez les apps depuis **Browse**. Si SideStore demande quoi faire des extensions,
choisissez **Keep App Extensions (Register App ID for Each Extension)**.

## En cas d'erreur

| Message | Que faire |
|---|---|
| **503** | Client Info contient encore `macOS;` : recollez la ligne de l'étape 3. |
| **-22410** après le code | Refaites les points 3 à 5 de l'étape 3, puis reconnectez-vous. |
| Échec avec la ligne 27.2 | Essayez `<MacBookPro13,3> <Mac OS X;26.6;25F84> <com.apple.AuthKit/1 (com.apple.akd/1.0)>`. |
| **DeviceEndpointNotInitialized** | Coupez puis rallumez le VPN local, puis **Retry**. |
| Fichier de jumelage « Missing » | Refaites l'étape 1, point 4. |
| SideStore « REVOKED » | VPN allumé, puis **My Apps › Refresh All**. S'il ne s'ouvre plus : réinstallez-le avec iloader. |

## Limites d'un compte Apple gratuit

- 3 apps installées en même temps, 10 identifiants d'app par semaine, 2 certificats.
- Les apps doivent être renouvelées tous les 7 jours (SideStore le fait, VPN allumé).
- Après l'installation, ne réinstallez plus rien avec iloader ou Sideloadly sur ce compte :
  laissez SideStore tout gérer.
