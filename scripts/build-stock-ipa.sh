#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
pkg="$root/debs/claude-code_2.1.19-1_iphoneos-arm64.deb"
echo "798457c0553e5686fb4d06f030208d8dbbe47247f61daaa457a82947b677e4be  $pkg" | shasum -a 256 -c -
dpkg-deb -x "$pkg" "$work/deb"
original="$work/deb/var/jb/usr/local/lib/claude-code"
cli="$original/node_modules/@anthropic-ai/claude-code/cli.js"
test -s "$cli"
curl --fail --location --retry 3 -o "$work/node.zip" https://github.com/nodejs-mobile/nodejs-mobile/releases/download/v18.20.4/nodejs-mobile-v18.20.4-ios.zip
ditto -x -k "$work/node.zip" "$work/node"
# Select the real iOS device slice, not the simulator.
framework="$(python3 - "$work/node" <<'PY'
import pathlib, plistlib, sys
root = pathlib.Path(sys.argv[1])
for x in root.rglob("NodeMobile.xcframework"):
    with (x / "Info.plist").open("rb") as f:
        meta=plistlib.load(f)
    for item in meta["AvailableLibraries"]:
        if item["SupportedPlatform"]=="ios" and not item.get("SupportedPlatformVariant") and "arm64" in item["SupportedArchitectures"]:
            p=x/item["LibraryIdentifier"]/item["LibraryPath"]
            if p.is_dir(): print(p); sys.exit(0)
raise SystemExit("No arm64 device NodeMobile framework found")
PY
)"
test -f "$framework/NodeMobile"
mkdir -p "$work/Payload/ClaudeCode.app/Frameworks" "$work/Payload/ClaudeCode.app/Runtime" "$root/dist"
app="$work/Payload/ClaudeCode.app"
ditto "$framework" "$app/Frameworks/NodeMobile.framework"
# Preserve original JS, shims, and supporting data, not jailbreak executables.
ditto "$original/node_modules" "$app/Runtime/node_modules"
if [[ -f "$original/segmenter-shim.js" ]]; then cp "$original/segmenter-shim.js" "$app/Runtime/"; fi
# Desktop native modules cannot run on iOS. Do not silently ship them as executable code.
python3 - "$app/Runtime" <<'PY'
import os,pathlib,sys
root=pathlib.Path(sys.argv[1])
magic={b'\xcf\xfa\xed\xfe',b'\xfe\xed\xfa\xcf',b'\xca\xfe\xba\xbe',b'\xbe\xba\xfe\xca',b'\xce\xfa\xed\xfe',b'\xfe\xed\xfa\xce',b'\xca\xfe\xba\xbf',b'\xbf\xba\xfe\xca',b'\x7fELF'}
for p in root.rglob('*'):
    if p.is_symlink():
        if not p.resolve().is_relative_to(root.resolve()): p.unlink()
        continue
    if p.is_file():
        with p.open('rb') as f: header=f.read(4)
        if header in magic or p.suffix=='.node' or p.name in ('rg','rg.exe'):
            print('Omit incompatible native module:',p.relative_to(root));p.unlink()
PY
cmp "$cli" "$app/Runtime/node_modules/@anthropic-ai/claude-code/cli.js"
cp "$root/ios/Info.plist" "$app/Info.plist"
original_app="$work/deb/var/jb/Applications/ClaudeCode.app"
if [[ -f "$original_app/AppIcon60x60.png" ]]; then
  cp "$original_app/AppIcon60x60.png" "$app/"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIconFiles array' "$app/Info.plist"
  /usr/libexec/PlistBuddy -c 'Add :CFBundleIconFiles:0 string AppIcon60x60' "$app/Info.plist"
fi
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun --sdk iphoneos clang -fobjc-arc -arch arm64 -isysroot "$sdk" -miphoneos-version-min=16.0 \
  -F "$(dirname "$framework")" -framework NodeMobile -framework UIKit -framework Foundation -framework Security -framework UniformTypeIdentifiers \
  -Wl,-rpath,@executable_path/Frameworks "$root/ios/main.m" -o "$app/ClaudeCode"
plutil -lint "$app/Info.plist"
xcrun vtool -show-build "$app/ClaudeCode"
xcrun vtool -show-build "$app/Frameworks/NodeMobile.framework/NodeMobile"
otool -L "$app/ClaudeCode"
# Strip pre-existing signatures; SideStore must sign the app and nested framework.
codesign --remove-signature "$app/Frameworks/NodeMobile.framework/NodeMobile" || true
codesign --remove-signature "$app/ClaudeCode" || true
rm -rf "$app/Frameworks/NodeMobile.framework/_CodeSignature" "$app/_CodeSignature"
rm -f "$root/dist/ClaudeCodeLocal-experimental-unsigned.ipa"
(cd "$work" && zip -qry "$root/dist/ClaudeCodeLocal-experimental-unsigned.ipa" Payload)
unzip -tq "$root/dist/ClaudeCodeLocal-experimental-unsigned.ipa"
shasum -a 256 "$root/dist/ClaudeCodeLocal-experimental-unsigned.ipa"
