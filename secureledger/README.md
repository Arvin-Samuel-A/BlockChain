# SecureLedger++ 🔐

**A Hybrid Blockchain Framework for Privacy-Preserving Data Management**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Hyperledger Fabric](https://img.shields.io/badge/Hyperledger-Fabric-blue)](https://www.hyperledger.org/use/fabric)

---

## 🎯 Overview

SecureLedger++ is a permissioned blockchain solution integrating advanced cryptographic primitives for secure, privacy-preserving data management with verifiable deletion guarantees.

### Core Features

1. **Threshold Attribute-Based Encryption (T-ABE)**
   - Distributed key management using (t-of-n) threshold cryptography
   - CP-ABE for fine-grained access control
   - No single point of key authority failure

2. **Multi-Version Differential Privacy Ledger**
   - Immutable version tracking with cryptographic hashes
   - On-chain DP budget accounting (ε-budget)
   - Zero-Knowledge proofs for noise validation
   - Prevents privacy budget exhaustion attacks

3. **Self-Destructing Encrypted Pointers**
   - Ephemeral key generation via DKG
   - Verifiable deletion with cryptographic proofs
   - Irreversible data destruction guarantees

---

## 🏗️ Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    SecureLedger++ System                     │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │   CP-ABE     │  │     DKG      │  │  ZK-SNARKs   │      │
│  │  Key Mgmt    │  │  Threshold   │  │  DP Proofs   │      │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘      │
│         │                  │                  │               │
│         └──────────────────┼──────────────────┘               │
│                            │                                  │
│                ┌───────────▼───────────┐                     │
│                │  Hyperledger Fabric   │                     │
│                │   Smart Contracts     │                     │
│                └───────────┬───────────┘                     │
│                            │                                  │
│         ┌──────────────────┼──────────────────┐              │
│         │                  │                  │              │
│  ┌──────▼───────┐  ┌──────▼───────┐  ┌──────▼───────┐     │
│  │  Version     │  │  DP Budget   │  │  Deletion    │     │
│  │  Registry    │  │  Ledger      │  │  Proofs      │     │
│  └──────────────┘  └──────────────┘  └──────────────┘     │
│                                                               │
│  ┌─────────────────────────────────────────────────────┐   │
│  │         Off-Chain Storage (IPFS/S3)                  │   │
│  └─────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────┘
```

---

## 📁 Project Structure

```
secureledger/
├── chaincode/           # Hyperledger Fabric smart contracts
│   ├── contracts/       # Go/TypeScript chaincode
│   ├── deploy/          # Deployment scripts
│   └── test/            # Chaincode unit tests
├── dkg/                 # Distributed Key Generation service
│   ├── server/          # DKG node implementation
│   ├── client/          # DKG client library
│   └── proto/           # gRPC protocol definitions
├── abe/                 # Attribute-Based Encryption
│   ├── cpabe/           # CP-ABE implementation
│   ├── threshold/       # Threshold ABE logic
│   └── tests/           # ABE test suite
├── zk/                  # Zero-Knowledge proof system
│   ├── circuits/        # Circom circuits for DP proofs
│   ├── proofs/          # Proof generation
│   ├── verifier/        # On-chain verifier
│   └── integration/     # Integration tests
├── dp/                  # Differential Privacy module
│   ├── oracle/          # DP query oracle
│   ├── metrics/         # Budget tracking
│   └── tests/           # DP mechanism tests
├── offchain/            # Off-chain storage handlers
│   ├── ipfs/            # IPFS client
│   └── s3/              # S3/MinIO client
├── ui/                  # User interfaces
│   ├── webapp/          # React web application
│   └── admin/           # Admin dashboard
├── cli/                 # Command-line tools
│   └── tools/           # CLI utilities
├── scripts/             # Setup and automation scripts
├── network/             # Fabric network configuration
├── config/              # System configuration files
├── docs/                # Documentation
└── tests/               # Integration tests
```

---

## 🚀 Quick Start

### Prerequisites

- **Docker** (v20.10+) & **Docker Compose** (v2.0+)
- **Node.js** (v18+) & **npm** (v9+)
- **Go** (v1.20+)
- **Python** (v3.10+)
- **Hyperledger Fabric** binaries (v2.5+)

### Installation

1. **Clone and navigate to project:**
```bash
cd /Users/arvinsamuela/Desktop/VIT/BlockChain/secureledger
```

2. **Install dependencies:**
```bash
./scripts/install-dependencies.sh
```

3. **Start Fabric network:**
```bash
./scripts/start-network.sh
```

4. **Deploy smart contracts:**
```bash
./scripts/deploy-chaincode.sh
```

5. **Initialize DKG nodes:**
```bash
./scripts/start-dkg-nodes.sh
```

---

## 🔧 Development

### Run Tests
```bash
# Unit tests
npm run test:unit

# Integration tests
npm run test:integration

# End-to-end tests
npm run test:e2e
```

### Start Development Environment
```bash
# Terminal 1: Fabric network
./scripts/start-network.sh

# Terminal 2: DKG service
cd dkg && go run server/main.go

# Terminal 3: DP Oracle
cd dp && python oracle/server.py

# Terminal 4: Web UI
cd ui/webapp && npm run dev
```

---

## 📚 Documentation

- [Architecture Overview](docs/architecture.md)
- [API Reference](docs/api-reference.md)
- [Security Model](docs/security-model.md)
- [Deployment Guide](docs/deployment.md)
- [Research Paper](docs/research-paper.md)

---

## 🔒 Security Considerations

### Threat Model
- **Honest-but-curious adversaries** in threshold protocols
- **Byzantine fault tolerance** up to f < n/3 nodes
- **Privacy budget exhaustion** attacks prevented via ZK proofs
- **Key compromise** mitigated via threshold distribution

### Compliance
- **HIPAA** - Health data protection via encryption + audit trails
- **GDPR** - Right-to-erasure via verifiable deletion
- **SOC 2** - Cryptographic integrity guarantees

---

## 🧪 Research Contributions

1. **Novel Integration** of T-ABE + DKG for blockchain key management
2. **On-Chain DP Budget Ledger** with ZK proof validation
3. **Verifiable Deletion Protocol** for blockchain-referenced data
4. **Formal Security Proofs** under standard cryptographic assumptions

---

## 📄 License

MIT License - see [LICENSE](LICENSE) file for details.

---

## 👥 Authors

- **Research Team** - VIT University
- **Date**: November 2025

---

## 🙏 Acknowledgments

- Hyperledger Fabric community
- CP-ABE implementation by [charm-crypto](https://github.com/JHUISI/charm)
- ZK-SNARK tooling by [SnarkJS](https://github.com/iden3/snarkjs)

---

**Status:** 🚧 Active Development - Phase 0 Complete
