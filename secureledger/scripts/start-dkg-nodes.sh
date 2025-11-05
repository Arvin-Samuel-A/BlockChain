#!/bin/bash
# ========================================================================
# SecureLedger++ - Start DKG Nodes
# ========================================================================

set -e

echo "================================================"
echo "SecureLedger++ - Starting DKG Nodes"
echo "================================================"

GREEN='\033[0;32m'
NC='\033[0m'

print_status() {
    echo -e "${GREEN}[✓]${NC} $1"
}

# Load environment
if [ -f ".env" ]; then
    export $(cat .env | grep -v '#' | xargs)
fi

DKG_THRESHOLD=${DKG_THRESHOLD:-3}
DKG_TOTAL_NODES=${DKG_TOTAL_NODES:-5}
DKG_PORT_BASE=${DKG_PORT_BASE:-8000}

echo "Configuration:"
echo "  Threshold: $DKG_THRESHOLD"
echo "  Total Nodes: $DKG_TOTAL_NODES"
echo "  Port Base: $DKG_PORT_BASE"
echo ""

# Create logs directory
mkdir -p logs/dkg

# Start DKG nodes
for i in $(seq 0 $(($DKG_TOTAL_NODES - 1))); do
    PORT=$((DKG_PORT_BASE + i))
    echo "Starting DKG Node $i on port $PORT..."
    
    cd dkg/server
    go run main.go \
      --node-id=$i \
      --port=$PORT \
      --threshold=$DKG_THRESHOLD \
      --total=$DKG_TOTAL_NODES \
      > ../../logs/dkg/node-$i.log 2>&1 &
    
    DKG_PID=$!
    echo $DKG_PID > ../../logs/dkg/node-$i.pid
    cd ../..
    
    print_status "DKG Node $i started (PID: $DKG_PID)"
done

sleep 2

print_status "All DKG nodes started"
echo ""
echo "To stop DKG nodes: ./scripts/stop-dkg-nodes.sh"
echo "Logs available in: logs/dkg/"
