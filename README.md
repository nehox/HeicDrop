<p align="center">
  <img src="Assets/AppIcon-1024.png" width="128" height="128" alt="HeicDrop Icon" />
</p>

<h1 align="center">HeicDrop</h1>

<p align="center">
  Application macOS native (SwiftUI + ImageIO) pour convertir des lots d'images <strong>HEIC / HEIF</strong> en <strong>JPG</strong> par simple glisser-déposer.
</p>

---

## Fonctionnalités

- **Glisser-déposer automatique** : dépose un ou plusieurs fichiers `.heic`/`.heif` (ou des dossiers entiers) dans la fenêtre ou directement sur l'icône **HeicDrop** dans le Dock.
- **Conversion sur place** : chaque fichier `.jpg` est créé dans le même dossier que l'image source, avec exactement le même nom (`photo.HEIC` → `photo.jpg`).
- **Métadonnées préservées** : utilise `ImageIO` natif d'Apple pour conserver les métadonnées EXIF, l'orientation et le profil couleur.
- **Suppression sécurisée en option** : un bouton permet d'envoyer l'image source à la **Corbeille macOS** uniquement après écriture atomique et vérification que le `.jpg` est bien lisible.
- **Zéro écrasement** : si un fichier `.jpg` du même nom existe déjà dans le dossier, il n'est pas écrasé et l'image source est conservée.
- **Qualité JPG réglable** : 90 % par défaut (curseur de 50 % à 100 %), préférences mémorisées entre sessions.
- **100 % natif, zéro dépendance externe** : Swift 6, SwiftUI, AppKit et ImageIO.

## Prérequis

- macOS 14 (Sonoma) ou plus récent
- Outils de ligne de commande Xcode / Swift 6 (pour compiler depuis les sources)

## Compiler et créer `HeicDrop.app`

```bash
./scripts/build-app.sh
```

Le script compile le binaire release, génère `AppIcon.icns`, assemble et signe (ad-hoc) l'application dans :

```text
build/HeicDrop.app
```

Tu peux ensuite la copier dans `/Applications` :

```bash
ditto build/HeicDrop.app /Applications/HeicDrop.app
```

> **Note Gatekeeper (partage sur un autre Mac) :** comme l'application est signée en ad-hoc, si macOS bloque le premier lancement après un téléchargement ou un transfert AirDrop, exécute une seule fois :
> ```bash
> xattr -cr /Applications/HeicDrop.app
> ```

## Tests

```bash
swift test
```
