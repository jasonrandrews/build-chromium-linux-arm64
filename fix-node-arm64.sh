#!/bin/bash
set -e

CHROMIUM_DIR="${CHROMIUM_DIR:-$HOME/chromium-src}"
NODE_DIR="$CHROMIUM_DIR/src/third_party/node/linux"
NODE_VERSION="v24.12.0"

cd "$NODE_DIR"

echo "Downloading Node.js $NODE_VERSION for ARM64..."
wget -q --show-progress -O node-linux-arm64.tar.gz \
    "https://nodejs.org/dist/$NODE_VERSION/node-$NODE_VERSION-linux-arm64.tar.gz"

echo "Extracting..."
rm -rf node-linux-x64
tar xzf node-linux-arm64.tar.gz
mv "node-$NODE_VERSION-linux-arm64" node-linux-x64

echo "✓ Node.js $(node-linux-x64/bin/node --version) installed"
file node-linux-x64/bin/node | grep -q "ARM aarch64" && echo "✓ Architecture: ARM64"
