#!/bin/bash
# Builds seshka for Linux: one file for x86-64 and one for arm64, each complete in itself, so it runs on
# any distribution with nothing installed beside it. The compiler runs in a container; Docker is all
# this needs.
#
#   scripts/build-linux.sh            both, into dist/linux
#   ARCHS=aarch64 scripts/build-linux.sh   only one (x86_64 or aarch64)
set -euo pipefail
cd "$(dirname "$0")/.."

SWIFT=6.2.3
# Swift's own kit for building programs that carry everything they need. The checksum is the one
# swift.org publishes for it.
SDK="https://download.swift.org/swift-$SWIFT-release/static-sdk/swift-$SWIFT-RELEASE/swift-${SWIFT}-RELEASE_static-linux-0.0.1.artifactbundle.tar.gz"
SDK_CHECKSUM=f30ec724d824ef43b5546e02ca06a8682dafab4b26a99fbb0e858c347e507a2c
ARCHS=${ARCHS:-"x86_64 aarch64"}
OUT=dist/linux

# The Linux build says which version it is in a file of its own. It must be the Mac app's.
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
grep -q "static let current = \"$VERSION\"" Sources/Seshka/Linux/Version.swift || {
    echo "Sources/Seshka/Linux/Version.swift does not say $VERSION, the version in Resources/Info.plist."
    exit 1
}

mkdir -p "$OUT"
# The kit and what is already compiled are kept in volumes between runs.
docker run --rm \
    -v "$PWD":/src:ro -v "$PWD/$OUT":/out \
    -v seshka-linux-build:/build -v seshka-linux-swiftpm:/root/.swiftpm \
    -e SDK="$SDK" -e SDK_CHECKSUM="$SDK_CHECKSUM" -e ARCHS="$ARCHS" \
    "swift:$SWIFT" bash -euo pipefail -c '
        swift sdk list | grep -q static-linux || swift sdk install "$SDK" --checksum "$SDK_CHECKSUM"
        # A copy to build from: the package manager writes next to the sources, which are not its to change.
        rm -rf /work && mkdir /work && cp -R /src/Package.swift /src/Sources /work/
        for arch in $ARCHS; do
            echo "==> Building for $arch"
            swift build -c release --package-path /work --scratch-path "/build/$arch" \
                --swift-sdk "$arch-swift-linux-musl" -Xswiftc -Osize -Xlinker -s
            cp "/build/$arch/release/Seshka" "/out/seshka-linux-$arch"
        done'

echo
ls -lh "$OUT"
