#!/bin/bash
# Setup depot_tools
# Clones and configures depot_tools for Chromium development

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
echo "Chromium ARM64 Build - Setup depot_tools"
echo "========================================="
echo ""

# Define installation directory
DEPOT_TOOLS_DIR="$HOME/depot_tools"

# Check if depot_tools already exists
if [ -d "$DEPOT_TOOLS_DIR" ]; then
    if [ "$AUTO_MODE" = true ]; then
        echo -e "${YELLOW}depot_tools directory exists - removing for fresh install (auto mode)${NC}"
        rm -rf "$DEPOT_TOOLS_DIR"
    else
        echo -e "${YELLOW}depot_tools directory already exists at $DEPOT_TOOLS_DIR${NC}"
        echo -n "Update existing installation? (y/n): "
        read -r response
        if [[ "$response" =~ ^[Yy]$ ]]; then
            echo "Updating depot_tools..."
            cd "$DEPOT_TOOLS_DIR"
            git pull
        else
            echo "Skipping depot_tools installation."
        fi
    fi
fi

if [ ! -d "$DEPOT_TOOLS_DIR" ]; then
    echo "Cloning depot_tools to $DEPOT_TOOLS_DIR..."
    git clone https://chromium.googlesource.com/chromium/tools/depot_tools.git "$DEPOT_TOOLS_DIR"
fi

# Add depot_tools to PATH
echo ""
echo "Configuring PATH..."

SHELL_RC=""
if [ -n "$BASH_VERSION" ]; then
    SHELL_RC="$HOME/.bashrc"
elif [ -n "$ZSH_VERSION" ]; then
    SHELL_RC="$HOME/.zshrc"
else
    SHELL_RC="$HOME/.profile"
fi

# Check if already in PATH
if echo "$PATH" | grep -q "$DEPOT_TOOLS_DIR"; then
    echo -e "${GREEN}✓ depot_tools already in PATH${NC}"
else
    echo "Adding depot_tools to PATH in $SHELL_RC"
    echo "" >> "$SHELL_RC"
    echo "# Added by Chromium build script" >> "$SHELL_RC"
    echo "export PATH=\"\$HOME/depot_tools:\$PATH\"" >> "$SHELL_RC"
    
    # Also add to current session
    export PATH="$HOME/depot_tools:$PATH"
    
    echo -e "${GREEN}✓ depot_tools added to PATH${NC}"
    echo -e "${YELLOW}Note: You may need to restart your terminal or run: source $SHELL_RC${NC}"
fi

# Ensure depot_tools is in current PATH
export PATH="$HOME/depot_tools:$PATH"

# Verify installation
echo ""
echo "Verifying depot_tools installation..."
if command -v gclient &> /dev/null; then
    echo -e "${GREEN}✓ gclient found${NC}"
    gclient --version
else
    echo -e "${RED}✗ gclient not found in PATH${NC}"
    echo "Please add $DEPOT_TOOLS_DIR to your PATH and try again."
    exit 1
fi

# Verify 'fetch' tool is available
if command -v fetch &> /dev/null; then
    echo -e "${GREEN}✓ fetch found${NC}"
else
    echo -e "${YELLOW}⚠ 'fetch' command not found${NC}"
    echo "depot_tools may not be fully initialized yet, but gclient is present."
    echo "Proceeding — 'fetch' should be available after depot_tools updates during use."
fi

cd "$DEPOT_TOOLS_DIR"

echo ""
echo "========================================="
echo -e "${GREEN}depot_tools setup complete!${NC}"
echo "========================================="
echo ""
echo "Important: Make sure depot_tools is in your PATH:"
echo "  export PATH=\"\$HOME/depot_tools:\$PATH\""
echo ""
echo "Next step: Run ./03-fetch-chromium-source.sh"
