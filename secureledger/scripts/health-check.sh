#!/bin/bash
# ========================================================================
# SecureLedger++ System Health Check
# ========================================================================

set -e

echo "================================================"
echo "SecureLedger++ - System Health Check"
echo "================================================"

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

pass() {
    echo -e "${GREEN}[✓]${NC} $1"
}

fail() {
    echo -e "${RED}[✗]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[!]${NC} $1"
}

CHECKS_PASSED=0
CHECKS_FAILED=0

# ========================================================================
# Check Prerequisites
# ========================================================================

echo ""
echo "Checking prerequisites..."
echo "----------------------------------------"

if command -v docker &> /dev/null; then
    DOCKER_VERSION=$(docker --version)
    pass "Docker: $DOCKER_VERSION"
    ((CHECKS_PASSED++))
else
    fail "Docker not found"
    ((CHECKS_FAILED++))
fi

if command -v docker-compose &> /dev/null; then
    COMPOSE_VERSION=$(docker-compose --version)
    pass "Docker Compose: $COMPOSE_VERSION"
    ((CHECKS_PASSED++))
else
    fail "Docker Compose not found"
    ((CHECKS_FAILED++))
fi

if command -v node &> /dev/null; then
    NODE_VERSION=$(node --version)
    pass "Node.js: $NODE_VERSION"
    ((CHECKS_PASSED++))
else
    fail "Node.js not found"
    ((CHECKS_FAILED++))
fi

if command -v go &> /dev/null; then
    GO_VERSION=$(go version)
    pass "Go: $GO_VERSION"
    ((CHECKS_PASSED++))
else
    fail "Go not found"
    ((CHECKS_FAILED++))
fi

if command -v python3 &> /dev/null; then
    PYTHON_VERSION=$(python3 --version)
    pass "Python: $PYTHON_VERSION"
    ((CHECKS_PASSED++))
else
    fail "Python not found"
    ((CHECKS_FAILED++))
fi

# ========================================================================
# Check Project Structure
# ========================================================================

echo ""
echo "Checking project structure..."
echo "----------------------------------------"

REQUIRED_DIRS=(
    "chaincode/contracts"
    "dkg/server"
    "abe/cpabe"
    "zk/circuits"
    "dp/oracle"
    "offchain/ipfs"
    "scripts"
    "docs"
    "network"
)

for dir in "${REQUIRED_DIRS[@]}"; do
    if [ -d "$dir" ]; then
        pass "Directory: $dir"
        ((CHECKS_PASSED++))
    else
        fail "Missing directory: $dir"
        ((CHECKS_FAILED++))
    fi
done

# ========================================================================
# Check Configuration Files
# ========================================================================

echo ""
echo "Checking configuration files..."
echo "----------------------------------------"

REQUIRED_FILES=(
    "package.json"
    "go.mod"
    "requirements.txt"
    "docker-compose.yml"
    ".env"
    "README.md"
)

for file in "${REQUIRED_FILES[@]}"; do
    if [ -f "$file" ]; then
        pass "File: $file"
        ((CHECKS_PASSED++))
    else
        fail "Missing file: $file"
        ((CHECKS_FAILED++))
    fi
done

# ========================================================================
# Check Scripts
# ========================================================================

echo ""
echo "Checking scripts..."
echo "----------------------------------------"

SCRIPTS=(
    "scripts/install-dependencies.sh"
    "scripts/start-network.sh"
    "scripts/stop-network.sh"
    "scripts/deploy-chaincode.sh"
)

for script in "${SCRIPTS[@]}"; do
    if [ -f "$script" ] && [ -x "$script" ]; then
        pass "Script: $script (executable)"
        ((CHECKS_PASSED++))
    elif [ -f "$script" ]; then
        warn "Script: $script (not executable)"
        ((CHECKS_PASSED++))
    else
        fail "Missing script: $script"
        ((CHECKS_FAILED++))
    fi
done

# ========================================================================
# Check Docker Services (if running)
# ========================================================================

echo ""
echo "Checking Docker services..."
echo "----------------------------------------"

if docker ps &> /dev/null; then
    SERVICES=(
        "orderer.secureledger.com"
        "peer0.org1.secureledger.com"
        "peer0.org2.secureledger.com"
        "couchdb0"
        "couchdb1"
        "ipfs_node"
        "postgres_db"
    )
    
    for service in "${SERVICES[@]}"; do
        if docker ps --format '{{.Names}}' | grep -q "^${service}$"; then
            pass "Service running: $service"
        else
            warn "Service not running: $service"
        fi
    done
else
    warn "Docker daemon not accessible or services not started"
fi

# ========================================================================
# Check Network Connectivity
# ========================================================================

echo ""
echo "Checking network connectivity..."
echo "----------------------------------------"

PORTS=(
    "5001:IPFS"
    "5432:PostgreSQL"
)

for port_service in "${PORTS[@]}"; do
    PORT="${port_service%%:*}"
    SERVICE="${port_service##*:}"
    
    if lsof -i :$PORT &> /dev/null; then
        pass "$SERVICE listening on port $PORT"
    else
        warn "$SERVICE not listening on port $PORT"
    fi
done

# ========================================================================
# Check Dependencies
# ========================================================================

echo ""
echo "Checking dependencies..."
echo "----------------------------------------"

if [ -d "node_modules" ]; then
    pass "Node.js dependencies installed"
    ((CHECKS_PASSED++))
else
    warn "Node.js dependencies not installed (run: npm install)"
fi

if [ -d "venv" ]; then
    pass "Python virtual environment exists"
    ((CHECKS_PASSED++))
else
    warn "Python virtual environment not created"
fi

if [ -d "network/bin" ]; then
    pass "Fabric binaries installed"
    ((CHECKS_PASSED++))
else
    warn "Fabric binaries not installed (run: ./scripts/install-dependencies.sh)"
fi

# ========================================================================
# Summary
# ========================================================================

echo ""
echo "================================================"
echo "Health Check Summary"
echo "================================================"
echo ""
echo -e "Checks Passed: ${GREEN}$CHECKS_PASSED${NC}"
echo -e "Checks Failed: ${RED}$CHECKS_FAILED${NC}"
echo ""

if [ $CHECKS_FAILED -eq 0 ]; then
    echo -e "${GREEN}System Status: HEALTHY ✓${NC}"
    echo ""
    echo "You can proceed with:"
    echo "  1. Start network: ./scripts/start-network.sh"
    echo "  2. Deploy chaincode: ./scripts/deploy-chaincode.sh"
    exit 0
else
    echo -e "${RED}System Status: ISSUES DETECTED${NC}"
    echo ""
    echo "Please resolve the failed checks above."
    echo "Run: ./scripts/install-dependencies.sh"
    exit 1
fi
