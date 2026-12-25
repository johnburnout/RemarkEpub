#!/bin/bash
# Lance les tests puis construit dist/RemarkEpub.app.
set -euo pipefail
cd "$(dirname "$0")"

xcode() {
    xcodebuild -project RemarkEpub.xcodeproj -scheme RemarkEpub \
        -derivedDataPath build -quiet "$@"
}
xcode -destination 'platform=macOS' test
# Application universelle : Apple Silicon et Intel.
xcode -destination 'generic/platform=macOS' -configuration Release ONLY_ACTIVE_ARCH=NO build

app=build/Build/Products/Release/RemarkEpub.app
# Retire les symboles de débogage, qui contiennent les chemins de ce Mac.
strip -S "$app/Contents/MacOS/RemarkEpub"

# L'accès complet au disque est lié à la signature, et une signature ad hoc change à
# chaque construction : signer avec un certificat Apple Development s'il y en a un.
identite=$(security find-identity -v -p codesigning | awk '/"Apple Development/ { print $2; exit }')
if [ -n "$identite" ] && codesign --force --timestamp=none --sign "$identite" "$app"; then
    echo "Signature : Apple Development"
else
    codesign --force --sign - "$app"
    echo "Signature : ad hoc (l'accès complet au disque sera à redonner)"
fi

mkdir -p dist
rm -rf dist/RemarkEpub.app
ditto "$app" dist/RemarkEpub.app
echo "Application prête : $PWD/dist/RemarkEpub.app"
