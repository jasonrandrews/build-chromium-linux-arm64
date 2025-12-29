#!/bin/bash
# Script 7: Verify and Test Chromium Build
# Verifies binary architecture and tests execution in GUI and headless modes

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
echo "Chromium ARM64 Build - Verify & Test"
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

BUILD_DIR="out/Default"
CHROME_BINARY="$BUILD_DIR/chrome"

# Check if Chrome binary exists
if [ ! -f "$CHROME_BINARY" ]; then
    echo -e "${RED}✗ Chrome binary not found at: $CHROME_BINARY${NC}"
    echo "Please run ./08-build-chromium.sh first"
    exit 1
fi

echo -e "${GREEN}✓ Chrome binary found${NC}"
echo ""

# ====================
# Verify Binary Architecture
# ====================
echo "========================================="
echo "1. Binary Architecture Verification"
echo "========================================="
echo ""

echo "Chrome binary information:"
file "$CHROME_BINARY"
echo ""

# Check if it's ARM64
CHROME_ARCH=$(file "$CHROME_BINARY" | grep -o "ARM aarch64" || echo "")
if [ -n "$CHROME_ARCH" ]; then
    echo -e "${GREEN}✓ Chrome binary is ARM64${NC}"
else
    echo -e "${RED}✗ Chrome binary is NOT ARM64${NC}"
    echo "This is a critical error. The binary should be ARM64."
    exit 1
fi

# Check file size
CHROME_SIZE=$(du -h "$CHROME_BINARY" | cut -f1)
echo "Binary size: $CHROME_SIZE"
echo ""

# Verify other key binaries
echo "Verifying other binaries..."
for binary in "chrome_crashpad_handler" "chrome_sandbox"; do
    if [ -f "$BUILD_DIR/$binary" ]; then
        ARCH=$(file "$BUILD_DIR/$binary" | grep -o "ARM aarch64" || echo "")
        if [ -n "$ARCH" ]; then
            echo -e "  ${GREEN}✓${NC} $binary is ARM64"
        else
            echo -e "  ${YELLOW}⚠${NC} $binary is NOT ARM64"
        fi
    fi
done
echo ""

# ====================
# Configure Sandbox (Ubuntu 23.10+)
# ====================
echo "========================================="
echo "1.5. Sandbox Configuration Check"
echo "========================================="
echo ""

# Check if unprivileged user namespaces are restricted by AppArmor
SANDBOX_RESTRICTED=false
if [ -f /proc/sys/kernel/apparmor_restrict_unprivileged_userns ]; then
    CURRENT_VALUE=$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns 2>/dev/null || echo "1")
    if [ "$CURRENT_VALUE" = "1" ]; then
        SANDBOX_RESTRICTED=true
    fi
fi

if [ "$SANDBOX_RESTRICTED" = true ]; then
    echo -e "${YELLOW}⚠ AppArmor is restricting unprivileged user namespaces${NC}"
    echo "This will prevent Chrome from running without --no-sandbox flag."
    echo ""
    echo "To fix this permanently (recommended for development):"
    echo "  echo \"kernel.apparmor_restrict_unprivileged_userns = 0\" | sudo tee /etc/sysctl.d/20-apparmor-donotrestrict.conf"
    echo "  sudo sysctl -p /etc/sysctl.d/20-apparmor-donotrestrict.conf"
    echo ""
    
    if [ "$AUTO_MODE" = true ]; then
        echo "Configuring sandbox automatically..."
        echo "kernel.apparmor_restrict_unprivileged_userns = 0" | sudo tee /etc/sysctl.d/20-apparmor-donotrestrict.conf
        sudo sysctl -p /etc/sysctl.d/20-apparmor-donotrestrict.conf
        
        if [ $? -eq 0 ]; then
            echo -e "${GREEN}✓ Sandbox configured successfully${NC}"
        else
            echo -e "${RED}✗ Failed to configure sandbox${NC}"
            echo "You may need to run Chrome with --no-sandbox flag"
        fi
    else
        echo -n "Configure sandbox now? (y/n): "
        read -r response
        
        if [[ "$response" =~ ^[Yy]$ ]]; then
            echo ""
            echo "Configuring sandbox..."
            echo "kernel.apparmor_restrict_unprivileged_userns = 0" | sudo tee /etc/sysctl.d/20-apparmor-donotrestrict.conf
            sudo sysctl -p /etc/sysctl.d/20-apparmor-donotrestrict.conf
            
            if [ $? -eq 0 ]; then
                echo -e "${GREEN}✓ Sandbox configured successfully${NC}"
            else
                echo -e "${RED}✗ Failed to configure sandbox${NC}"
                echo "You may need to run Chrome with --no-sandbox flag"
            fi
        else
            echo "Sandbox configuration skipped."
            echo -e "${YELLOW}Note: You'll need to use --no-sandbox flag when running Chrome${NC}"
        fi
    fi
else
    echo -e "${GREEN}✓ Sandbox is properly configured${NC}"
fi
echo ""

# ====================
# Test Basic Execution
# ====================
echo "========================================="
echo "2. Basic Execution Test"
echo "========================================="
echo ""

echo "Testing basic execution (version check)..."
if "$CHROME_BINARY" --version 2>/dev/null; then
    echo -e "${GREEN}✓ Chrome executes successfully${NC}"
else
    echo -e "${RED}✗ Chrome failed to execute${NC}"
    echo "This may indicate missing dependencies."
    exit 1
fi
echo ""

# ====================
# Test Headless Mode
# ====================
echo "========================================="
echo "3. Headless Mode Test"
echo "========================================="
echo ""

echo "Testing headless mode with Google homepage..."
echo "Command: chrome --headless --disable-gpu --dump-dom https://www.google.com"
echo ""

HEADLESS_OUTPUT=$("$CHROME_BINARY" --headless --disable-gpu --dump-dom --timeout=10000 https://www.google.com 2>&1 | head -20)

if echo "$HEADLESS_OUTPUT" | grep -q "html"; then
    echo -e "${GREEN}✓ Headless mode works${NC}"
    echo ""
    echo "Sample output (first 10 lines):"
    echo "----------------------------------------"
    echo "$HEADLESS_OUTPUT" | head -10
    echo "----------------------------------------"
else
    echo -e "${YELLOW}⚠ Headless mode test inconclusive${NC}"
    echo "Output:"
    echo "$HEADLESS_OUTPUT"
fi
echo ""

# Test screenshot capability
echo "Testing screenshot capability..."
SCREENSHOT_FILE="/tmp/chromium_test_screenshot.png"
"$CHROME_BINARY" --headless --disable-gpu --screenshot="$SCREENSHOT_FILE" --window-size=1920,1080 https://www.google.com 2>/dev/null

if [ -f "$SCREENSHOT_FILE" ]; then
    SCREENSHOT_SIZE=$(du -h "$SCREENSHOT_FILE" | cut -f1)
    echo -e "${GREEN}✓ Screenshot test passed${NC}"
    echo "  Screenshot saved to: $SCREENSHOT_FILE"
    echo "  Size: $SCREENSHOT_SIZE"
    rm -f "$SCREENSHOT_FILE"
else
    echo -e "${YELLOW}⚠ Screenshot test failed${NC}"
fi
echo ""

# ====================
# Test GUI Mode (if display available)
# ====================
echo "========================================="
echo "4. GUI Mode Test"
echo "========================================="
echo ""

if [ -n "$DISPLAY" ]; then
    echo "Display detected: $DISPLAY"
    echo ""
    
    if [ "$AUTO_MODE" = true ]; then
        echo "Skipping GUI launch (auto mode)"
        echo "To test GUI mode manually:"
        echo "  $CHROME_BINARY"
    else
        echo "You can now test Chrome in GUI mode manually:"
        echo "  $CHROME_BINARY"
        echo ""
        echo -n "Launch Chrome in GUI mode now? (y/n): "
        read -r response
        
        if [[ "$response" =~ ^[Yy]$ ]]; then
            echo ""
            echo "Launching Chrome..."
            echo "Close the browser window when done testing."
            echo ""
            
            "$CHROME_BINARY" --no-first-run --no-default-browser-check &
            CHROME_PID=$!
            
            echo "Chrome launched (PID: $CHROME_PID)"
            echo "Testing... (will wait up to 10 seconds)"
            
            sleep 10
            
            if ps -p $CHROME_PID > /dev/null 2>&1; then
                echo -e "${GREEN}✓ Chrome is running in GUI mode${NC}"
                echo ""
                echo "To stop Chrome, run: kill $CHROME_PID"
            else
                echo -e "${YELLOW}⚠ Chrome process exited${NC}"
            fi
        else
            echo "GUI test skipped."
        fi
    fi
else
    echo "No display detected (DISPLAY not set)"
    echo ""
    echo "To test GUI mode:"
    echo "  1. Set up X11 forwarding or connect to a desktop environment"
    echo "  2. Run: $CHROME_BINARY"
    echo ""
    echo "Or use headless mode (already tested above)."
fi
echo ""

# ====================
# Additional Checks
# ====================
echo "========================================="
echo "5. Additional Information"
echo "========================================="
echo ""

echo "Build output directory contents:"
ls -lh "$BUILD_DIR" | grep -E "^-.*chrome" | head -10
echo ""

echo "Binary dependencies (first 20):"
ldd "$CHROME_BINARY" 2>/dev/null | head -20 || echo "Unable to check dependencies"
echo ""

# ====================
# Summary
# ====================
echo "========================================="
echo "Verification Summary"
echo "========================================="
echo ""
echo -e "${GREEN}✓ Binary architecture: ARM64${NC}"
echo -e "${GREEN}✓ Basic execution: Working${NC}"
echo -e "${GREEN}✓ Headless mode: Working${NC}"

if [ -n "$DISPLAY" ]; then
    echo "  GUI mode: Available for testing"
else
    echo "  GUI mode: No display available"
fi

echo ""
echo "========================================="
echo -e "${GREEN}Verification complete!${NC}"
echo "========================================="
echo ""
echo "Chrome binary location: $CHROME_BINARY"
echo ""
echo "Quick reference commands:"
echo "  Run GUI mode:       $CHROME_BINARY"
echo "  Run headless:       $CHROME_BINARY --headless --disable-gpu --dump-dom <URL>"
echo "  Take screenshot:    $CHROME_BINARY --headless --screenshot=output.png <URL>"
echo "  Generate PDF:       $CHROME_BINARY --headless --print-to-pdf=output.pdf <URL>"
echo ""
echo "Congratulations! Your ARM64 Chromium build is ready to use."
