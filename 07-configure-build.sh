#!/bin/bash
# Script 7: Configure Build with GN
# Sets up GN arguments for ARM64 native compilation with source-built toolchains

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

echo "========================================="
echo "Chromium ARM64 Build - Configure Build"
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

# Apply Rust version check patch if using system Rust
if command -v rustc &> /dev/null && [ -f "build/config/compiler/BUILD.gn" ]; then
    if ! grep -q "ARM64 workaround: Skip version check when using system Rust" build/config/compiler/BUILD.gn; then
        echo "Patching Rust version check for system Rust compatibility..."
        sed -i '/_expected_rust_revision = "\$_py_revision-\$_py_subrevision"/,/rustc_revision.*but update_rust.py expected/ {
            s/^      _expected_rust_revision/      # ARM64 workaround: Skip version check when using system Rust\n      # _expected_rust_revision/
            s/^      assert(/      # assert(/
            s/^          filter_include/      #     filter_include/
            s/^                         \[ "\*-\$_expected_rust_revision-\*" \])/      #                    [ "*-$_expected_rust_revision-*" ])/
            s/^          "rustc_revision/      #     "rustc_revision/
        }' build/config/compiler/BUILD.gn
        echo -e "${GREEN}✓ Rust version check patched${NC}"
    fi
fi
echo ""

# Ensure depot_tools is in PATH
export PATH="$HOME/depot_tools:$PATH"

# Check if gn is available
if ! command -v gn &> /dev/null; then
    echo -e "${RED}✗ gn not found in PATH${NC}"
    echo "Make sure depot_tools is properly installed and in PATH"
    exit 1
fi

# Verify toolchains are built
CLANG_PATH="third_party/llvm-build/Release+Asserts/bin/clang"
if [ ! -f "$CLANG_PATH" ]; then
    echo -e "${RED}✗ Clang not found at $CLANG_PATH${NC}"
    echo "Please run ./06-build-toolchains.sh first"
    exit 1
fi

# Verify Clang is ARM64
if ! file -L "$CLANG_PATH" | grep -q "ARM aarch64"; then
    echo -e "${RED}✗ Clang is not ARM64-native${NC}"
    echo "Please rebuild toolchains with ./06-build-toolchains.sh"
    exit 1
fi

echo -e "${GREEN}✓ ARM64 Clang toolchain verified${NC}"

# Check Rust configuration
RUST_ENABLED="false"
RUST_BINDINGS=""

BUILT_RUSTC="third_party/rust-toolchain/bin/rustc"
if [ -f "$BUILT_RUSTC" ] || [ -L "$BUILT_RUSTC" ]; then
    RUSTC_VERSION=$($BUILT_RUSTC --version 2>/dev/null || echo "unknown")
    echo -e "${GREEN}✓ Built Rust toolchain detected: $RUSTC_VERSION${NC}"
    RUST_ENABLED="true"
elif [ -f "/tmp/chromium_rust_config" ]; then
    RUST_STATUS=$(cat /tmp/chromium_rust_config)
    if [ "$RUST_STATUS" = "enabled" ]; then
        RUST_ENABLED="true"
    fi
    echo -e "${YELLOW}Rust status from previous toolchain build: $RUST_STATUS${NC}"
else
    echo -e "${YELLOW}Rust toolchain not detected; continuing with Rust disabled${NC}"
fi

# Build output directory
BUILD_DIR="out/Default"
echo ""
echo "Build configuration will be created in: $BUILD_DIR"
echo ""

# Ask about build type
if [ "$AUTO_MODE" = true ]; then
    IS_COMPONENT_BUILD="true"
    echo "Using component build (auto mode)"
else
    echo "Select build type:"
    echo "  1) Component build (faster incremental builds, recommended for development)"
    echo "  2) Non-component build (slower builds, closer to release)"
    echo -n "Choice (1/2) [1]: "
    read -r build_type

    IS_COMPONENT_BUILD="true"
    if [ "$build_type" = "2" ]; then
        IS_COMPONENT_BUILD="false"
    fi
fi

# Ask about optimization level
if [ "$AUTO_MODE" = true ]; then
    IS_DEBUG="false"
    IS_OFFICIAL_BUILD="false"
    SYMBOL_LEVEL="1"
    echo "Using RelWithDebInfo optimization (auto mode)"
else
    echo ""
    echo "Select optimization level:"
    echo "  1) Debug (no optimization, full symbols, easiest to debug)"
    echo "  2) Release (full optimization, minimal symbols, faster binary)"
    echo "  3) RelWithDebInfo (optimized with some debug info, balanced)"
    echo -n "Choice (1/2/3) [3]: "
    read -r opt_level

    IS_DEBUG="false"
    IS_OFFICIAL_BUILD="false"
    SYMBOL_LEVEL="1"

    case "$opt_level" in
        1)
            IS_DEBUG="true"
            SYMBOL_LEVEL="2"
            ;;
        2)
            IS_OFFICIAL_BUILD="true"
            SYMBOL_LEVEL="0"
            ;;
        *)
            # Default: RelWithDebInfo
            IS_DEBUG="false"
            SYMBOL_LEVEL="1"
            ;;
    esac
fi

# Create args.gn file
echo ""
echo "Creating GN arguments..."

mkdir -p "$BUILD_DIR"

cat > "$BUILD_DIR/args.gn" << EOF
# ARM64 Native Build Configuration
# Generated by configure-build-new.sh
# Uses source-built toolchains

# Target Architecture - ARM64 native build
target_cpu = "arm64"
host_cpu = "arm64"

# Build Type
is_component_build = $IS_COMPONENT_BUILD
is_debug = $IS_DEBUG
is_official_build = $IS_OFFICIAL_BUILD
symbol_level = $SYMBOL_LEVEL

# Toolchain Configuration
# Use our source-built Clang (automatically detected from third_party/llvm-build)
use_custom_libcxx = true

# Rust configuration
enable_rust = $RUST_ENABLED
$RUST_BINDINGS
# Skip Rust version check when using system Rust
rust_prebuilt_stdlib = false
skip_rust_revision_check = true

# Disable features not supported on ARM64
enable_nacl = false

# Build optimizations
use_goma = false
use_remoteexec = false

# Reduce memory usage during linking
use_thin_lto = false

# Disable proprietary codecs (can be enabled if you have proper licensing)
proprietary_codecs = false
ffmpeg_branding = "Chromium"

# Additional recommended settings for ARM64 builds
treat_warnings_as_errors = false

# Optional: Use system libraries where available (uncomment if desired)
# use_system_freetype = true
# use_system_harfbuzz = true
# use_system_libpng = true
# use_system_zlib = true

# Optional: Disable tests to speed up build (uncomment if desired)
# enable_chrome_browsertests = false
# enable_chrome_unittests = false
EOF

echo -e "${GREEN}✓ GN args.gn created${NC}"
echo ""

# Show the configuration
echo "Configuration contents:"
echo "----------------------------------------"
cat "$BUILD_DIR/args.gn"
echo "----------------------------------------"
echo ""

# Run gn gen to generate build files
echo "Generating build files with 'gn gen'..."
echo "This verifies the configuration and creates Ninja build files."
echo ""

gn gen "$BUILD_DIR"

if [ $? -eq 0 ]; then
    echo ""
    echo -e "${GREEN}✓ Build files generated successfully${NC}"
    
    # Show some build info
    echo ""
    echo "Build configuration summary:"
    gn args "$BUILD_DIR" --list --short | grep -E "target_cpu|host_cpu|is_component_build|is_debug|enable_rust" || true
    
    # Verify toolchain paths
    echo ""
    echo "Toolchain verification:"
    echo "  Clang: $(file "$CLANG_PATH" | cut -d: -f2-)"
    
    if [ "$RUST_ENABLED" = "true" ]; then
        RUSTC_PATH=$(find third_party/rust-toolchain -name rustc -type f 2>/dev/null | head -1)
        if [ -n "$RUSTC_PATH" ]; then
            echo "  Rust: $(file "$RUSTC_PATH" | cut -d: -f2-)"
        fi
    fi
    
else
    echo ""
    echo -e "${RED}✗ Failed to generate build files${NC}"
    echo "Check the error messages above."
    echo "You can manually edit: $BUILD_DIR/args.gn"
    exit 1
fi

echo ""
echo "========================================="
echo -e "${GREEN}Build configuration complete!${NC}"
echo "========================================="
echo ""
echo "Build directory: $BUILD_DIR"
echo "Configuration file: $BUILD_DIR/args.gn"
echo ""
echo "To modify configuration later:"
echo "  gn args $BUILD_DIR"
echo ""
echo "Next step: Run ./08-build-chromium.sh"
