# SecureLedger++ Deployment Guide

## Prerequisites Checklist

Before deploying SecureLedger++, ensure you have:

- [ ] Docker (v20.10+) and Docker Compose (v2.0+)
- [ ] Node.js (v18+) and npm (v9+)
- [ ] Go (v1.20+)
- [ ] Python (v3.10+)
- [ ] At least 8GB RAM and 50GB disk space
- [ ] Network ports available: 7050, 7051, 9051, 5984, 7984, 4001, 5001, 8080, 5432

## Installation Steps

### 1. Clone and Setup

```bash
cd /Users/arvinsamuela/Desktop/VIT/BlockChain/secureledger
chmod +x scripts/*.sh
```

### 2. Install Dependencies

```bash
./scripts/install-dependencies.sh
```

This will:
- Download Hyperledger Fabric binaries
- Install Node.js packages
- Install Go modules
- Setup Python virtual environment
- Install Circom and SnarkJS
- Pull Docker images

**Expected Duration:** 10-15 minutes

### 3. Configure Environment

Edit `.env` file to customize:
- DKG threshold values
- DP epsilon/delta defaults
- Database credentials
- API endpoints

### 4. Start Network

```bash
./scripts/start-network.sh
```

This will:
- Generate cryptographic materials
- Start Fabric orderer and peers
- Create channel
- Join peers to channel
- Start IPFS and PostgreSQL

**Expected Duration:** 2-3 minutes

### 5. Deploy Smart Contracts

```bash
./scripts/deploy-chaincode.sh
```

This will:
- Package chaincode
- Install on all peers
- Approve for organizations
- Commit to channel

**Expected Duration:** 3-5 minutes

### 6. Initialize DKG Nodes

```bash
./scripts/start-dkg-nodes.sh
```

Starts 5 DKG authority nodes (configurable).

### 7. Verify Deployment

Check all services are running:

```bash
# Check Docker containers
docker ps

# Expected containers:
# - orderer.secureledger.com
# - peer0.org1.secureledger.com
# - peer0.org2.secureledger.com
# - couchdb0, couchdb1
# - ca.org1, ca.org2
# - ipfs_node
# - postgres_db

# Check chaincode
source .env
export PATH=$PATH:./network/bin
peer lifecycle chaincode querycommitted --channelID secureledger-channel

# Check DKG nodes
ps aux | grep "dkg/server"

# Check logs
tail -f logs/dkg/node-0.log
```

## Network Operations

### Start Services

```bash
# Start entire stack
./scripts/start-network.sh
./scripts/start-dkg-nodes.sh

# Or individual services
docker-compose up -d
```

### Stop Services

```bash
# Stop network (preserves data)
./scripts/stop-network.sh
./scripts/stop-dkg-nodes.sh

# Or
docker-compose stop
```

### Clean Network

```bash
# WARNING: Deletes all data
./scripts/clean-network.sh
```

### View Logs

```bash
# Fabric peer logs
docker logs peer0.org1.secureledger.com -f

# Orderer logs
docker logs orderer.secureledger.com -f

# DKG node logs
tail -f logs/dkg/node-0.log

# All container logs
docker-compose logs -f
```

## Production Deployment

### 1. Hardware Requirements

**Minimum (Development):**
- 4 CPU cores
- 8GB RAM
- 50GB SSD

**Recommended (Production):**
- 16 CPU cores
- 32GB RAM
- 500GB SSD
- Redundant network

**Per Component:**
- Fabric Peer: 2 cores, 4GB RAM
- Orderer: 2 cores, 4GB RAM
- CouchDB: 2 cores, 4GB RAM
- DKG Node: 1 core, 2GB RAM

### 2. Security Hardening

```bash
# Change default credentials in .env
JWT_SECRET=<generate-strong-secret>
POSTGRES_PASSWORD=<strong-password>

# Enable TLS for all communications
CORE_PEER_TLS_ENABLED=true

# Restrict network access
# Use firewall rules to limit port exposure

# Enable audit logging
LOG_LEVEL=debug
```

### 3. High Availability Setup

**Multi-Region Deployment:**
```
Region 1 (Primary):
  - Orderer 1, 2
  - Org1 Peers
  - DKG Nodes 1, 2, 3

Region 2 (Secondary):
  - Orderer 3
  - Org2 Peers
  - DKG Nodes 4, 5
```

**Load Balancing:**
- Use NGINX/HAProxy for peer endpoints
- Distribute DKG requests across nodes
- Database read replicas

### 4. Monitoring Setup

```bash
# Prometheus metrics exposed on:
# - Orderer: 9443
# - Peer0 Org1: 9444
# - Peer0 Org2: 9445

# Grafana dashboard (optional)
docker run -d -p 3001:3000 grafana/grafana
```

### 5. Backup Strategy

**Critical Data:**
- Blockchain ledger (automatic via Fabric)
- Crypto materials: `network/organizations/`
- DKG node state
- IPFS pinned content
- PostgreSQL database

**Backup Script:**
```bash
#!/bin/bash
BACKUP_DIR=/backups/$(date +%Y%m%d)
mkdir -p $BACKUP_DIR

# Backup crypto
cp -r network/organizations $BACKUP_DIR/

# Backup DKG state
cp -r dkg/state $BACKUP_DIR/

# Backup database
docker exec postgres_db pg_dump -U secureledger metadata > $BACKUP_DIR/metadata.sql

# Backup IPFS pins
docker exec ipfs_node ipfs pin ls > $BACKUP_DIR/ipfs-pins.txt
```

### 6. Update Chaincode

```bash
# Edit chaincode
nano chaincode/contracts/secureledger.go

# Increment version
CC_VERSION="1.1"

# Redeploy
./scripts/deploy-chaincode.sh
```

## Troubleshooting

### Issue: Containers fail to start

```bash
# Check logs
docker-compose logs

# Verify ports not in use
lsof -i :7050
lsof -i :7051

# Clean and restart
./scripts/clean-network.sh
./scripts/start-network.sh
```

### Issue: Chaincode deployment fails

```bash
# Check peer connectivity
docker exec cli peer channel list

# Verify chaincode syntax
cd chaincode/contracts
go build

# Check logs
docker logs peer0.org1.secureledger.com
```

### Issue: DKG nodes not responding

```bash
# Check if processes are running
ps aux | grep dkg

# Check logs
tail -f logs/dkg/*.log

# Restart nodes
./scripts/stop-dkg-nodes.sh
./scripts/start-dkg-nodes.sh
```

### Issue: Out of disk space

```bash
# Check Docker disk usage
docker system df

# Clean unused resources
docker system prune -a --volumes

# Monitor IPFS size
docker exec ipfs_node ipfs repo stat
```

## Health Checks

```bash
# Comprehensive health check script
./scripts/health-check.sh

# Manual checks
curl http://localhost:5001/api/v0/version  # IPFS
docker exec postgres_db pg_isready         # PostgreSQL
peer channel list                          # Fabric
```

## Next Steps

After successful deployment:
1. Run integration tests: `npm run test:integration`
2. Review security configurations
3. Setup monitoring and alerting
4. Configure backup automation
5. Proceed to Phase 1 development

---

**Support:** See docs/ for additional resources  
**Updates:** Check for latest releases
