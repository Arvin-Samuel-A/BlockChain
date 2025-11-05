#!/bin/bash
# ========================================================================
# SecureLedger++ Network Shutdown Script
# ========================================================================

set -e

echo "================================================"
echo "SecureLedger++ - Stopping Network"
echo "================================================"

GREEN='\033[0;32m'
NC='\033[0m'

print_status() {
    echo -e "${GREEN}[✓]${NC} $1"
}

# Stop Docker containers
docker-compose down

# Stop chaincode containers
docker rm -f $(docker ps -aq --filter "name=dev-peer") 2>/dev/null || true

print_status "Network stopped"

echo ""
echo "To clean all data, run: ./scripts/clean-network.sh"
