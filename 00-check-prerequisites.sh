#!/bin/bash
# Check Prerequisites for Chromium ARM64 Build

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Parse arguments
AUTO_MODE=false
if [[ "$1" == "--auto" ]]; then
    AUTO_MODE=true
fi

echo "========================================="
echo "Chromium ARM64 Build - Prerequisites Check"
echo "========================================="
echo ""

ERRORS=0
WARNINGS=0

# Check 1: Architecture
echo -n "Checking system architecture... "
ARCH=$(uname -m)
if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then
    echo -e "${GREEN}✓ ARM64 ($ARCH)${NC}"
else
    echo -e "${RED}✗ NOT ARM64 (found: $ARCH)${NC}"
    echo "  This build process is designed for ARM64 systems only."
    ((ERRORS++))
fi

# Check 2: Operating System
echo -n "Checking OS version... "
if [ -f /etc/os-release ]; then
    source /etc/os-release
    if [ "$ID" = "ubuntu" ]; then
        VERSION_NUM=$(echo $VERSION_ID | cut -d'.' -f1)
        if [ "$VERSION_NUM" -ge 22 ]; then
            echo -e "${GREEN}✓ Ubuntu $VERSION_ID${NC}"
        else
            echo -e "${YELLOW}⚠ Ubuntu $VERSION_ID (22.04+ recommended)${NC}"
            ((WARNINGS++))
        fi
    else
        echo -e "${YELLOW}⚠ $PRETTY_NAME (Ubuntu recommended)${NC}"
        ((WARNINGS++))
    fi
else
    echo -e "${YELLOW}⚠ Unable to detect OS version${NC}"
    ((WARNINGS++))
fi

# Check 3: Disk Space
echo -n "Checking available disk space... "
AVAILABLE_GB=$(df -BG . | tail -1 | awk '{print $4}' | sed 's/G//')
if [ "$AVAILABLE_GB" -ge 100 ]; then
    echo -e "${GREEN}✓ ${AVAILABLE_GB}GB available${NC}"
elif [ "$AVAILABLE_GB" -ge 80 ]; then
    echo -e "${YELLOW}⚠ ${AVAILABLE_GB}GB available (100GB+ recommended)${NC}"
    ((WARNINGS++))
else
    echo -e "${RED}✗ Only ${AVAILABLE_GB}GB available (100GB+ required)${NC}"
    ((ERRORS++))
fi

# Check 4: RAM
echo -n "Checking system RAM... "
TOTAL_RAM_GB=$(free -g | grep Mem: | awk '{print $2}')
if [ "$TOTAL_RAM_GB" -ge 32 ]; then
    echo -e "${GREEN}✓ ${TOTAL_RAM_GB}GB RAM${NC}"
elif [ "$TOTAL_RAM_GB" -ge 16 ]; then
    echo -e "${YELLOW}⚠ ${TOTAL_RAM_GB}GB RAM (32GB+ recommended for faster builds)${NC}"
    ((WARNINGS++))
else
    echo -e "${YELLOW}⚠ ${TOTAL_RAM_GB}GB RAM (16GB+ recommended, builds may be slow)${NC}"
    ((WARNINGS++))
fi

# Check 5: CPU cores
echo -n "Checking CPU cores... "
CPU_CORES=$(nproc)
if [ "$CPU_CORES" -ge 16 ]; then
    echo -e "${GREEN}✓ ${CPU_CORES} cores${NC}"
elif [ "$CPU_CORES" -ge 8 ]; then
    echo -e "${YELLOW}⚠ ${CPU_CORES} cores (16+ recommended for faster builds)${NC}"
    ((WARNINGS++))
else
    echo -e "${RED}✗ Only ${CPU_CORES} cores (16+ required for reasonable build times)${NC}"
    ((ERRORS++))
fi

# Check 6: Network connectivity
echo -n "Checking internet connectivity... "
if ping -c 1 -W 2 chromium.googlesource.com &>/dev/null; then
    echo -e "${GREEN}✓ Connected${NC}"
else
    echo -e "${RED}✗ Cannot reach chromium.googlesource.com${NC}"
    ((ERRORS++))
fi

# Check 7: Git configuration
echo -n "Checking Git configuration... "
if ! git config --global user.name >/dev/null 2>&1 || ! git config --global user.email >/dev/null 2>&1; then
    if [[ "$AUTO_MODE" == "true" ]]; then
        echo -e "${YELLOW}⚠ Not configured, setting defaults for auto mode${NC}"
        git config --global user.name "Chromium Builder" 2>/dev/null || true
        git config --global user.email "builder@localhost" 2>/dev/null || true
        echo -e "${GREEN}✓ Git configured with defaults${NC}"
    else
        echo -e "${YELLOW}⚠ Git user configuration required${NC}"
        echo "Git user.name and user.email must be configured for depot_tools to work."
        read -p "Enter your name: " git_name
        read -p "Enter your email: " git_email
        git config --global user.name "$git_name"
        git config --global user.email "$git_email"
        echo -e "${GREEN}✓ Git configured${NC}"
    fi
else
    GIT_NAME=$(git config --global user.name)
    GIT_EMAIL=$(git config --global user.email)
    echo -e "${GREEN}✓ Configured as $GIT_NAME <$GIT_EMAIL>${NC}"
fi

# Summary
echo ""
echo "========================================="
echo "Summary:"
echo "========================================="
if [ $ERRORS -eq 0 ] && [ $WARNINGS -eq 0 ]; then
    echo -e "${GREEN}All checks passed! You're ready to proceed.${NC}"
    echo ""
    echo "Next step: Run ./01-install-dependencies.sh"
    exit 0
elif [ $ERRORS -eq 0 ]; then
    echo -e "${YELLOW}$WARNINGS warning(s) found - you can proceed but may encounter issues.${NC}"
    echo ""
    echo "Next step: Run ./01-install-dependencies.sh"
    exit 0
else
    echo -e "${RED}$ERRORS error(s) and $WARNINGS warning(s) found.${NC}"
    echo "Please resolve the errors before proceeding."
    exit 1
fi
