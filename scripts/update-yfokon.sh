#!/bin/bash
set -euo pipefail

source_repo=BreezeApps/Yfokon
app=fr.breezeapps.yfokon
metadata=metadata/$app.yml
abis="armeabi-v7a arm64-v8a x86 x86_64"
kept_versions=3

tools=$ANDROID_HOME/build-tools/$(ls "$ANDROID_HOME/build-tools" | sort -V | tail -1)
signer=$(sed -n 's/^AllowedAPKSigningKeys: //p' "$metadata")
current=$(sed -n 's/^CurrentVersion: //p' "$metadata")
tag=$(gh release view -R "$source_repo" --json tagName -q .tagName)

[[ $tag =~ ^v[0-9]+(\.[0-9]+)+$ ]] || { echo "Unexpected tag: $tag" >&2; exit 1; }
version=${tag#v}

if [ "$(printf '%s\n' "$current" "$version" | sort -V | tail -1)" = "$current" ]; then
  echo "Yfokon $current is up to date"
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/apk" "$work/source"

code=0
for abi in $abis; do
  apk=$work/apk/Yfokon_${version}_$abi.apk
  gh release download "$tag" -R "$source_repo" -p "$(basename "$apk")" -D "$work/apk"
  found=$("$tools/apksigner" verify --print-certs "$apk" 2>/dev/null | sed -n 's/.*certificate SHA-256 digest: //p' | sort -u)
  [ "$found" = "$signer" ] || { echo "Wrong signature: $(basename "$apk")" >&2; exit 1; }
  badging=$("$tools/aapt2" dump badging "$apk" | sed -n 1p)
  [[ $badging == *"name='$app'"* && $badging == *"versionName='$version'"* ]] || { echo "Wrong APK: $badging" >&2; exit 1; }
  apk_code=$(sed -E "s/.*versionCode='([0-9]+)'.*/\1/" <<< "$badging")
  if [ "$apk_code" -gt "$code" ]; then code=$apk_code; fi
done

gh api "repos/$source_repo/tarball/$tag" > "$work/source.tar.gz"
tar -xzf "$work/source.tar.gz" -C "$work/source" --strip-components=1
for locale in "$work"/source/fastlane/metadata/android/*/; do
  target=metadata/$app/$(basename "$locale")
  rm -rf "$target"
  mkdir -p "$target"
  cp -r "$locale". "$target/"
done

cp "$work"/apk/*.apk repo/
sed -i -e "s/^CurrentVersion: .*/CurrentVersion: $version/" -e "s/^CurrentVersionCode: .*/CurrentVersionCode: $code/" "$metadata"

ls repo/Yfokon_*.apk | sed -E 's/.*Yfokon_([0-9.]+)_.*/\1/' | sort -Vu | head -n "-$kept_versions" | while read -r old; do
  rm repo/Yfokon_"$old"_*.apk
done

echo "Yfokon $current -> $version ($code)"
