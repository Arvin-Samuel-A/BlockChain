#!/bin/bash
# ========================================================================
# SecureLedger++ Dependency Installation Script
# ========================================================================
# This script installs all required dependencies for the project
# ========================================================================

set -e

echo "================================================"
echo "SecureLedger++ - Dependency Installation"
echo "================================================"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# ========================================================================
# Function Definitions
# ========================================================================

print_status() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

print_error() {
    echo -e "${RED}[✗]${NC} $1"
}

check_command() {
    if command -v $1 &> /dev/null; then
        print_status "$1 is installed"
        return 0
    else
        print_warning "$1 is NOT installed"
        return 1
    fi
}

# ========================================================================
# Check Prerequisites
# ========================================================================

echo ""
echo "Step 1: Checking prerequisites..."
echo "----------------------------------------"

MISSING_DEPS=0

if ! check_command docker; then
    print_error "Docker is required. Please install from: https://docs.docker.com/get-docker/"
    MISSING_DEPS=1
fi

if ! check_command docker-compose; then
    print_error "Docker Compose is required. Please install from: https://docs.docker.com/compose/install/"
    MISSING_DEPS=1
fi

if ! check_command node; then
    print_error "Node.js is required. Please install from: https://nodejs.org/"
    MISSING_DEPS=1
fi

if ! check_command go; then
    print_error "Go is required. Please install from: https://golang.org/doc/install"
    MISSING_DEPS=1
fi

if ! check_command python3; then
    print_error "Python 3 is required. Please install from: https://www.python.org/downloads/"
    MISSING_DEPS=1
fi

if [ $MISSING_DEPS -eq 1 ]; then
    print_error "Please install missing dependencies and run this script again."
    exit 1
fi

# ========================================================================
# Install Hyperledger Fabric Binaries
# ========================================================================

echo ""
echo "Step 2: Installing Hyperledger Fabric binaries..."
echo "----------------------------------------"

FABRIC_VERSION=2.5.4
CA_VERSION=1.5.7

if [ ! -d "./network/bin" ]; then
    mkdir -p ./network/bin
    mkdir -p ./network/config
    
    print_status "Downloading Fabric binaries..."
    curl -sSL https://bit.ly/2ysbOFE | bash -s -- ${FABRIC_VERSION} ${CA_VERSION} -d -s
    
    # Move binaries to network/bin
    mv bin/* ./network/bin/
    mv config/* ./network/config/
    rmdir bin config
    
    print_status "Fabric binaries installed to ./network/bin"
else
    print_status "Fabric binaries already installed"
fi

# Add to PATH
export PATH=$PATH:$(pwd)/network/bin

# ========================================================================
# Install Node.js Dependencies
# ========================================================================

echo ""
echo "Step 3: Installing Node.js dependencies..."
echo "----------------------------------------"

if [ -f "package.json" ]; then
    npm install
    print_status "Node.js dependencies installed"
else
    print_error "package.json not found"
    exit 1
fi

# ========================================================================
# Install Go Dependencies
# ========================================================================

echo ""
echo "Step 4: Installing Go dependencies..."
echo "----------------------------------------"

if [ -f "go.mod" ]; then
    go mod download
    go mod tidy
    print_status "Go dependencies installed"
else
    print_error "go.mod not found"
    exit 1
fi

# ========================================================================
# Install Python Dependencies
# ========================================================================

echo ""
echo "Step 5: Installing Python dependencies..."
echo "----------------------------------------"

if [ -f "requirements.txt" ]; then
    # Create virtual environment
    if [ ! -d "venv" ]; then
        python3 -m venv venv
        print_status "Python virtual environment created"
    fi
    
    # Activate and install
    source venv/bin/activate
    pip install --upgrade pip
    pip install -r requirements.txt
    print_status "Python dependencies installed"
else
    print_error "requirements.txt not found"
    exit 1
fi

# ========================================================================
# Install Circom & SnarkJS for ZK Proofs
# ========================================================================

echo ""
echo "Step 6: Installing ZK proof tools (Circom & SnarkJS)..."
echo "----------------------------------------"

if ! check_command circom; then
    print_status "Installing Circom..."
    
    # Install Rust (required for Circom)
    if ! check_command rustc; then
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
        source $HOME/.cargo/env
    fi
    
    # Clone and build Circom
    git clone https://github.com/iden3/circom.git /tmp/circom
    cd /tmp/circom
    cargo build --release
    cargo install --path circom
    cd -
    
    print_status "Circom installed"
else
    print_status "Circom already installed"
fi

# Install SnarkJS globally
if ! npm list -g snarkjs &> /dev/null; then
    npm install -g snarkjs
    print_status "SnarkJS installed globally"
else
    print_status "SnarkJS already installed"
fi

# ========================================================================
# Pull Docker Images
# ========================================================================

echo ""
echo "Step 7: Pulling Docker images..."
echo "----------------------------------------"

docker pull hyperledger/fabric-peer:2.5
docker pull hyperledger/fabric-orderer:2.5
docker pull hyperledger/fabric-ca:1.5
docker pull hyperledger/fabric-tools:2.5
docker pull couchdb:3.3
docker pull ipfs/kubo:latest
docker pull postgres:15

print_status "Docker images pulled successfully"

# ========================================================================
# Set Permissions
# ========================================================================

echo ""
echo "Step 8: Setting script permissions..."
echo "----------------------------------------"

chmod +x scripts/*.sh
print_status "Script permissions set"

# ========================================================================
# Create Environment File
# ========================================================================

echo ""
echo "Step 9: Creating environment configuration..."
echo "----------------------------------------"

if [ ! -f ".env" ]; then
    cat > .env << 'EOF'
# ========================================================================
# SecureLedger++ Environment Configuration
# ========================================================================

# Network Configuration
FABRIC_CFG_PATH=./network/config
CORE_PEER_TLS_ENABLED=true

# Organization 1
CORE_PEER_LOCALMSPID=Org1MSP
CORE_PEER_MSPCONFIGPATH=./network/organizations/peerOrganizations/org1.secureledger.com/users/Admin@org1.secureledger.com/msp
CORE_PEER_ADDRESS=localhost:7051

# IPFS Configuration
IPFS_HOST=localhost
IPFS_PORT=5001

# PostgreSQL Configuration
POSTGRES_HOST=localhost
POSTGRES_PORT=5432
POSTGRES_DB=metadata
POSTGRES_USER=secureledger
POSTGRES_PASSWORD=secureledger123

# DKG Configuration
DKG_THRESHOLD=3
DKG_TOTAL_NODES=5
DKG_PORT_BASE=8000

# DP Configuration
DP_EPSILON_DEFAULT=1.0
DP_DELTA_DEFAULT=1e-5

# ZK Configuration
ZK_CIRCUIT_PATH=./zk/circuits
ZK_PROOF_PATH=./zk/proofs

# Logging
LOG_LEVEL=info
EOF
    print_status "Environment file created"
else
    print_status "Environment file already exists"
fi

# ========================================================================
# Summary
# ========================================================================

echo ""
echo "================================================"
echo "Installation Complete! ✓"
echo "================================================"
echo ""
echo "Next steps:"
echo "  1. Review configuration in .env file"
echo "  2. Start the network:    ./scripts/start-network.sh"
echo "  3. Deploy chaincode:     ./scripts/deploy-chaincode.sh"
echo "  4. Run tests:            npm test"
echo ""
echo "For detailed documentation, see: ./docs/"
echo "================================================"
