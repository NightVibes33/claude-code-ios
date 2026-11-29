#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
pkg=debs/claude-code_2.1.19-1_iphoneos-arm64.deb
mkdir -p audit-output
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
root="$tmp/root"
mkdir -p "$root"
report="$PWD/audit-output/runtime.txt"
{
  echo "=== Package identity ==="
  shasum -a 256 "$pkg"
  dpkg-deb -I "$pkg"
  echo "=== Package files ==="
  dpkg-deb -c "$pkg"
  dpkg-deb -x "$pkg" "$root"
  dpkg-deb -e "$pkg" "$tmp/control"
  echo "=== Maintainer scripts (read only) ==="
  for name in preinst postinst prerm postrm; do
    if [[ -f "$tmp/control/$name" ]]; then
      printf '\n=== %s ===\n' "$name"
      cat "$tmp/control/$name"
    fi
  done
  echo "=== Application metadata ==="
  while IFS= read -r -d '' plist; do
    echo "${plist#"$root"/}"
    plutil -p "$plist" || true
  done < <(find "$root" -type f -name Info.plist -print0)
  echo "=== Mach-O binaries, dependencies, and signing metadata ==="
  while IFS= read -r -d '' path; do
    kind="$(file -b "$path")"
    if [[ "$kind" == *Mach-O* ]]; then
      printf '\n=== %s ===\n%s\n' "${path#"$root"/}" "$kind"
      otool -L "$path" || true
      otool -l "$path" | grep -A 6 -E 'LC_BUILD_VERSION|LC_VERSION_MIN_IPHONEOS|LC_RPATH' || true
      codesign -d --verbose=2 --entitlements :- "$path" 2>&1 || true
    fi
  done < <(find "$root" -type f -print0)
  echo "=== CLI launchers ==="
  while IFS= read -r -d '' path; do
    if file -b "$path" | grep -qiE 'script|text'; then
      printf '\n=== %s ===\n' "${path#"$root"/}"
      head -n 160 "$path"
    fi
  done < <(find "$root" -type f \( -name claude -o -name claude-auth \) -print0)
} 2>&1 | tee "$report"
echo 'Static inspection only; this does not establish stock iOS execution or produce an IPA.' | tee -a "$report"
