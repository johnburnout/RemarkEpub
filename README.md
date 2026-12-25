<p align="center">
  <img src="RemarkEpub/Assets.xcassets/AppIcon.appiconset/icon_256%402x.png" width="160" alt="Icône de RemarkEpub">
</p>

# RemarkEpub

Récupère les ePub d'une tablette reMarkable à partir des fichiers que
l'application reMarkable pour macOS synchronise sur le Mac.

L'application lit les données de reMarkable sans jamais les modifier. Elle affiche
le titre, l'auteur et le dossier de chaque ePub, puis copie ceux que vous choisissez.

## Installer

Il faut macOS 14 ou plus récent, sur un Mac Apple Silicon ou Intel.

1. Téléchargez `RemarkEpub-1.0.1.zip` depuis la
   [page des versions](https://github.com/johnburnout/RemarkEpub/releases).
2. Décompressez-le, puis glissez RemarkEpub dans Applications.
3. L'application n'est pas notariée par Apple : macOS bloque son premier lancement.
   Essayez de l'ouvrir une fois, puis allez dans Réglages Système > Confidentialité et
   sécurité et cliquez sur « Ouvrir quand même ».
4. Si la bibliothèque reste bloquée, donnez à RemarkEpub l'accès complet au disque :
   voir [Autoriser l'accès](#autoriser-laccès).

## Construire

Il faut macOS 14 et Xcode 16, ou plus récents. Ouvrez `RemarkEpub.xcodeproj` et
lancez avec Cmd-R, ou bien :

    ./construire.sh

Le résultat est `dist/RemarkEpub.app`, à glisser dans Applications.

## Autoriser l'accès

Au premier lancement, macOS peut demander l'autorisation d'accéder aux données
d'autres applications : acceptez. Si la bibliothèque reste bloquée, ouvrez Réglages
Système > Confidentialité et sécurité > Accès complet au disque, activez RemarkEpub
(ajoutez-le avec + s'il n'y est pas), puis relancez l'application.

Cette autorisation est liée à la signature de l'application. `construire.sh` signe avec
un certificat « Apple Development » s'il en trouve un. Sinon la signature est ad hoc et
change à chaque construction : il faut alors retirer RemarkEpub de la liste et l'y
ajouter de nouveau après chaque reconstruction. Pour obtenir un certificat, ajoutez
votre compte Apple dans Xcode > Settings > Accounts, puis Manage Certificates.

## Utiliser

- Sans sélection, le bouton exporte tous les livres affichés. Avec une sélection
  (Cmd-clic, Maj-clic), il n'exporte qu'elle.
- « Envoyer vers Livres » (Cmd-B) suit la même règle et ouvre des copies dans
  l'application Livres d'Apple. Livres peut ouvrir une fenêtre par livre, et ajouter en
  double ceux qu'il a déjà : au-delà de 5 livres, une confirmation est demandée.
- Le dossier de données de reMarkable est trouvé tout seul. Pour en prendre un autre,
  ouvrez les réglages (Cmd-,) ; « Rétablir par défaut » revient au dossier d'origine.
- Un fichier existant n'est jamais écrasé. Un livre déjà exporté est ignoré, et un
  livre différent portant le même nom reçoit un numéro.
- Les livres de la corbeille de la tablette ne sont pas affichés.
- Les annotations faites sur la tablette ne sont pas dans les ePub exportés : ce sont
  les fichiers d'origine.

## Organisation

- `Bibliotheque/` : lecture du stockage reMarkable et export, sans interface.
- `RemarkEpub/` : interface SwiftUI.
- `RemarkEpubTests/` : tests de `Bibliotheque/`, sur des données fictives.

## Licence

GPL-3.0, voir [LICENSE](LICENSE).
