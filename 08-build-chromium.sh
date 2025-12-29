#!/bin/bash
# Script 8: Build Chromium
# Executes the build using autoninja (official recommended method)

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

# Script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "========================================="
echo "Chromium ARM64 Build - Build Chromium"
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

# Ensure depot_tools is in PATH
export PATH="$HOME/depot_tools:$PATH"

# Verify autoninja is available
if ! command -v autoninja &> /dev/null; then
    echo -e "${RED}✗ autoninja not found in PATH${NC}"
    echo "Ensure depot_tools is properly set up."
    exit 1
fi

# Build directory
BUILD_DIR="out/Default"

# Verify build is configured
if [ ! -f "$BUILD_DIR/args.gn" ]; then
    echo -e "${RED}✗ Build not configured${NC}"
    echo "Please run ./07-configure-build.sh first"
    exit 1
fi

if [ ! -f "$BUILD_DIR/build.ninja" ]; then
    echo -e "${RED}✗ Ninja build files not found${NC}"
    echo "Please run ./07-configure-build.sh first"
    exit 1
fi

# Show system resources
CPU_COUNT=$(nproc)
TOTAL_RAM_GB=$(free -g | grep Mem: | awk '{print $2}')

echo "System resources:"
echo "  CPU cores: $CPU_COUNT"
echo "  RAM: ${TOTAL_RAM_GB}GB"
echo ""

# Build target
if [ "$AUTO_MODE" = true ]; then
    TARGET="chrome"
    echo "Building target: chrome (auto mode)"
else
    echo "Select build target:"
    echo "  1) chrome - Full Chromium browser (recommended)"
    echo "  2) chrome/test:unit_tests - Build with unit tests"
    echo "  3) all - Build everything"
    echo -n "Choice (1/2/3) [1]: "
    read -r target_choice

    TARGET="chrome"
    case "$target_choice" in
        2) TARGET="chrome/test:unit_tests" ;;
        3) TARGET="all" ;;
        *) TARGET="chrome" ;;
    esac
fi

echo ""
echo "Building with autoninja (auto-optimized parallel jobs)"
echo "  • Automatically calculates optimal -j based on CPU/RAM"
echo ""

NINJA_CMD="autoninja -C $BUILD_DIR $TARGET"

# Estimate build time
echo ""
echo -e "${YELLOW}Build time estimate:${NC}"
echo "  Initial build: 4-12 hours (depending on hardware)"
echo "  Incremental builds: Minutes to hours (depending on changes)"
echo ""

# Warning about disk space
AVAILABLE_GB=$(df -BG . | tail -1 | awk '{print $4}' | sed 's/G//')
echo "Available disk space: ${AVAILABLE_GB}GB"
if [ "$AVAILABLE_GB" -lt 50 ]; then
    echo -e "${YELLOW}⚠ Low disk space warning: 50GB+ recommended${NC}"
fi

echo ""
echo "Build command: $NINJA_CMD"
echo ""

if [ "$AUTO_MODE" = false ]; then
    echo -n "Start build now? (y/n): "
    read -r response

    if [[ ! "$response" =~ ^[Yy]$ ]]; then
        echo "Build cancelled."
        echo ""
        echo "To build manually, run:"
        echo "  cd $CHROMIUM_DIR/src"
        echo "  $NINJA_CMD"
        exit 0
    fi
else
    echo "Starting build (auto mode)..."
fi

# Start the build
echo ""
echo "========================================="
echo "Starting build..."
echo "========================================="
echo ""
echo "Started at: $(date)"
echo ""

# Ensure bindgen can locate libclang and libLLVM runtime deps.
# Include both Chromium LLVM and host LLVM (built for bindgen) in LD_LIBRARY_PATH.
export LD_LIBRARY_PATH="$CHROMIUM_DIR/src/third_party/llvm-build/Release+Asserts/lib:$CHROMIUM_DIR/src/third_party/rust-toolchain-intermediate/llvm-host-install/lib:${LD_LIBRARY_PATH:-}"
export LIBCLANG_PATH="$CHROMIUM_DIR/src/third_party/rust-toolchain/lib"
echo "LD_LIBRARY_PATH=$LD_LIBRARY_PATH"
echo "LIBCLANG_PATH=$LIBCLANG_PATH"

# Ensure libclang symlink exists for bindgen
bash "$SCRIPT_DIR/update-libclang-symlink.sh" || true

START_TIME=$(date +%s)

# Run autoninja with error handling
$NINJA_CMD
BUILD_EXIT_CODE=$?

END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))
HOURS=$((DURATION / 3600))
MINUTES=$(((DURATION % 3600) / 60))
SECONDS=$((DURATION % 60))

echo ""
echo "========================================="

if [ $BUILD_EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}Build completed successfully!${NC}"
    echo "========================================="
    echo ""
    echo "Build time: ${HOURS}h ${MINUTES}m ${SECONDS}s"
    echo "Completed at: $(date)"
    echo ""
    
    # Verify the binary
    if [ -f "$BUILD_DIR/chrome" ]; then
        echo -e "${GREEN}✓ Chrome binary created${NC}"
        echo "Location: $BUILD_DIR/chrome"
        echo "Size: $(du -h "$BUILD_DIR/chrome" | cut -f1)"
        
        # Check architecture
        echo ""
        echo "Verifying binary architecture..."
        file "$BUILD_DIR/chrome"
        
        CHROME_ARCH=$(file "$BUILD_DIR/chrome" | grep -o "ARM aarch64" || echo "")
        if [ -n "$CHROME_ARCH" ]; then
            echo -e "${GREEN}✓ Chrome is ARM64${NC}"
        else
            echo -e "${YELLOW}⚠ Unable to confirm ARM64 architecture${NC}"
        fi
    else
        echo -e "${YELLOW}⚠ Chrome binary not found at expected location${NC}"
    fi
    
    echo ""
    echo "Next step: Run ./09-verify-and-test.sh"
    
else
    echo -e "${RED}Build failed!${NC}"
    echo "========================================="
    echo ""
    echo "Build time before failure: ${HOURS}h ${MINUTES}m ${SECONDS}s"
    echo ""
    echo "Common issues:"
    echo "  • Out of memory: System may have run out of RAM during linking"
    echo "    Solution: Add swap space or set NINJA_PARALLEL_LINK_JOBS=N (N=1-4)"
    echo "  • Missing dependencies: Check error messages for missing packages"
    echo "  • Disk full: Free up space"
    echo "  • Toolchain issues: May need to rebuild toolchains (script 06)"
    echo ""
    echo "To retry the build:"
    echo "  cd $CHROMIUM_DIR/src"
    echo "  autoninja -C $BUILD_DIR $TARGET"
    echo ""
    exit 1
fi
