#!/bin/bash
# Builds the Linux version and publishes it next to the Mac app's downloads: the program for x86-64
# and arm64, packed, each with its checksum, and the installer that fetches them.
# scripts/release.sh runs this after publishing the app. Alone:
#
#   SESHKA_AWS_PROFILE=my-profile scripts/release-linux.sh
#
# PACK_ONLY=1 stops before uploading and leaves everything in dist/linux/release, to try the installer on.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=dist/linux
RELEASE=$OUT/release
scripts/build-linux.sh
rm -rf "$RELEASE" && mkdir -p "$RELEASE"
for arch in x86_64 aarch64; do
    name="seshka-linux-$arch"
    # -n: the same program packs to the same bytes, whenever it is packed.
    gzip -9 -n -c "$OUT/$name" > "$RELEASE/$name.gz"
    (cd "$RELEASE" && shasum -a 256 "$name.gz" > "$name.gz.sha256")
done
cp scripts/install-linux.sh "$RELEASE/install.sh"
ls -lh "$RELEASE"
[ "${PACK_ONLY:-}" = 1 ] && exit 0

: "${SESHKA_AWS_PROFILE:?set SESHKA_AWS_PROFILE to an AWS profile that can write to the downloads bucket}"
BUCKET=$(aws cloudformation describe-stacks --profile "$SESHKA_AWS_PROFILE" --region eu-west-1 --stack-name seshka-releases \
    --query "Stacks[0].Outputs[?OutputKey=='Bucket'].OutputValue" --output text)
[ -n "$BUCKET" ] && [ "$BUCKET" != None ] || { echo "Could not read the seshka-releases stack"; exit 1; }
# These keep their names from one version to the next, so none of them may be cached.
for file in "$RELEASE"/*; do
    case "$file" in
        *.sh | *.sha256) type="text/plain; charset=utf-8" ;;
        *) type="application/gzip" ;;
    esac
    aws s3 cp "$file" "s3://$BUCKET/$(basename "$file")" --profile "$SESHKA_AWS_PROFILE" --cache-control "no-cache" --content-type "$type" >/dev/null
done
echo "The Linux version is published: curl -fsSL https://seshka.dev/install.sh | sh"
