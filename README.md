# Copiste

Petite app Mac qui lit des partitions (PDF ou images) et les enregistre en **MusicXML**, entièrement sur le Mac,
avec [ScannerCore](https://github.com/hdi200/ScoreScanner) et son modèle d'IA **copista-2m**
([KobiMusic](https://github.com/kobimusic/copisteria)). Notes, noms d'accords, titre et noms d'instruments.

## Utilisation

- Déposer des PDF, des images ou un dossier dans la fenêtre (ou « Ouvrir avec › Copiste » dans le Finder).
- Le MusicXML est écrit à côté du fichier d'origine (`Nom.musicxml`, ou `Nom 2.musicxml` s'il existe déjà).
- En bas de la fenêtre : la version de ScannerCore en service. Au lancement, l'app regarde sur GitHub s'il y a une
  version plus récente ; **Mettre à jour** la télécharge, la compile (1 à 2 minutes) et la vérifie avant de la
  mettre en service. Si quelque chose échoue, l'ancienne version reste en service.

Il faut Xcode sur le Mac : chaque mise à jour recompile ScannerCore.

## Où sont les choses

`~/Library/Application Support/Copiste/` :

| | |
|---|---|
| `ScoreScanner/` | le code de ScannerCore (git), à la version en service |
| `versions/<version>/` | la version compilée en service, et la précédente |
| `onnxruntime/<version>/` | ONNX Runtime de Microsoft, pris sur GitHub et vérifié (signature Microsoft) |
| `version-en-service.json` | la version en service |
| `derniere-mise-a-jour.log` | le journal de la dernière installation ou mise à jour |

ONNX Runtime : ScannerCore le télécharge normalement depuis `download.onnxruntime.ai`, dont le certificat était
invalide en décembre 2026. Copiste prend la même version sur la page GitHub de Microsoft, vérifie la signature
Microsoft et modifie le manifeste de sa copie locale (rien n'est renvoyé vers GitHub).

## Construire

```bash
xcodegen generate
xcodebuild -project Copiste.xcodeproj -scheme Copiste -configuration Release -derivedDataPath build build
ditto build/Build/Products/Release/Copiste.app /Applications/Copiste.app
```

Tests du moteur (`Packages/CopisteCore`) : `swift test`. Le test d'intégration (installation réelle depuis GitHub
puis lecture d'un PDF) ne tourne qu'avec `COPISTE_INTEGRATION=<dossier de travail> COPISTE_PDF=<partition.pdf>`.

## Licences

Le code de Copiste est sous licence MIT (voir [LICENSE](LICENSE)). ScannerCore est sous GPL-3.0, copisteria et copista-2m sous Apache-2.0, ONNX Runtime sous MIT. Copiste télécharge
et compile ScannerCore sur le Mac de l'utilisateur ; pour un usage personnel, rien d'autre à faire. Distribuer
Copiste avec ScannerCore intégré imposerait de publier son code sous GPL.
