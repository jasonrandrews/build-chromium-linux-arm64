#!/bin/bash
# Install Minimal Prerequisites
# Installs only the minimal packages needed to fetch Chromium source
# Full dependencies will be installed AFTER fetch using Chromium's official script

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "========================================="
echo "Chromium ARM64 Build - Install Minimal Prerequisites"
echo "========================================="
echo ""

echo "This script installs only the minimal packages needed to fetch source code."
echo "The full build dependencies will be installed later using Chromium's official"
echo "install-build-deps.sh script (after fetching the source)."
echo ""

# Check if running as root
if [ "$EUID" -ne 0 ]; then 
    echo -e "${YELLOW}This script needs sudo privileges to install packages.${NC}"
    echo "You may be prompted for your password."
    echo ""
fi

# Update package lists
echo "Updating package lists..."
sudo apt-get update

# Install minimal prerequisites
echo ""
echo "Installing minimal prerequisites for source fetch..."
echo ""

# Minimal packages needed to fetch source code
PACKAGES=(
    git
    curl
    cmake
    clang
    lld
    python3
    python-is-python3
    lsb-release
)

sudo apt-get install -y "${PACKAGES[@]}"

if [ $? -eq 0 ]; then
    echo ""
    echo -e "${GREEN}✓ Minimal prerequisites installed successfully${NC}"
else
    echo ""
    echo -e "${RED}✗ Failed to install prerequisites${NC}"
    exit 1
fi

# Verify installations
echo ""
echo "Verifying installations..."
for cmd in git curl python3 lsb_release; do
    if command -v $cmd &> /dev/null; then
        echo -e "  ${GREEN}✓${NC} $cmd"
    else
        echo -e "  ${RED}✗${NC} $cmd not found"
    fi
done

echo ""
echo "========================================="
echo -e "${GREEN}Minimal prerequisites installed!${NC}"
echo "========================================="
echo ""
echo "Installed packages:"
echo "  • git - Version control"
echo "  • curl - Download tool"
echo "  • python3 - Required by depot_tools"
echo "  • lsb-release - OS detection"
echo ""
echo ""
echo "Next step: Run ./02-setup-depot-tools.sh"
