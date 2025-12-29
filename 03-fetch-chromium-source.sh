#!/bin/bash
# Script 3: Fetch Chromium Source Code
# Uses the official 'fetch chromium' tool, then adjusts .gclient to skip x86_64 prebuilts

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
echo "Chromium ARM64 Build - Fetch Source Code"
echo "========================================="
echo ""

# Check if depot_tools is in PATH
if ! command -v gclient &> /dev/null; then
    echo -e "${RED}✗ 'gclient' command not found${NC}"
    echo "Please run ./02-setup-depot-tools.sh first"
    exit 1
fi

# Verify 'fetch' tool is available
if ! command -v fetch &> /dev/null; then
    echo -e "${RED}✗ 'fetch' command not found${NC}"
    echo "depot_tools may not be fully bootstrapped."
    echo "Try re-running ./02-setup-depot-tools.sh or ensuring depot_tools is up to date."
    exit 1
fi

# Create working directory
CHROMIUM_DIR="$HOME/chromium-src"
echo "Creating working directory: $CHROMIUM_DIR"
mkdir -p "$CHROMIUM_DIR"
cd "$CHROMIUM_DIR"

echo "Working in: $(pwd)"
echo ""

# Check if source already exists
if [ -d "src" ]; then
    if [ "$AUTO_MODE" = true ]; then
        echo -e "${YELLOW}Source directory exists - keeping existing source (auto mode)${NC}"
        echo -e "${GREEN}✓ Source code ready${NC}"
        exit 0
    else
        echo -e "${YELLOW}Source directory already exists${NC}"
        echo -n "Re-fetch source code? This will delete existing source (y/N): "
        read -r response
        if [[ "$response" =~ ^[Yy]$ ]]; then
            echo "Removing existing source..."
            rm -rf src .gclient .gclient_entries
        else
            echo "Using existing source code"
            echo -e "${GREEN}✓ Source code ready${NC}"
            exit 0
        fi
    fi
fi

echo "This will download ~20-30GB of source code."
echo "Estimated time: 30-90 minutes (depending on connection speed)"
echo ""

echo "Preparing to fetch Chromium using the official tool..."
echo "This will create 'src' under: $(pwd)"
echo ""

# Ask about history
if [ "$AUTO_MODE" = true ]; then
    FETCH_ARGS="--no-history"
    echo "Using --no-history for faster download (auto mode)"
else
    echo "Download options:"
    echo "  1) Full history (complete git history, larger download)"
    echo "  2) No history (faster download, no git history)"
    echo -n "Choice (1/2) [2]: "
    read -r history_choice

    FETCH_ARGS=""
    if [ "$history_choice" != "1" ]; then
        FETCH_ARGS="--no-history"
    fi
fi

echo ""
echo "Starting source code fetch (no hooks)..."
echo "Command: fetch --nohooks $FETCH_ARGS chromium"
echo ""

# Fetch the source (creates .gclient and src/, runs sync without hooks)
START_TIME=$(date +%s)
fetch --nohooks $FETCH_ARGS chromium

if [ $? -eq 0 ]; then
    END_TIME=$(date +%s)
    DURATION=$((END_TIME - START_TIME))
    MINUTES=$((DURATION / 60))
    
    echo ""
    echo -e "${GREEN}✓ Source code fetched in ${MINUTES} minutes${NC}"
    
    # Inject ARM64 custom_vars into .gclient to avoid x86_64 prebuilts
    if [ -f ".gclient" ]; then
        if grep -q 'custom_vars' .gclient; then
            # Update existing values
            sed -i 's/\("checkout_clang"\): .*$/\1: False,/' .gclient || true
            sed -i 's/\("checkout_rust"\): .*$/\1: False,/' .gclient || true
        else
            # Insert custom_vars block into the src solution
            sed -i '/"name": "src"/,/}/ {
                /"url":/ a\    "custom_vars": {\n      "checkout_clang": False,\n      "checkout_rust": False,\n    },
            }' .gclient || true
        fi
        echo -e "${GREEN}✓ Configured .gclient to skip x86_64 prebuilts${NC}"
    else
        echo -e "${YELLOW}⚠ .gclient not found after fetch (unexpected)${NC}"
    fi

    # Verify source structure
    if [ -d "src" ] && [ -f "src/content/browser/browser_main.cc" ]; then
        echo -e "${GREEN}✓ Source code structure verified${NC}"
    else
        echo -e "${RED}✗ Source code structure incomplete${NC}"
        exit 1
    fi
    
    echo ""
    echo "Source code location: $(pwd)/src"
    echo "Size: $(du -sh src 2>/dev/null | cut -f1)"
    
else
    echo ""
    echo -e "${RED}✗ Source code fetch failed${NC}"
    echo "Check your internet connection and try again"
    exit 1
fi

echo ""
echo "========================================="
echo -e "${GREEN}Source code fetch complete!${NC}"
echo "========================================="
echo ""
echo "Next step: Run ./04-install-build-deps.sh"
