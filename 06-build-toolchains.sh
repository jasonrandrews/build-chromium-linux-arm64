#!/bin/bash
# Script 6: Build Toolchains from Source for ARM64
# Builds Clang and optionally Rust from source since we skipped x86_64 prebuilts

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Parse arguments
AUTO_MODE=false
if [[ "$1" == "--auto" ]]; then
    AUTO_MODE=true
fi

# Set SCRIPT_DIR first before any cd commands
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "========================================="
echo "Chromium ARM64 Build - Build Toolchains"
echo "========================================="
echo ""

# Find Chromium source directory
CHROMIUM_DIR="$HOME/chromium-src"
if [ ! -d "$CHROMIUM_DIR/src" ]; then
    echo -e "${YELLOW}Chromium source not found at $CHROMIUM_DIR/src${NC}"
    echo -n "Enter path to Chromium source directory: "
    read -r custom_dir
    CHROMIUM_DIR="${custom_dir/#\~/$HOME}"
    
    if [ ! -d "$CHROMIUM_DIR/src" ]; then
        echo -e "${RED}✗ Source directory not found: $CHROMIUM_DIR/src${NC}"
        exit 1
    fi
fi

cd "$CHROMIUM_DIR/src"
echo "Working in: $(pwd)"
echo ""

# Apply ARM64 patches if needed
echo "Applying ARM64 patches..."

# Apply the patch file if it hasn't been applied yet
if grep -q "base_cmake_args.append('-DCMAKE_SYSROOT=' + sysroot_arm64)" tools/clang/scripts/build.py; then
    echo "Applying arm64-clang-build.patch..."
    if [ -f "$SCRIPT_DIR/arm64-clang-build.patch" ]; then
        patch -p1 < "$SCRIPT_DIR/arm64-clang-build.patch"
        if [ $? -ne 0 ]; then
            echo -e "${RED}✗ Failed to apply patch${NC}"
            echo "Attempting to continue anyway..."
        fi
    else
        echo -e "${YELLOW}⚠ Patch file not found, applying manual fixes...${NC}"
        # Fallback: Apply minimal critical patch manually
        sed -i 's/base_cmake_args.append.*DCMAKE_SYSROOT.*sysroot_arm64.*/pass  # Native ARM64 build, no sysroot needed/' tools/clang/scripts/build.py
    fi
fi

# Apply bootstrap targets patch
if ! grep -q "Need AArch64 for native ARM64 Linux builds" tools/clang/scripts/build.py; then
    echo "Applying arm64-bootstrap-targets.patch..."
    if [ -f "$SCRIPT_DIR/arm64-bootstrap-targets.patch" ]; then
        patch -p1 < "$SCRIPT_DIR/arm64-bootstrap-targets.patch"
        if [ $? -ne 0 ]; then
            echo -e "${RED}✗ Failed to apply bootstrap targets patch${NC}"
            echo "Attempting to continue anyway..."
        fi
    fi
fi

# Patch 2: Make libxml2 error non-fatal in config-ix.cmake
#if grep -q 'message(FATAL_ERROR "Failed to configure libxml2")' third_party/llvm/llvm/cmake/config-ix.cmake 2>/dev/null; then
#    echo "Patching config-ix.cmake to skip libxml2 fatal error..."
#    sed -i 's/message(FATAL_ERROR "Failed to configure libxml2")/message(WARNING "libxml2 test failed but continuing (ARM64 workaround)")\n      set(HAVE_LIBXML2 1)/' third_party/llvm/llvm/cmake/config-ix.cmake
#fi


echo ""

HOST_ARCH=$(uname -m 2>/dev/null || echo unknown)
echo "Host architecture detected: $HOST_ARCH"
if [ "$HOST_ARCH" != "aarch64" ] && [ "$HOST_ARCH" != "arm64" ]; then
    echo -e "${YELLOW}WARNING: Host is not ARM64 (reported: $HOST_ARCH)${NC}"
    echo "This script is intended for native ARM64 builds."
    echo -n "Continue anyway? (y/N): "
    read -r response
    if [[ ! "$response" =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi

echo ""
echo "This script builds toolchains from source for ARM64 native compilation."
echo "Since we configured .gclient to skip x86_64 prebuilts, we need to build:"
echo "  1. Clang compiler (required)"
echo "  2. Rust toolchain (optional)"
echo ""

# ====================
# Build Clang
# ====================
echo "========================================="
echo "Building Clang from Source"
echo "========================================="
echo ""

CLANG_PATH="third_party/llvm-build/Release+Asserts/bin/clang"

# Check if Clang already exists and is ARM64
if [ -f "$CLANG_PATH" ] || [ -L "$CLANG_PATH" ]; then
    echo "Found existing Clang at: $CLANG_PATH"
    CLANG_FILE_OUTPUT=$(file -L "$CLANG_PATH" 2>/dev/null || echo "")
    echo "Clang file output: $CLANG_FILE_OUTPUT"
    
    if echo "$CLANG_FILE_OUTPUT" | grep -q "ARM aarch64"; then
        if [ "$AUTO_MODE" = true ]; then
            echo -e "${GREEN}✓ Existing Clang is ARM64 - using existing (auto mode)${NC}"
            SKIP_CLANG=true
        else
            echo -e "${GREEN}✓ Existing Clang is already ARM64${NC}"
            echo -n "Rebuild Clang anyway? (y/N): "
            read -r response
            if [[ ! "$response" =~ ^[Yy]$ ]]; then
                echo "Skipping Clang build"
                SKIP_CLANG=true
            fi
        fi
    else
        echo -e "${YELLOW}⚠ Existing Clang is not ARM64, will rebuild${NC}"
        rm -rf third_party/llvm-build
    fi
fi

if [ "$SKIP_CLANG" != "true" ]; then
    echo ""
    echo "Building Clang for ARM64..."
    echo "Command: python3 tools/clang/scripts/build.py --without-android --without-fuchsia"
    echo ""
    echo -e "${YELLOW}This will take 2-4 hours depending on hardware${NC}"
    echo "The build will:"
    echo "  - Compile LLVM/Clang from source"
    echo "  - Skip Android and Fuchsia targets (faster build)"
    echo "  - Create ARM64-native binaries"
    echo ""
    
    if [ "$AUTO_MODE" = false ]; then
        echo -n "Proceed with Clang build? (Y/n): "
        read -r response
        
        if [[ "$response" =~ ^[Nn]$ ]]; then
            echo -e "${RED}✗ Clang build is required${NC}"
            echo "Cannot proceed without Clang toolchain."
            exit 1
        fi
    else
        echo "Proceeding with Clang build (auto mode)..."
    fi
    
    echo ""
    echo "Starting Clang build..."
    
    # Remove x86_64 pinned-clang if it exists (can't run on ARM64)
    if [ -d "third_party/llvm-build-tools/pinned-clang" ]; then
        echo "Removing x86_64 pinned-clang..."
        rm -rf third_party/llvm-build-tools/pinned-clang
    fi
    
    START_TIME=$(date +%s)
    
    # Use system cmake instead of downloading x86_64 cmake
    export CHROMIUM_BUILDTOOLS_PATH=/usr
    
    python3 tools/clang/scripts/build.py --without-android --without-fuchsia --use-system-cmake --with-ml-inliner-model="" --bootstrap --host-cc=/usr/bin/clang --host-cxx=/usr/bin/clang++
    
    if [ $? -eq 0 ]; then
        END_TIME=$(date +%s)
        DURATION=$((END_TIME - START_TIME))
        HOURS=$((DURATION / 3600))
        MINUTES=$(((DURATION % 3600) / 60))
        
        echo ""
        echo -e "${GREEN}✓ Clang build completed in ${HOURS}h ${MINUTES}m${NC}"
        
        # Verify the built Clang
        if [ -f "$CLANG_PATH" ] || [ -L "$CLANG_PATH" ]; then
            echo ""
            echo "Verifying built Clang:"
            # Follow symlinks with -L flag
            file -L "$CLANG_PATH"
            
            if file -L "$CLANG_PATH" | grep -q "ARM aarch64"; then
                echo -e "${GREEN}✓ Built Clang is ARM64-native${NC}"
            else
                echo -e "${RED}✗ Built Clang is not ARM64${NC}"
                exit 1
            fi
        else
            echo -e "${RED}✗ Clang binary not found after build${NC}"
            exit 1
        fi
    else
        echo ""
        echo -e "${RED}✗ Clang build failed${NC}"
        exit 1
    fi
fi

# ====================
# Build Rust (Required)
# ====================
echo ""
echo "========================================="
echo "Building Rust Toolchain"
echo "========================================="
echo ""

# Apply ARM64 Rust patch
if [ -f "$SCRIPT_DIR/arm64-rust-build.patch" ]; then
    if ! grep -q "elif platform.machine() in \['aarch64', 'arm64'\]:" tools/rust/build_rust.py; then
        echo "Applying arm64-rust-build.patch..."
        patch -p1 < "$SCRIPT_DIR/arm64-rust-build.patch"
        if [ $? -ne 0 ]; then
            echo -e "${RED}✗ Failed to apply Rust patch${NC}"
            exit 1
        fi
    else
        echo "Rust patch already applied"
    fi
else
    echo -e "${RED}✗ arm64-rust-build.patch not found${NC}"
    exit 1
fi


# Check if Rust build script exists
if [ ! -f "tools/rust/build_rust.py" ]; then
    echo -e "${RED}✗ Rust build script not found${NC}"
    echo "Cannot continue without Rust support"
    exit 1
fi

echo "Building Rust toolchain from source..."
echo "Command: python3 tools/rust/build_rust.py"
echo ""
echo -e "${YELLOW}This will take 1-2 hours${NC}"
echo ""

START_TIME=$(date +%s)

# Remove existing Rust toolchain if it's x86_64
if [ -d "third_party/rust-toolchain" ]; then
    SAMPLE_RUST_BIN=$(find third_party/rust-toolchain -type f -name rustc -maxdepth 3 2>/dev/null | head -1)
    if [ -n "$SAMPLE_RUST_BIN" ] && file "$SAMPLE_RUST_BIN" | grep -q "x86-64"; then
        echo "Removing existing x86_64 rust-toolchain"
        rm -rf third_party/rust-toolchain
    fi
fi

# Use system cmake instead of downloading x86_64 cmake
export CHROMIUM_BUILDTOOLS_PATH=/usr

# Build a separate host LLVM with shared libclang for Rust/bindgen
HOST_LLVM_BUILD_DIR="third_party/rust-toolchain-intermediate/llvm-host-build"
HOST_LLVM_INSTALL_DIR="third_party/rust-toolchain-intermediate/llvm-host-install"

if [ -f "$HOST_LLVM_INSTALL_DIR/lib/libclang.so" ] || [ -f "$HOST_LLVM_INSTALL_DIR/lib/libclang.so.22" ]; then
    if [ "$AUTO_MODE" = true ]; then
        echo "Host LLVM with libclang.so already exists - skipping rebuild (auto mode)"
        SKIP_HOST_LLVM=true
    else
        echo "Host LLVM with libclang.so already exists"
        echo -n "Rebuild host LLVM for Rust? (y/N): "
        read -r response
        if [[ ! "$response" =~ ^[Yy]$ ]]; then
            echo "Skipping host LLVM build"
            SKIP_HOST_LLVM=true
        else
            rm -rf "$HOST_LLVM_BUILD_DIR" "$HOST_LLVM_INSTALL_DIR"
        fi
    fi
fi

if [ "${SKIP_HOST_LLVM:-}" != "true" ]; then
    echo ""
    echo "Building host LLVM with shared libclang for Rust/bindgen..."
    echo "This is a separate, minimal LLVM build for bindgen's libclang dependency."
    echo ""
    
    mkdir -p "$HOST_LLVM_BUILD_DIR" "$HOST_LLVM_INSTALL_DIR"
    cd "$HOST_LLVM_BUILD_DIR"
    
    # Configure minimal LLVM with shared libclang
    cmake -GNinja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$(pwd)/../llvm-host-install" \
        -DLLVM_ENABLE_PROJECTS="clang" \
        -DLLVM_TARGETS_TO_BUILD="AArch64" \
        -DLLVM_ENABLE_TERMINFO=OFF \
        -DLLVM_ENABLE_ZLIB=OFF \
        -DLLVM_ENABLE_Z3_SOLVER=OFF \
        -DCLANG_ENABLE_STATIC_ANALYZER=OFF \
        -DCLANG_ENABLE_ARCMT=OFF \
        -DCLANG_PLUGIN_SUPPORT=OFF \
        -DLIBCLANG_BUILD_STATIC=ON \
        -DBUILD_SHARED_LIBS=OFF \
        -DLLVM_BUILD_LLVM_DYLIB=ON \
        -DLLVM_LINK_LLVM_DYLIB=ON \
        ../../llvm/llvm
    
    if [ $? -ne 0 ]; then
        echo -e "${RED}✗ CMake configuration failed for host LLVM${NC}"
        cd "$CHROMIUM_DIR/src"
        exit 1
    fi
    
    # Build and install libclang and minimal tools
    ninja -j16 libclang llvm-config clang
    if [ $? -ne 0 ]; then
        echo -e "${RED}✗ Host LLVM build failed${NC}"
        cd "$CHROMIUM_DIR/src"
        exit 1
    fi
    
    ninja install
    if [ $? -ne 0 ]; then
        echo -e "${RED}✗ Host LLVM install failed${NC}"
        cd "$CHROMIUM_DIR/src"
        exit 1
    fi
    
    cd "$CHROMIUM_DIR/src"
    
    # Verify libclang.so was built
    if [ -f "$HOST_LLVM_INSTALL_DIR/lib/libclang.so" ] || [ -f "$HOST_LLVM_INSTALL_DIR/lib/libclang.so.22" ]; then
        echo -e "${GREEN}✓ Host LLVM with libclang.so built successfully${NC}"
        ls -lh "$HOST_LLVM_INSTALL_DIR/lib/libclang.so"* || true
    else
        echo -e "${RED}✗ libclang.so not found after host LLVM build${NC}"
        exit 1
    fi
fi

python3 tools/rust/build_rust.py

if [ $? -eq 0 ]; then
    END_TIME=$(date +%s)
    DURATION=$((END_TIME - START_TIME))
    HOURS=$((DURATION / 3600))
    MINUTES=$(((DURATION % 3600) / 60))
    
    echo ""
    echo -e "${GREEN}✓ Rust build completed in ${HOURS}h ${MINUTES}m${NC}"
    echo "enable_rust" > /tmp/chromium_rust_config
    
    # Verify Rust binaries
    RUSTC_PATH=$(find third_party/rust-toolchain -name rustc -type f 2>/dev/null | head -1)
    if [ -n "$RUSTC_PATH" ]; then
        echo ""
        echo "Verifying built Rust:"
        file "$RUSTC_PATH"
        
        if file "$RUSTC_PATH" | grep -q "ARM aarch64"; then
            echo -e "${GREEN}✓ Built Rust is ARM64-native${NC}"
        else
            echo -e "${YELLOW}⚠ Built Rust architecture unclear, but build succeeded${NC}"
        fi
    fi
else
    echo ""
    echo -e "${RED}✗ Rust build failed${NC}"
    exit 1
fi

# ====================
# Build bindgen binary
# ====================
echo ""
echo "========================================="
echo "Building bindgen (Rust)"
echo "========================================="
echo ""

# Determine rust-toolchain bin directory
BINDIR="third_party/rust-toolchain/bin"
if [ ! -d "$BINDIR" ]; then
    echo -e "${RED}✗ Rust bin dir not found: $BINDIR${NC}"
    echo "Rust toolchain must be built before bindgen."
    exit 1
fi

# Ensure rustc and cargo exist
if [ ! -x "$BINDIR/rustc" ]; then
    echo -e "${RED}✗ rustc not found at $BINDIR/rustc${NC}"
    echo "Rust build may have failed; cannot build bindgen."
    exit 1
fi
if [ ! -x "$BINDIR/cargo" ]; then
    echo -e "${RED}✗ cargo not found at $BINDIR/cargo${NC}"
    echo "Rust build may have failed; cannot build bindgen."
    exit 1
fi

# Point bindgen at libclang from the host LLVM we built
export LIBCLANG_PATH="$HOST_LLVM_INSTALL_DIR/lib"

# Ensure our built toolchain is used by cargo
export PATH="$BINDIR:$PATH"
export RUSTC="$BINDIR/rustc"
export CARGO="$BINDIR/cargo"

# Use cargo from our built toolchain to install bindgen-cli
echo "Building bindgen with LIBCLANG_PATH=$LIBCLANG_PATH"
$CARGO install bindgen-cli --root "$BINDIR" --force

if [ $? -ne 0 ]; then
    echo -e "${RED}✗ Failed to build/install bindgen${NC}"
    echo "Hint: verify libclang.so is present in $LIBCLANG_PATH"
    ls -l "$LIBCLANG_PATH" 2>/dev/null || true
    exit 1
fi

# Some cargo versions put binaries in bin/ under the root; ensure expected path
if [ -x "$BINDIR/bin/bindgen" ]; then
    # Move to rust-toolchain/bin/bindgen if cargo created nested bin directory
    if [ ! -e "$BINDIR/bindgen" ]; then
        mv "$BINDIR/bin/bindgen" "$BINDIR/bindgen"
    fi
fi

if [ -x "$BINDIR/bindgen" ]; then
    echo -e "${GREEN}✓ bindgen installed at $BINDIR/bindgen${NC}"
    file "$BINDIR/bindgen" || true
else
    echo -e "${RED}✗ bindgen binary not found after install${NC}"
    exit 1
fi

# ====================
# Summary
# ====================
echo ""
echo "========================================="
echo -e "${GREEN}Toolchain Build Complete!${NC}"
echo "========================================="
echo ""

echo "Summary:"
if [ -f "$CLANG_PATH" ]; then
    echo -e "  Clang: ${GREEN}✓ Built and verified${NC}"
else
    echo -e "  Clang: ${RED}✗ Missing${NC}"
fi

if [ -f "/tmp/chromium_rust_config" ]; then
    RUST_STATUS=$(cat /tmp/chromium_rust_config)
    if [ "$RUST_STATUS" = "enable_rust" ]; then
        echo -e "  Rust: ${GREEN}✓ Built and enabled${NC}"
    fi
else
    echo -e "  Rust: ${RED}✗ Missing${NC}"
fi

echo ""
echo "Toolchain locations:"
echo "  Clang: third_party/llvm-build/Release+Asserts/"
if [ "$RUST_STATUS" = "enable_rust" ]; then
    echo "  Rust: third_party/rust-toolchain/"
fi

echo ""
echo "Next step: Run ./07-configure-build.sh"
