#!/bin/bash
# Script 5: Run Hooks
# Runs gclient runhooks to download binaries and configure toolchains
# This is a CRITICAL step that was missing from the original scripts

set -e

# Get the directory where this script is located (build-scripts directory)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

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
echo "Chromium ARM64 Build - Run Hooks"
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

# Ensure depot_tools is in PATH
export PATH="$HOME/depot_tools:$PATH"

# Verify gclient is available
if ! command -v gclient &> /dev/null; then
    echo -e "${RED}✗ gclient not found in PATH${NC}"
    echo "Please ensure depot_tools is in your PATH"
    exit 1
fi

cd "$CHROMIUM_DIR"
echo "Working in: $(pwd)"
echo ""

echo "This script runs 'gclient runhooks' which is CRITICAL for the build."
echo ""
echo "What gclient runhooks does:"
echo "  • Downloads additional binaries (may include prebuilt tools)"
echo "  • Sets up Python virtual environment and dependencies"
echo "  • Configures toolchains"
echo "  • Runs necessary setup scripts"
echo "  • Generates build configuration files"
echo ""
echo -e "${YELLOW}Important for ARM64:${NC}"
echo "  On ARM64 systems, some x86_64 prebuilt binaries may be downloaded"
echo "  but won't be usable. This is expected and we'll handle it later."
echo ""
echo -e "${YELLOW}This may take 10-30 minutes depending on your connection${NC}"
echo ""

if [ "$AUTO_MODE" = false ]; then
    echo -n "Continue with gclient runhooks? (y/n): "
    read -r response

    if [[ ! "$response" =~ ^[Yy]$ ]]; then
        echo "Cancelled."
        echo ""
        echo "Note: You MUST run gclient runhooks before building."
        echo "You can run it manually with:"
        echo "  cd $CHROMIUM_DIR"
        echo "  gclient runhooks"
        exit 0
    fi
else
    echo "Proceeding with gclient runhooks (auto mode)..."
fi

echo ""
echo "========================================="
echo "Running gclient runhooks..."
echo "========================================="
echo ""

# Run gclient runhooks
gclient runhooks

if [ $? -eq 0 ]; then
    echo ""
    echo -e "${GREEN}✓ Hooks completed successfully${NC}"
    
    # Check for common ARM64 issues
    echo ""
    echo "Checking for ARM64 compatibility issues..."
    
    # Fix Node.js for ARM64 if needed
    if [ -f "src/third_party/node/linux/node-linux-x64/bin/node" ]; then
        NODE_ARCH=$(file src/third_party/node/linux/node-linux-x64/bin/node 2>/dev/null | grep -o "x86-64\|ARM aarch64" || echo "unknown")
        if [[ "$NODE_ARCH" == *"x86-64"* ]]; then
            echo -e "${YELLOW}⚠ Downloaded Node.js is x86_64, replacing with ARM64 version...${NC}"
            "$SCRIPT_DIR/fix-node-arm64.sh"
        fi
    fi
    
    # Check if Clang was downloaded and if it's x86_64
    if [ -f "src/third_party/llvm-build/Release+Asserts/bin/clang" ]; then
        CLANG_ARCH=$(file src/third_party/llvm-build/Release+Asserts/bin/clang 2>/dev/null | grep -o "x86-64\|ARM aarch64" || echo "unknown")
        
        if [[ "$CLANG_ARCH" == *"x86-64"* ]]; then
            echo -e "${YELLOW}⚠ Downloaded Clang is x86_64 (won't work on ARM64)${NC}"
            echo "  This is expected. You will need to build Clang for ARM64 in script 06."
        elif [[ "$CLANG_ARCH" == *"ARM aarch64"* ]]; then
            echo -e "${GREEN}✓ Downloaded Clang is ARM64${NC}"
            echo "  You can skip building Clang in script 06!"
        else
            echo -e "${YELLOW}⚠ Could not determine Clang architecture${NC}"
        fi
    else
        echo -e "${YELLOW}⚠ Clang binary not found in expected location${NC}"
        echo "  Script 06 will build Clang from source."
    fi
    
else
    echo ""
    echo -e "${RED}✗ gclient runhooks failed${NC}"
    echo ""
    echo "Common issues:"
    echo "  • Network problems - retry the command"
    echo "  • Disk space - ensure you have 100GB+ free"
    echo "  • Missing dependencies - check error messages"
    echo ""
    echo "You can retry by running:"
    echo "  cd $CHROMIUM_DIR"
    echo "  gclient runhooks"
    exit 1
fi

echo ""
echo "========================================="
echo -e "${GREEN}Hooks completed!${NC}"
echo "========================================="
echo ""
echo "The Chromium build environment is now configured."
echo ""
# Post-hooks cleanup: remove any x86/x86_64 executables
if [ -f "$SCRIPT_DIR/delete_x86_executables.sh" ]; then
    echo "Scanning for x86/x86_64 executables before cleanup..."
    pushd "$CHROMIUM_DIR/src" > /dev/null
    PRE_COUNT=$(find . -type f -executable -exec file {} \; | grep -E "ELF.*(x86-64|80386)" | wc -l)
    echo "Found $PRE_COUNT x86 executables before cleanup."

    # Set a log path inside the checkout for auditing
    LOG_DIR="$CHROMIUM_DIR/src/.logs"
    mkdir -p "$LOG_DIR"
    export X86_PURGE_LOG="$LOG_DIR/deleted_x86_bins.txt"

    echo "Purging x86/x86_64 executables..."
    bash "$SCRIPT_DIR/delete_x86_executables.sh"

    POST_COUNT=$(find . -type f -executable -exec file {} \; | grep -E "ELF.*(x86-64|80386)" | wc -l)
    echo "Remaining x86 executables after cleanup: $POST_COUNT"
    echo "Deleted paths log: $X86_PURGE_LOG"
    popd > /dev/null
else
    echo -e "${YELLOW}⚠ delete_x86_executables.sh not found; skipping x86 purge${NC}"
fi

echo "Next step: Run ./06-build-toolchains.sh"
