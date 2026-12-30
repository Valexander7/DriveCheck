#!/bin/bash
# Produce drag-and-drop and zip downloads from the same locally signed bundle.
set -euo pipefail
cd "$(dirname "$0")"
if [[ "${1:-}" != --built ]]; then
    ./build.sh --universal
    ./Tests/run.sh
fi
app="$PWD/.build/DriveCheck.app"
for bin in "$app/Contents/MacOS/DriveCheck" "$app/Contents/Helpers/DriveCheckScan"; do
    arches=" $(xcrun lipo -archs "$bin") "
    [[ "$arches" == *" arm64 "* && "$arches" == *" x86_64 "* ]]
done
codesign --verify --deep --strict --all-architectures "$app"
work="$(mktemp -d "$PWD/.build/package.XXXXXXXX")"
disk="$work/disk"
out="$work/release"
mkdir -p "$disk" "$out"
# Copy a closed list of ordinary bundle files, with no build-host extended attributes.
for file in Info.plist Resources/DriveCheck.icns Resources/LICENSE Resources/Metadata.sb \
    MacOS/DriveCheck Helpers/DriveCheckScan _CodeSignature/CodeResources; do
    file="Contents/$file"
    test -f "$app/$file" && test ! -L "$app/$file" || exit 1
    mkdir -p "$disk/DriveCheck.app/$(dirname "$file")"
    cp -X "$app/$file" "$disk/DriveCheck.app/$file"
done
diff -qr "$app" "$disk/DriveCheck.app"
codesign --verify --deep --strict --all-architectures "$disk/DriveCheck.app"
(cd "$disk" && /usr/bin/zip -X -q -r "$out/DriveCheck.zip" DriveCheck.app)
ln -s /Applications "$disk/Applications"
# Optional, isolated Python build dependency. Never required on an end user's Mac.
if python3 -B -c 'import ds_store' 2>/dev/null; then
    python3 -B Tools/Layout.py "$disk"
fi
# Keep only the HFS+ payload. A direct image of a host folder can carry
# machine-specific extended attributes and lose the Finder layout.
mount="$work/mounted"
mkdir "$mount"
hdiutil makehybrid -quiet -hfs -hfs-volume-name DriveCheck -o "$work/hybrid.iso" "$disk"
hybrid="$work/hybrid.iso.dmg"
[[ -f "$hybrid" ]] || hybrid="$work/hybrid.iso"
python3 -B Tools/Volume.py "$hybrid" "$work/volume.dmg"
diskutil image create from --format UDZO "$work/volume.dmg" "$work/staged.dmg"
# The optical disk builder can add Finder icon locations to every file.
# Only discard those layout hints, on our private staging mount.
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$mount" -shadow "$work/build.shadow" "$work/staged.dmg"
trap 'hdiutil detach -quiet "$mount"' EXIT
test -f "$mount/DriveCheck.app/Contents/Helpers/DriveCheckScan"
if xattr -r "$mount/DriveCheck.app" | grep 'com.apple.FinderInfo' >/dev/null; then
    xattr -rd com.apple.FinderInfo "$mount/DriveCheck.app"
fi
codesign --verify --deep --strict --all-architectures "$mount/DriveCheck.app"
hdiutil detach -quiet "$mount"
trap - EXIT
hdiutil convert -quiet -shadow "$work/build.shadow" -format UDZO -o "$out/DriveCheck.dmg" "$work/staged.dmg"
hdiutil verify -quiet "$out/DriveCheck.dmg"
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$mount" "$out/DriveCheck.dmg"
trap 'hdiutil detach -quiet "$mount"' EXIT
test "$(readlink "$mount/Applications")" = /Applications
if [[ -f "$disk/.DS_Store" ]]; then cmp "$disk/.DS_Store" "$mount/.DS_Store"; fi
test -z "$(xattr -r "$mount/DriveCheck.app")"
diff -qr "$app" "$mount/DriveCheck.app"
codesign --verify --deep --strict --all-architectures "$mount/DriveCheck.app"
hdiutil detach -quiet "$mount"
trap - EXIT
ditto -x -k "$out/DriveCheck.zip" "$work/extracted"
diff -qr "$app" "$work/extracted/DriveCheck.app"
codesign --verify --deep --strict --all-architectures "$work/extracted/DriveCheck.app"
(cd "$out" && shasum -a 256 DriveCheck.dmg DriveCheck.zip > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)
echo "Release files in $out"
