#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# Always build locally from installed tools. Do not touch the installed copy.
dest="$PWD/.build/DriveCheck.app"
root="$dest/Contents"
iconset="$PWD/.build/DriveCheck.iconset"
mkdir -p "$root/MacOS" "$root/Resources" "$root/Helpers" "$iconset" .build/modules
host="$(uname -m)"
case "${1:-}" in
    "") targets=("$host") ;;
    --universal) targets=(arm64 x86_64) ;;
    *) echo 'Usage: ./build.sh [--universal]' >&2; exit 64 ;;
esac
options=(-swift-version 5 -module-cache-path "$PWD/.build/modules"
         -file-prefix-map "$PWD=DriveCheck" -debug-prefix-map "$PWD=DriveCheck")
flags=(-parse-as-library -O -whole-module-optimization)
apps=()
scanners=()
for target in "${targets[@]}"; do
    echo "Building $target"
    targetFlags=(-target "$target-apple-macosx14.0")
    swiftc "${options[@]}" "${flags[@]}" "${targetFlags[@]}" -module-name DriveCheckScan \
        -import-objc-header Sources/Guard.h Sources/{Scan,Records}.swift -o ".build/scan-$target"
    swiftc "${options[@]}" "${flags[@]}" "${targetFlags[@]}" -module-name DriveCheck \
        Sources/{Records,Runner,Compare,CLI,Session,DriveView,Details,Application,Preview}.swift -o ".build/app-$target"
    apps+=(".build/app-$target")
    scanners+=(".build/scan-$target")
done
if [[ ${#targets[@]} == 2 ]]; then
    xcrun lipo -create "${apps[@]}" -output "$root/MacOS/DriveCheck"
    xcrun lipo -create "${scanners[@]}" -output "$root/Helpers/DriveCheckScan"
else
    cp -X "${apps[0]}" "$root/MacOS/DriveCheck"
    cp -X "${scanners[0]}" "$root/Helpers/DriveCheckScan"
fi
swiftc "${options[@]}" -target "$host-apple-macosx14.0" Tools/Icon.swift -o .build/artwork
.build/artwork "$iconset"
iconutil -c icns "$iconset" -o "$root/Resources/DriveCheck.icns"
cp -X Sources/Info.plist "$root/Info.plist"
plutil -lint -s "$root/Info.plist"
cp -X Sources/Metadata.sb LICENSE "$root/Resources/"
codesign -f -s - --timestamp=none --identifier io.github.valexander7.DriveCheck.scan "$root/Helpers/DriveCheckScan"
codesign -f -s - --timestamp=none "$dest"
codesign --verify --deep --strict --all-architectures "$dest"
echo "Built .build/DriveCheck.app"
