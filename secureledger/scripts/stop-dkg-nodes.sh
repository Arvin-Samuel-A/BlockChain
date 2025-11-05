#!/bin/bash
# ========================================================================
# SecureLedger++ - Stop DKG Nodes
# ========================================================================

set -e

echo "Stopping DKG nodes..."

if [ -d "logs/dkg" ]; then
    for pidfile in logs/dkg/*.pid; do
        if [ -f "$pidfile" ]; then
            PID=$(cat "$pidfile")
            kill $PID 2>/dev/null || true
            rm "$pidfile"
            echo "Stopped DKG node (PID: $PID)"
        fi
    done
    echo "All DKG nodes stopped"
else
    echo "No DKG nodes running"
fi
