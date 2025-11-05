#!/bin/bash
# ========================================================================
# SecureLedger++ Chaincode Deployment Script
# ========================================================================

set -e

echo "================================================"
echo "SecureLedger++ - Deploying Chaincode"
echo "================================================"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

print_status() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

# Configuration
CHANNEL_NAME="secureledger-channel"
CC_NAME="secureledger"
CC_VERSION="1.0"
CC_SEQUENCE=1
CC_SRC_PATH="./chaincode/contracts"
CC_RUNTIME_LANGUAGE="golang"
CC_SRC_LANGUAGE="go"

export FABRIC_CFG_PATH=${PWD}/network
export PATH=${PWD}/network/bin:$PATH

# ========================================================================
# Package Chaincode
# ========================================================================

echo ""
echo "Step 1: Packaging chaincode..."
echo "----------------------------------------"

# Create chaincode package directory
mkdir -p ./network/chaincode-packages

cd chaincode/contracts

# Initialize go module if not exists
if [ ! -f "go.mod" ]; then
    go mod init github.com/vit/secureledger/chaincode
    go mod tidy
fi

cd ../..

# Package chaincode
peer lifecycle chaincode package ./network/chaincode-packages/${CC_NAME}.tar.gz \
  --path ${CC_SRC_PATH} \
  --lang ${CC_RUNTIME_LANGUAGE} \
  --label ${CC_NAME}_${CC_VERSION}

print_status "Chaincode packaged"

# ========================================================================
# Install on Org1 Peer
# ========================================================================

echo ""
echo "Step 2: Installing chaincode on Org1..."
echo "----------------------------------------"

export CORE_PEER_TLS_ENABLED=true
export CORE_PEER_LOCALMSPID="Org1MSP"
export CORE_PEER_TLS_ROOTCERT_FILE=${PWD}/network/organizations/peerOrganizations/org1.secureledger.com/peers/peer0.org1.secureledger.com/tls/ca.crt
export CORE_PEER_MSPCONFIGPATH=${PWD}/network/organizations/peerOrganizations/org1.secureledger.com/users/Admin@org1.secureledger.com/msp
export CORE_PEER_ADDRESS=localhost:7051

peer lifecycle chaincode install ./network/chaincode-packages/${CC_NAME}.tar.gz

print_status "Chaincode installed on Org1"

# Get package ID
CC_PACKAGE_ID=$(peer lifecycle chaincode queryinstalled --output json | jq -r ".installed_chaincodes[] | select(.label==\"${CC_NAME}_${CC_VERSION}\") | .package_id")

echo "Package ID: $CC_PACKAGE_ID"

# ========================================================================
# Install on Org2 Peer
# ========================================================================

echo ""
echo "Step 3: Installing chaincode on Org2..."
echo "----------------------------------------"

export CORE_PEER_LOCALMSPID="Org2MSP"
export CORE_PEER_TLS_ROOTCERT_FILE=${PWD}/network/organizations/peerOrganizations/org2.secureledger.com/peers/peer0.org2.secureledger.com/tls/ca.crt
export CORE_PEER_MSPCONFIGPATH=${PWD}/network/organizations/peerOrganizations/org2.secureledger.com/users/Admin@org2.secureledger.com/msp
export CORE_PEER_ADDRESS=localhost:9051

peer lifecycle chaincode install ./network/chaincode-packages/${CC_NAME}.tar.gz

print_status "Chaincode installed on Org2"

# ========================================================================
# Approve for Org1
# ========================================================================

echo ""
echo "Step 4: Approving chaincode for Org1..."
echo "----------------------------------------"

export CORE_PEER_LOCALMSPID="Org1MSP"
export CORE_PEER_MSPCONFIGPATH=${PWD}/network/organizations/peerOrganizations/org1.secureledger.com/users/Admin@org1.secureledger.com/msp
export CORE_PEER_TLS_ROOTCERT_FILE=${PWD}/network/organizations/peerOrganizations/org1.secureledger.com/peers/peer0.org1.secureledger.com/tls/ca.crt
export CORE_PEER_ADDRESS=localhost:7051

peer lifecycle chaincode approveformyorg \
  -o localhost:7050 \
  --ordererTLSHostnameOverride orderer.secureledger.com \
  --channelID $CHANNEL_NAME \
  --name $CC_NAME \
  --version $CC_VERSION \
  --package-id $CC_PACKAGE_ID \
  --sequence $CC_SEQUENCE \
  --tls \
  --cafile ${PWD}/network/organizations/ordererOrganizations/secureledger.com/orderers/orderer.secureledger.com/msp/tlscacerts/tlsca.secureledger.com-cert.pem

print_status "Chaincode approved for Org1"

# ========================================================================
# Approve for Org2
# ========================================================================

echo ""
echo "Step 5: Approving chaincode for Org2..."
echo "----------------------------------------"

export CORE_PEER_LOCALMSPID="Org2MSP"
export CORE_PEER_MSPCONFIGPATH=${PWD}/network/organizations/peerOrganizations/org2.secureledger.com/users/Admin@org2.secureledger.com/msp
export CORE_PEER_TLS_ROOTCERT_FILE=${PWD}/network/organizations/peerOrganizations/org2.secureledger.com/peers/peer0.org2.secureledger.com/tls/ca.crt
export CORE_PEER_ADDRESS=localhost:9051

peer lifecycle chaincode approveformyorg \
  -o localhost:7050 \
  --ordererTLSHostnameOverride orderer.secureledger.com \
  --channelID $CHANNEL_NAME \
  --name $CC_NAME \
  --version $CC_VERSION \
  --package-id $CC_PACKAGE_ID \
  --sequence $CC_SEQUENCE \
  --tls \
  --cafile ${PWD}/network/organizations/ordererOrganizations/secureledger.com/orderers/orderer.secureledger.com/msp/tlscacerts/tlsca.secureledger.com-cert.pem

print_status "Chaincode approved for Org2"

# ========================================================================
# Check Commit Readiness
# ========================================================================

echo ""
echo "Step 6: Checking commit readiness..."
echo "----------------------------------------"

peer lifecycle chaincode checkcommitreadiness \
  --channelID $CHANNEL_NAME \
  --name $CC_NAME \
  --version $CC_VERSION \
  --sequence $CC_SEQUENCE \
  --tls \
  --cafile ${PWD}/network/organizations/ordererOrganizations/secureledger.com/orderers/orderer.secureledger.com/msp/tlscacerts/tlsca.secureledger.com-cert.pem \
  --output json

# ========================================================================
# Commit Chaincode
# ========================================================================

echo ""
echo "Step 7: Committing chaincode..."
echo "----------------------------------------"

peer lifecycle chaincode commit \
  -o localhost:7050 \
  --ordererTLSHostnameOverride orderer.secureledger.com \
  --channelID $CHANNEL_NAME \
  --name $CC_NAME \
  --version $CC_VERSION \
  --sequence $CC_SEQUENCE \
  --tls \
  --cafile ${PWD}/network/organizations/ordererOrganizations/secureledger.com/orderers/orderer.secureledger.com/msp/tlscacerts/tlsca.secureledger.com-cert.pem \
  --peerAddresses localhost:7051 \
  --tlsRootCertFiles ${PWD}/network/organizations/peerOrganizations/org1.secureledger.com/peers/peer0.org1.secureledger.com/tls/ca.crt \
  --peerAddresses localhost:9051 \
  --tlsRootCertFiles ${PWD}/network/organizations/peerOrganizations/org2.secureledger.com/peers/peer0.org2.secureledger.com/tls/ca.crt

print_status "Chaincode committed"

# ========================================================================
# Query Committed
# ========================================================================

echo ""
echo "Step 8: Verifying deployment..."
echo "----------------------------------------"

peer lifecycle chaincode querycommitted --channelID $CHANNEL_NAME --name $CC_NAME

print_status "Chaincode deployed successfully"

# ========================================================================
# Summary
# ========================================================================

echo ""
echo "================================================"
echo "Chaincode Deployed Successfully! ✓"
echo "================================================"
echo ""
echo "Chaincode Details:"
echo "  • Name: $CC_NAME"
echo "  • Version: $CC_VERSION"
echo "  • Channel: $CHANNEL_NAME"
echo "  • Package ID: $CC_PACKAGE_ID"
echo ""
echo "You can now invoke chaincode functions!"
echo "================================================"
