#!/bin/bash
# ========================================================================
# SecureLedger++ Network Startup Script
# ========================================================================
# This script initializes and starts the Hyperledger Fabric network
# ========================================================================

set -e

echo "================================================"
echo "SecureLedger++ - Starting Network"
echo "================================================"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

print_status() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

print_error() {
    echo -e "${RED}[✗]${NC} $1"
}

# ========================================================================
# Load Environment Variables
# ========================================================================

if [ -f ".env" ]; then
    export $(cat .env | grep -v '#' | xargs)
    print_status "Environment variables loaded"
else
    print_error ".env file not found. Run install-dependencies.sh first."
    exit 1
fi

# ========================================================================
# Clean Previous Network (if exists)
# ========================================================================

echo ""
echo "Step 1: Cleaning previous network artifacts..."
echo "----------------------------------------"

# Stop containers
docker-compose down 2>/dev/null || true

# Remove chaincode containers
docker rm -f $(docker ps -aq --filter "name=dev-peer") 2>/dev/null || true

# Remove chaincode images
docker rmi -f $(docker images -q --filter "reference=dev-peer*") 2>/dev/null || true

# Clean volumes
docker volume prune -f

print_status "Previous network cleaned"

# ========================================================================
# Generate Crypto Material
# ========================================================================

echo ""
echo "Step 2: Generating crypto material..."
echo "----------------------------------------"

CRYPTO_CONFIG_DIR=./network/organizations

if [ -d "$CRYPTO_CONFIG_DIR" ]; then
    rm -rf $CRYPTO_CONFIG_DIR
fi

mkdir -p $CRYPTO_CONFIG_DIR/ordererOrganizations
mkdir -p $CRYPTO_CONFIG_DIR/peerOrganizations

# Create crypto-config.yaml
cat > ./network/crypto-config.yaml << 'EOF'
OrdererOrgs:
  - Name: Orderer
    Domain: secureledger.com
    EnableNodeOUs: true
    Specs:
      - Hostname: orderer
        SANS:
          - localhost

PeerOrgs:
  - Name: Org1
    Domain: org1.secureledger.com
    EnableNodeOUs: true
    Template:
      Count: 1
      SANS:
        - localhost
    Users:
      Count: 1

  - Name: Org2
    Domain: org2.secureledger.com
    EnableNodeOUs: true
    Template:
      Count: 1
      SANS:
        - localhost
    Users:
      Count: 1
EOF

# Generate certificates using cryptogen
./network/bin/cryptogen generate --config=./network/crypto-config.yaml --output=$CRYPTO_CONFIG_DIR

print_status "Crypto material generated"

# ========================================================================
# Generate Genesis Block & Channel Tx
# ========================================================================

echo ""
echo "Step 3: Generating genesis block and channel transaction..."
echo "----------------------------------------"

CHANNEL_NAME="secureledger-channel"
CHANNEL_PROFILE="SecureLedgerChannel"

# Create configtx.yaml
cat > ./network/configtx.yaml << EOF
Organizations:
  - &OrdererOrg
      Name: OrdererOrg
      ID: OrdererMSP
      MSPDir: organizations/ordererOrganizations/secureledger.com/msp
      Policies:
        Readers:
          Type: Signature
          Rule: "OR('OrdererMSP.member')"
        Writers:
          Type: Signature
          Rule: "OR('OrdererMSP.member')"
        Admins:
          Type: Signature
          Rule: "OR('OrdererMSP.admin')"
      OrdererEndpoints:
        - orderer.secureledger.com:7050

  - &Org1
      Name: Org1MSP
      ID: Org1MSP
      MSPDir: organizations/peerOrganizations/org1.secureledger.com/msp
      Policies:
        Readers:
          Type: Signature
          Rule: "OR('Org1MSP.admin', 'Org1MSP.peer', 'Org1MSP.client')"
        Writers:
          Type: Signature
          Rule: "OR('Org1MSP.admin', 'Org1MSP.client')"
        Admins:
          Type: Signature
          Rule: "OR('Org1MSP.admin')"
        Endorsement:
          Type: Signature
          Rule: "OR('Org1MSP.peer')"

  - &Org2
      Name: Org2MSP
      ID: Org2MSP
      MSPDir: organizations/peerOrganizations/org2.secureledger.com/msp
      Policies:
        Readers:
          Type: Signature
          Rule: "OR('Org2MSP.admin', 'Org2MSP.peer', 'Org2MSP.client')"
        Writers:
          Type: Signature
          Rule: "OR('Org2MSP.admin', 'Org2MSP.client')"
        Admins:
          Type: Signature
          Rule: "OR('Org2MSP.admin')"
        Endorsement:
          Type: Signature
          Rule: "OR('Org2MSP.peer')"

Capabilities:
  Channel: &ChannelCapabilities
    V2_0: true
  Orderer: &OrdererCapabilities
    V2_0: true
  Application: &ApplicationCapabilities
    V2_0: true

Application: &ApplicationDefaults
  Organizations:
  Policies:
    Readers:
      Type: ImplicitMeta
      Rule: "ANY Readers"
    Writers:
      Type: ImplicitMeta
      Rule: "ANY Writers"
    Admins:
      Type: ImplicitMeta
      Rule: "MAJORITY Admins"
    LifecycleEndorsement:
      Type: ImplicitMeta
      Rule: "MAJORITY Endorsement"
    Endorsement:
      Type: ImplicitMeta
      Rule: "MAJORITY Endorsement"
  Capabilities:
    <<: *ApplicationCapabilities

Orderer: &OrdererDefaults
  OrdererType: etcdraft
  Addresses:
    - orderer.secureledger.com:7050
  EtcdRaft:
    Consenters:
      - Host: orderer.secureledger.com
        Port: 7050
        ClientTLSCert: organizations/ordererOrganizations/secureledger.com/orderers/orderer.secureledger.com/tls/server.crt
        ServerTLSCert: organizations/ordererOrganizations/secureledger.com/orderers/orderer.secureledger.com/tls/server.crt
  BatchTimeout: 2s
  BatchSize:
    MaxMessageCount: 10
    AbsoluteMaxBytes: 99 MB
    PreferredMaxBytes: 512 KB
  Organizations:
  Policies:
    Readers:
      Type: ImplicitMeta
      Rule: "ANY Readers"
    Writers:
      Type: ImplicitMeta
      Rule: "ANY Writers"
    Admins:
      Type: ImplicitMeta
      Rule: "MAJORITY Admins"
    BlockValidation:
      Type: ImplicitMeta
      Rule: "ANY Writers"

Channel: &ChannelDefaults
  Policies:
    Readers:
      Type: ImplicitMeta
      Rule: "ANY Readers"
    Writers:
      Type: ImplicitMeta
      Rule: "ANY Writers"
    Admins:
      Type: ImplicitMeta
      Rule: "MAJORITY Admins"
  Capabilities:
    <<: *ChannelCapabilities

Profiles:
  SecureLedgerGenesis:
    <<: *ChannelDefaults
    Orderer:
      <<: *OrdererDefaults
      Organizations:
        - *OrdererOrg
      Capabilities: *OrdererCapabilities
    Application:
      <<: *ApplicationDefaults
      Organizations:
        - *Org1
        - *Org2
      Capabilities: *ApplicationCapabilities
EOF

export FABRIC_CFG_PATH=${PWD}/network

# Create genesis block
./network/bin/configtxgen -profile SecureLedgerGenesis -channelID system-channel -outputBlock ./network/system-genesis-block/genesis.block

print_status "Genesis block created"

# ========================================================================
# Start Docker Network
# ========================================================================

echo ""
echo "Step 4: Starting Docker containers..."
echo "----------------------------------------"

docker-compose up -d

# Wait for containers to be ready
sleep 10

print_status "Docker containers started"

# ========================================================================
# Create Channel
# ========================================================================

echo ""
echo "Step 5: Creating channel..."
echo "----------------------------------------"

# Set Org1 environment
export CORE_PEER_TLS_ENABLED=true
export CORE_PEER_LOCALMSPID="Org1MSP"
export CORE_PEER_TLS_ROOTCERT_FILE=${PWD}/network/organizations/peerOrganizations/org1.secureledger.com/peers/peer0.org1.secureledger.com/tls/ca.crt
export CORE_PEER_MSPCONFIGPATH=${PWD}/network/organizations/peerOrganizations/org1.secureledger.com/users/Admin@org1.secureledger.com/msp
export CORE_PEER_ADDRESS=localhost:7051

# Create channel transaction
./network/bin/configtxgen -profile SecureLedgerGenesis -outputCreateChannelTx ./network/channel-artifacts/${CHANNEL_NAME}.tx -channelID $CHANNEL_NAME

# Create channel
./network/bin/peer channel create -o localhost:7050 -c $CHANNEL_NAME --ordererTLSHostnameOverride orderer.secureledger.com -f ./network/channel-artifacts/${CHANNEL_NAME}.tx --outputBlock ./network/channel-artifacts/${CHANNEL_NAME}.block --tls --cafile ${PWD}/network/organizations/ordererOrganizations/secureledger.com/orderers/orderer.secureledger.com/msp/tlscacerts/tlsca.secureledger.com-cert.pem

print_status "Channel created: $CHANNEL_NAME"

# ========================================================================
# Join Peers to Channel
# ========================================================================

echo ""
echo "Step 6: Joining peers to channel..."
echo "----------------------------------------"

# Join Org1 peer
./network/bin/peer channel join -b ./network/channel-artifacts/${CHANNEL_NAME}.block

print_status "Org1 peer joined channel"

# Switch to Org2
export CORE_PEER_LOCALMSPID="Org2MSP"
export CORE_PEER_TLS_ROOTCERT_FILE=${PWD}/network/organizations/peerOrganizations/org2.secureledger.com/peers/peer0.org2.secureledger.com/tls/ca.crt
export CORE_PEER_MSPCONFIGPATH=${PWD}/network/organizations/peerOrganizations/org2.secureledger.com/users/Admin@org2.secureledger.com/msp
export CORE_PEER_ADDRESS=localhost:9051

# Join Org2 peer
./network/bin/peer channel join -b ./network/channel-artifacts/${CHANNEL_NAME}.block

print_status "Org2 peer joined channel"

# ========================================================================
# Summary
# ========================================================================

echo ""
echo "================================================"
echo "Network Started Successfully! ✓"
echo "================================================"
echo ""
echo "Network Components:"
echo "  • Channel: $CHANNEL_NAME"
echo "  • Orderer: orderer.secureledger.com:7050"
echo "  • Org1 Peer: peer0.org1.secureledger.com:7051"
echo "  • Org2 Peer: peer0.org2.secureledger.com:9051"
echo "  • CouchDB Org1: localhost:5984"
echo "  • CouchDB Org2: localhost:7984"
echo "  • IPFS: localhost:5001"
echo "  • PostgreSQL: localhost:5432"
echo ""
echo "Next step: Deploy chaincode"
echo "  ./scripts/deploy-chaincode.sh"
echo "================================================"
