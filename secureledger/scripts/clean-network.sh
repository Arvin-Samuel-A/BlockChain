#!/bin/bash
# ========================================================================
# SecureLedger++ Network Cleanup Script
# ========================================================================

set -e

echo "================================================"
echo "SecureLedger++ - Cleaning Network"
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

print_warning "This will remove all network data and artifacts!"
read -p "Are you sure? (yes/no): " confirmation

if [ "$confirmation" != "yes" ]; then
    echo "Cleanup cancelled."
    exit 0
fi

# Stop network
docker-compose down -v

# Remove all containers
docker rm -f $(docker ps -aq --filter "name=secureledger") 2>/dev/null || true
docker rm -f $(docker ps -aq --filter "name=dev-peer") 2>/dev/null || true

# Remove chaincode images
docker rmi -f $(docker images -q --filter "reference=dev-peer*") 2>/dev/null || true

# Remove volumes
docker volume prune -f

# Remove network artifacts
rm -rf ./network/organizations
rm -rf ./network/system-genesis-block
rm -rf ./network/channel-artifacts
mkdir -p ./network/channel-artifacts
mkdir -p ./network/system-genesis-block

print_status "Network cleaned successfully"
echo ""
echo "To restart the network, run: ./scripts/start-network.sh"
