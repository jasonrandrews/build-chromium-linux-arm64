#!/bin/bash
# Script 4: Install Build Dependencies (Official)
# Uses Chromium's official install-build-deps.sh script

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
echo "Chromium ARM64 Build - Install Build Dependencies"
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
        echo "Please run ./03-fetch-chromium-source.sh first"
        exit 1
    fi
fi

cd "$CHROMIUM_DIR/src"
echo "Working in: $(pwd)"
echo ""

# Check if install-build-deps.sh exists
if [ ! -f "build/install-build-deps.sh" ]; then
    echo -e "${RED}✗ build/install-build-deps.sh not found${NC}"
    echo "This script should exist in the Chromium source tree."
    echo "Please verify your source checkout is complete."
    exit 1
fi

echo "This script will run Chromium's official dependency installer:"
echo "  build/install-build-deps.sh"
echo ""
echo "This script knows exactly which packages Chromium needs and will:"
echo "  • Install build tools (gcc, g++, etc.)"
echo "  • Install all required libraries"
echo "  • Configure system settings if needed"
echo ""
echo -e "${YELLOW}Note: You may be prompted for your sudo password${NC}"
echo ""

if [ "$AUTO_MODE" = false ]; then
    echo -n "Continue? (y/n): "
    read -r response

    if [[ ! "$response" =~ ^[Yy]$ ]]; then
        echo "Installation cancelled."
        exit 0
    fi
else
    echo "Proceeding with installation (auto mode)..."
fi

echo ""
echo "========================================="
echo "Running build/install-build-deps.sh"
echo "========================================="
echo ""

# Run the official install script
# Note: Using --unsupported flag for Ubuntu 25.10+ (newer than 24.04)
# Note: On ARM64, we might need --no-arm flag for some distros
# but on native ARM64 Ubuntu it should work without it

./build/install-build-deps.sh --unsupported

if [ $? -eq 0 ]; then
    echo ""
    echo -e "${GREEN}✓ Build dependencies installed successfully${NC}"
else
    echo ""
    if [ "$AUTO_MODE" = true ]; then
        echo -e "${RED}✗ Installation failed${NC}"
        echo "Please check the error messages and install missing packages manually."
        exit 1
    fi
    
    echo -e "${YELLOW}⚠ Install script completed with warnings or errors${NC}"
    echo ""
    echo "If the script failed because of ARM-specific packages:"
    echo "  Try running: ./build/install-build-deps.sh --unsupported --no-arm"
    echo ""
    echo -n "Try with --no-arm flag? (y/n): "
    read -r retry
    
    if [[ "$retry" =~ ^[Yy]$ ]]; then
        echo ""
        echo "Retrying with --no-arm flag..."
        ./build/install-build-deps.sh --unsupported --no-arm
        
        if [ $? -eq 0 ]; then
            echo ""
            echo -e "${GREEN}✓ Build dependencies installed successfully${NC}"
        else
            echo ""
            echo -e "${RED}✗ Installation failed${NC}"
            echo "Please check the error messages and install missing packages manually."
            exit 1
        fi
    fi
fi

echo ""
echo "========================================="
echo -e "${GREEN}Build dependencies installation complete!${NC}"
echo "========================================="
echo ""
echo "Next step: Run ./05-run-hooks.sh"
