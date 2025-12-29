#!/bin/bash
# Master Script: Chromium ARM64 Build Orchestrator
# Guides users through the complete build process step by step

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

# Parse arguments
AUTO_MODE=false
if [[ "$1" == "--auto" ]]; then
    AUTO_MODE=true
elif [[ "$1" == "--help" ]] || [[ "$1" == "-h" ]]; then
    echo "Usage: $0 [--auto]"
    echo ""
    echo "Options:"
    echo "  --auto    Run all steps automatically without prompts"
    echo "            Uses default choices for all questions"
    echo ""
    echo "Defaults in auto mode:"
    echo "  - Fresh install depot_tools (delete if exists)"
    echo "  - Keep existing source (skip if exists)"
    echo "  - No git history (faster)"
    echo "  - Use existing ARM64 Clang (skip rebuild)"
    echo "  - Component build, release optimization"
    echo "  - Build 'chrome' target"
    echo "  - Skip GUI launch"
    exit 0
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo -e "${BOLD}=========================================${NC}"
echo -e "${BOLD}Chromium ARM64 Build - Master Script${NC}"
echo -e "${BOLD}=========================================${NC}"
echo ""
echo "This script will guide you through building Chromium natively"
echo "on ARM64 Ubuntu 24.04 in a step-by-step process."
echo ""
echo "The build process consists of 10 steps:"
echo "  0. Check prerequisites"
echo "  1. Install minimal system dependencies"
echo "  2. Setup depot_tools"
echo "  3. Fetch Chromium source code (using official 'fetch' tool)"
echo "  4. Install build dependencies (using Chromium's official script)"
echo "  5. Run hooks (download binaries and configure)"
echo "  6. Build/configure toolchains for ARM64"
echo "  7. Configure build with GN"
echo "  8. Build Chromium with autoninja"
echo "  9. Verify and test the build"
echo ""
echo -e "${YELLOW}Total time required: 6-15 hours (mostly compilation)${NC}"
echo -e "${YELLOW}Disk space required: 100GB+${NC}"
echo ""

# Function to run a script and check status
run_step() {
    local step_num=$1
    local step_name=$2
    local script_name=$3
    
    echo ""
    echo -e "${BLUE}=========================================${NC}"
    echo -e "${BLUE}Step $step_num: $step_name${NC}"
    echo -e "${BLUE}=========================================${NC}"
    echo ""
    
    local script_path="$SCRIPT_DIR/$script_name"
    
    if [ ! -f "$script_path" ]; then
        echo -e "${RED}✗ Script not found: $script_path${NC}"
        return 1
    fi
    
    # Make executable
    chmod +x "$script_path"
    
    # Run the script with --auto flag if in auto mode
    if [ "$AUTO_MODE" = true ]; then
        if bash "$script_path" --auto; then
            echo ""
            echo -e "${GREEN}✓ Step $step_num completed successfully${NC}"
            return 0
        else
            echo ""
            echo -e "${RED}✗ Step $step_num failed${NC}"
            return 1
        fi
    else
        if bash "$script_path"; then
            echo ""
            echo -e "${GREEN}✓ Step $step_num completed successfully${NC}"
            return 0
        else
            echo ""
            echo -e "${RED}✗ Step $step_num failed${NC}"
            return 1
        fi
    fi
}

# Function to prompt user to continue
prompt_continue() {
    local next_step=$1
    
    if [ "$AUTO_MODE" = true ]; then
        return 0
    fi
    
    echo ""
    echo -n "Continue to step $next_step? (y/n/q to quit): "
    read -r response
    
    case "$response" in
        [Yy]*)
            return 0
            ;;
        [Qq]*)
            echo ""
            echo "Build process stopped by user."
            echo "You can resume by running this script again."
            exit 0
            ;;
        *)
            echo ""
            echo "Skipping to next step..."
            return 0
            ;;
    esac
}

# Main execution flow
main() {
    if [ "$AUTO_MODE" = false ]; then
        echo -n "Start the build process? (y/n): "
        read -r response
        
        if [[ ! "$response" =~ ^[Yy]$ ]]; then
            echo "Build process cancelled."
            exit 0
        fi
    else
        echo "Starting automated build process..."
        echo ""
    fi
    
    # Step 0: Prerequisites
    if run_step 0 "Check Prerequisites" "00-check-prerequisites.sh"; then
        prompt_continue 1
    else
        echo -e "${RED}Prerequisites check failed. Please resolve issues and try again.${NC}"
        exit 1
    fi
    
    # Step 1: Install Minimal Dependencies
    if run_step 1 "Install Minimal Dependencies" "01-install-dependencies.sh"; then
        prompt_continue 2
    else
        echo -e "${RED}Failed to install dependencies.${NC}"
        exit 1
    fi
    
    # Step 2: Setup depot_tools
    if run_step 2 "Setup depot_tools" "02-setup-depot-tools.sh"; then
        # Ensure depot_tools is in PATH for subsequent steps
        export PATH="$HOME/depot_tools:$PATH"
        prompt_continue 3
    else
        echo -e "${RED}Failed to setup depot_tools.${NC}"
        exit 1
    fi
    
    # Step 3: Fetch Source
    if run_step 3 "Fetch Chromium Source" "03-fetch-chromium-source.sh"; then
        prompt_continue 4
    else
        echo -e "${RED}Failed to fetch source code.${NC}"
        exit 1
    fi
    
    # Step 4: Install Build Dependencies
    if run_step 4 "Install Build Dependencies" "04-install-build-deps.sh"; then
        prompt_continue 5
    else
        echo -e "${RED}Failed to install build dependencies.${NC}"
        exit 1
    fi
    
    # Step 5: Run Hooks
    if run_step 5 "Run Hooks" "05-run-hooks.sh"; then
        prompt_continue 6
    else
        echo -e "${RED}Failed to run hooks.${NC}"
        exit 1
    fi
    
    # Step 6: Check Toolchain
    if run_step 6 "Build and Configure Toolchains" "06-build-toolchains.sh"; then
        prompt_continue 7
    else
        echo -e "${RED}Failed to configure toolchain.${NC}"
        exit 1
    fi
    
    # Step 7: Configure Build
    if run_step 7 "Configure Build" "07-configure-build.sh"; then
        prompt_continue 8
    else
        echo -e "${RED}Failed to configure build.${NC}"
        exit 1
    fi
    
    # Step 8: Build Chromium
    echo ""
    echo -e "${YELLOW}=========================================${NC}"
    echo -e "${YELLOW}WARNING: The next step will take 4-12 hours${NC}"
    echo -e "${YELLOW}=========================================${NC}"
    echo ""
    
    if run_step 8 "Build Chromium" "08-build-chromium.sh"; then
        prompt_continue 9
    else
        echo -e "${RED}Build failed.${NC}"
        echo ""
        echo "You can retry the build by running:"
        echo "  ./08-build-chromium.sh"
        exit 1
    fi
    
    # Step 9: Verify and Test
    if run_step 9 "Verify and Test" "09-verify-and-test.sh"; then
        echo ""
        echo -e "${GREEN}=========================================${NC}"
        echo -e "${GREEN}ALL STEPS COMPLETED SUCCESSFULLY!${NC}"
        echo -e "${GREEN}=========================================${NC}"
        echo ""
        echo "Chromium has been built successfully for ARM64."
        echo "The binary is ready to use."
    else
        echo -e "${YELLOW}Verification completed with warnings.${NC}"
        echo "The build may still be usable."
    fi
}

# Run main function
main
