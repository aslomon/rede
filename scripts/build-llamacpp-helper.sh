#!/bin/bash
set -euo pipefail

# Builds a pinned universal macOS llama.cpp `llama-server` helper for rede packaging.
# Default path uses official llama.cpp macOS release tarballs and combines arm64+x64 via lipo.
# Generated files stay in .derivedData-llamacpp-helper/ and are not tracked.

LLAMACPP_REPO="${LLAMACPP_REPO:-https://github.com/ggml-org/llama.cpp.git}"
LLAMACPP_REF="${LLAMACPP_REF:-b11808}"
UNIVERSAL_ARCHS="${UNIVERSAL_ARCHS:-arm64;x86_64}"
FROM_SOURCE=false
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WORK_DIR="${LLAMACPP_WORK_DIR:-$ROOT_DIR/.derivedData-llamacpp-helper}"
SRC_DIR="$WORK_DIR/src"
BUILD_DIR="$WORK_DIR/build-$LLAMACPP_REF"
OUTPUT_DIR="$WORK_DIR/output"
OUTPUT_HELPER="$OUTPUT_DIR/llama-server"

usage() {
    echo "Usage: $0 [--ref <llama.cpp-release-or-commit>] [--repo <git-url>] [--from-source]"
    echo ""
    echo "Environment:"
    echo "  LLAMACPP_REF       llama.cpp release tag/commit (default: b11808)"
    echo "  LLAMACPP_REPO      git repository URL"
    echo "  LLAMACPP_ARM64_SHA256 / LLAMACPP_X64_SHA256: required for non-default release refs"
    echo "  UNIVERSAL_ARCHS    CMAKE_OSX_ARCHITECTURES value for --from-source"
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --ref)
            LLAMACPP_REF="$2"
            shift 2
            ;;
        --repo)
            LLAMACPP_REPO="$2"
            shift 2
            ;;
        --from-source)
            FROM_SOURCE=true
            shift
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            usage
            exit 1
            ;;
    esac
done

require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        echo "Missing required command: $1"
        exit 1
    fi
}

find_helper() {
    local directory="$1"
    find "$directory" -type f -name llama-server -print | head -1
}

build_from_source() {
    require_command git
    require_command cmake

    if [ ! -d "$SRC_DIR/.git" ]; then
        git clone --filter=blob:none "$LLAMACPP_REPO" "$SRC_DIR"
    fi

    git -C "$SRC_DIR" fetch --tags --force
    git -C "$SRC_DIR" checkout --force "$LLAMACPP_REF"
    git -C "$SRC_DIR" submodule update --init --recursive

    rm -rf "$BUILD_DIR"
    cmake -S "$SRC_DIR" -B "$BUILD_DIR" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_OSX_ARCHITECTURES="$UNIVERSAL_ARCHS" \
        -DGGML_NATIVE=OFF \
        -DLLAMA_CURL=OFF

    cmake --build "$BUILD_DIR" --config Release --target llama-server --parallel

    local built_helper
    built_helper="$(find_helper "$BUILD_DIR")"
    if [ -z "$built_helper" ]; then
        echo "Could not find built llama-server in $BUILD_DIR"
        exit 1
    fi
    cp -f "$built_helper" "$OUTPUT_HELPER"
}

verify_release_archive() {
    local archive="$1" expected_sha="$2" actual_sha
    if [[ ! "$expected_sha" =~ ^[a-fA-F0-9]{64}$ ]]; then
        echo "A pinned archive SHA-256 is required before extraction: $archive" >&2
        return 1
    fi
    actual_sha="$(shasum -a 256 "$archive" | awk '{print $1}')"
    if [ "$actual_sha" != "$expected_sha" ]; then
        echo "Release archive SHA-256 mismatch: $archive" >&2
        return 1
    fi
}

build_from_release_artifacts() {
    require_command curl
    require_command tar

    local arm_archive="$WORK_DIR/llama-$LLAMACPP_REF-bin-macos-arm64.tar.gz"
    local x64_archive="$WORK_DIR/llama-$LLAMACPP_REF-bin-macos-x64.tar.gz"
    local arm_dir="$WORK_DIR/extract-$LLAMACPP_REF-arm64"
    local x64_dir="$WORK_DIR/extract-$LLAMACPP_REF-x64"
    local arm_url="https://github.com/ggml-org/llama.cpp/releases/download/$LLAMACPP_REF/llama-$LLAMACPP_REF-bin-macos-arm64.tar.gz"
    local x64_url="https://github.com/ggml-org/llama.cpp/releases/download/$LLAMACPP_REF/llama-$LLAMACPP_REF-bin-macos-x64.tar.gz"
    local arm_sha="${LLAMACPP_ARM64_SHA256:-}" x64_sha="${LLAMACPP_X64_SHA256:-}"
    if [ "$LLAMACPP_REF" = "b11808" ]; then
        arm_sha="${arm_sha:-fad1d981cb7255271db900f60ff738f8ed92e36af156575b09df346ecfd53df3}"
        x64_sha="${x64_sha:-ba29ac150b14a480f004c0c435ac4b7a7affc3c22f369fca1c276095d233143d}"
    fi
    if [[ ! "$arm_sha" =~ ^[a-fA-F0-9]{64}$ || ! "$x64_sha" =~ ^[a-fA-F0-9]{64}$ ]]; then
        echo "Set both release archive SHA-256 pins for $LLAMACPP_REF." >&2
        exit 1
    fi

    curl -L --fail -o "$arm_archive" "$arm_url"
    curl -L --fail -o "$x64_archive" "$x64_url"
    verify_release_archive "$arm_archive" "$arm_sha"
    verify_release_archive "$x64_archive" "$x64_sha"

    rm -rf "$arm_dir" "$x64_dir"
    mkdir -p "$arm_dir" "$x64_dir"
    tar -xzf "$arm_archive" -C "$arm_dir"
    tar -xzf "$x64_archive" -C "$x64_dir"

    local arm_helper
    local x64_helper
    arm_helper="$(find_helper "$arm_dir")"
    x64_helper="$(find_helper "$x64_dir")"

    if [ -z "$arm_helper" ] || [ -z "$x64_helper" ]; then
        echo "Could not find llama-server in downloaded release artifacts."
        exit 1
    fi

    lipo -create "$arm_helper" "$x64_helper" -output "$OUTPUT_HELPER"

    # Bundle the helper's companion dylibs as universal so the dynamically-linked llama-server can
    # resolve @rpath/lib*.dylib from its own directory. Real files are lipo'd arm64+x64; symlinks
    # (e.g. libggml.0.dylib -> libggml.0.13.0.dylib) are recreated as symlinks.
    local arm_libdir x64_libdir libpath name
    arm_libdir="$(dirname "$arm_helper")"
    x64_libdir="$(dirname "$x64_helper")"
    for libpath in "$arm_libdir"/*.dylib; do
        name="$(basename "$libpath")"
        if [ -L "$libpath" ]; then
            ln -sf "$(readlink "$libpath")" "$OUTPUT_DIR/$name"
        elif [ -f "$x64_libdir/$name" ]; then
            lipo -create "$libpath" "$x64_libdir/$name" -output "$OUTPUT_DIR/$name"
        else
            cp -f "$libpath" "$OUTPUT_DIR/$name"
        fi
    done
}

require_command lipo
require_command shasum
mkdir -p "$WORK_DIR" "$OUTPUT_DIR"

if [ "$FROM_SOURCE" = true ]; then
    build_from_source
else
    build_from_release_artifacts
fi

chmod 755 "$OUTPUT_HELPER"

ARCHS="$(lipo -archs "$OUTPUT_HELPER")"
if [[ " $ARCHS " != *" arm64 "* || " $ARCHS " != *" x86_64 "* ]]; then
    echo "Built helper is not universal. Found: $ARCHS"
    exit 1
fi

SHA256="$(shasum -a 256 "$OUTPUT_HELPER" | awk '{print $1}')"

echo ""
echo "llama-server built successfully"
echo "Path:   $OUTPUT_HELPER"
echo "Archs:  $ARCHS"
echo "SHA256: $SHA256"
echo ""
echo "Package with:"
echo "./build.sh --release --llamacpp-helper=\"$OUTPUT_HELPER\" --llamacpp-helper-sha256=\"$SHA256\""
