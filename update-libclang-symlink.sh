#!/bin/bash
set -e

CHROMIUM_DIR="${CHROMIUM_DIR:-$HOME/chromium-src}"
LLVM_LIB_DIR="$CHROMIUM_DIR/src/third_party/llvm-build/Release+Asserts/lib"
LIBCLANG_SO="$LLVM_LIB_DIR/libclang.so"
ALT_LIBCLANG_SO="$LLVM_LIB_DIR/libclang.so.22"
# Fallback: host LLVM built specifically for bindgen (from 06-build-toolchains.sh)
HOST_LLVM_LIB_DIR="$CHROMIUM_DIR/src/third_party/rust-toolchain-intermediate/llvm-host-install/lib"
HOST_LIBCLANG_SO="$HOST_LLVM_LIB_DIR/libclang.so"
HOST_ALT_LIBCLANG_SO="$HOST_LLVM_LIB_DIR/libclang.so.22"
RUST_TOOLCHAIN_LIB_DIR="$CHROMIUM_DIR/src/third_party/rust-toolchain/lib"
SYMLINK_PATH="$RUST_TOOLCHAIN_LIB_DIR/libclang.so"

echo "Updating libclang.so symlink..."

# Ensure destination directory exists
mkdir -p "$RUST_TOOLCHAIN_LIB_DIR"

# Locate libclang shared library (prefer Chromium LLVM, then host LLVM fallback)
if [ -f "$LIBCLANG_SO" ]; then
    SRC_LIBCLANG="$LIBCLANG_SO"
    REL_TARGET="../../llvm-build/Release+Asserts/lib/$(basename "$SRC_LIBCLANG")"
elif [ -f "$ALT_LIBCLANG_SO" ]; then
    SRC_LIBCLANG="$ALT_LIBCLANG_SO"
    REL_TARGET="../../llvm-build/Release+Asserts/lib/$(basename "$SRC_LIBCLANG")"
elif [ -f "$HOST_LIBCLANG_SO" ]; then
    SRC_LIBCLANG="$HOST_LIBCLANG_SO"
    REL_TARGET="../../rust-toolchain-intermediate/llvm-host-install/lib/$(basename "$SRC_LIBCLANG")"
elif [ -f "$HOST_ALT_LIBCLANG_SO" ]; then
    SRC_LIBCLANG="$HOST_ALT_LIBCLANG_SO"
    REL_TARGET="../../rust-toolchain-intermediate/llvm-host-install/lib/$(basename "$SRC_LIBCLANG")"
else
    echo "ERROR: libclang shared library not found in:"
    echo "  - $LLVM_LIB_DIR"
    echo "  - $HOST_LLVM_LIB_DIR"
    ls -l "$LLVM_LIB_DIR" || true
    ls -l "$HOST_LLVM_LIB_DIR" || true
    echo "Make sure either Chromium LLVM or host LLVM with libclang is built"
    exit 1
fi

# Remove old symlink if exists
if [ -L "$SYMLINK_PATH" ]; then
    echo "Removing old symlink..."
    rm "$SYMLINK_PATH"
fi

echo "Creating symlink to Chromium-built libclang ($SRC_LIBCLANG)..."

# Remove stale regular file if present
if [ -f "$SYMLINK_PATH" ] && [ ! -L "$SYMLINK_PATH" ]; then
    rm -f "$SYMLINK_PATH"
fi

# Create new symlink pointing to the actual library (relative path set above)
ln -s "$REL_TARGET" "$SYMLINK_PATH"

# Verify
if [ -L "$SYMLINK_PATH" ]; then
    echo "✓ Symlink created successfully:"
    ls -l "$SYMLINK_PATH"
    echo "Ensuring ld path includes LLVM libs for runtime..."
    echo "LLVM lib dir: $LLVM_LIB_DIR"

    # If libclang comes from host LLVM, also provide libLLVM*.so in rust-toolchain/lib
    case "$REL_TARGET" in
        *rust-toolchain-intermediate/llvm-host-install/lib/*)
            echo "Detected host LLVM libclang; linking libLLVM*.so into rust-toolchain/lib"
            for f in "$HOST_LLVM_LIB_DIR"/libLLVM.so*; do
                if [ -e "$f" ]; then
                    base=$(basename "$f")
                    if [ ! -e "$RUST_TOOLCHAIN_LIB_DIR/$base" ]; then
                        ln -s "../../rust-toolchain-intermediate/llvm-host-install/lib/$base" "$RUST_TOOLCHAIN_LIB_DIR/$base"
                        echo "Linked $base"
                    fi
                fi
            done
            ;;
    esac
else
    echo "ERROR: Failed to create symlink"
    exit 1
fi
