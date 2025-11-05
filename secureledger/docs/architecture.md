# SecureLedger++ Architecture

## System Overview

SecureLedger++ is designed as a modular, privacy-preserving blockchain framework with the following architectural layers:

## 1. Core Layers

### 1.1 Blockchain Layer (Hyperledger Fabric)
- **Channel**: `secureledger-channel`
- **Organizations**: Org1, Org2 (extensible)
- **Consensus**: Raft-based ordering
- **State DB**: CouchDB for rich queries
- **Smart Contracts**: Go-based chaincode

**Key Contracts:**
- `AssetVersionRegistry` - Version management
- `DPBudgetLedger` - Privacy budget tracking
- `PointerRegistry` - Self-destructing pointer metadata
- `DeletionProofRegistry` - Verifiable deletion proofs

### 1.2 Cryptographic Layer

#### Threshold Attribute-Based Encryption (T-ABE)
```
┌─────────────────────────────────────────────┐
│          CP-ABE Policy Engine               │
│  Policy: (role:admin AND dept:research)    │
│          OR clearance:level-5               │
└──────────────┬──────────────────────────────┘
               │
        ┌──────▼──────┐
        │  Key Shares │
        │   (t-of-n)  │
        └──────┬──────┘
               │
    ┌──────────┼──────────┐
    │          │          │
  Share1     Share2    Share3
 (Auth1)    (Auth2)    (Auth3)
```

**Properties:**
- No single key authority
- Threshold t = 3, n = 5 (configurable)
- Shamir Secret Sharing for key distribution
- Attribute-based access policies

#### Distributed Key Generation (DKG)
- **Protocol**: Pedersen DKG with VSS
- **Group**: BLS12-381 elliptic curve
- **Phases**:
  1. Commitment phase
  2. Share distribution
  3. Complaint resolution
  4. Key reconstruction

### 1.3 Privacy Layer

#### Differential Privacy (DP)
- **Mechanism**: Laplace mechanism
- **Budget Tracking**: On-chain ledger
- **Composition**: Sequential composition rule
- **Default**: ε = 1.0, δ = 1e-5

#### Zero-Knowledge Proofs
- **Framework**: Groth16 (via SnarkJS)
- **Circuit**: DP noise validation
- **Proof Size**: ~200 bytes
- **Verification**: O(1) on-chain

**ZK Circuit Logic:**
```
public inputs:
  - query_result (masked)
  - epsilon_consumed

private inputs:
  - true_value
  - noise

constraints:
  - noise ∈ Laplace(0, Δf/ε)
  - query_result = true_value + noise
  - epsilon_consumed ≤ epsilon_budget
```

### 1.4 Storage Layer

#### On-Chain Storage
- Asset metadata
- Version hashes (SHA-256)
- DP budget values
- Pointer references (encrypted)
- Deletion proofs

#### Off-Chain Storage
- **IPFS**: Content-addressed immutable storage
- **S3/MinIO**: Encrypted blob storage
- **Encryption**: AES-256-GCM

**Storage Flow:**
```
1. Encrypt data with K_i (blob key)
2. Store blob → IPFS/S3
3. Get content hash H_i
4. Encrypt K_i with CP-ABE
5. Create pointer P_i = Enc_DKG(IPFS_CID)
6. Store {H_i, P_i, ABE(K_i)} on-chain
```

## 2. Component Interactions

### 2.1 Write Flow
```
Client
  │
  ├─→ Generate data blob
  │
  ├─→ Encrypt with symmetric key K_i
  │
  ├─→ Upload to IPFS
  │
  ├─→ Encrypt K_i with CP-ABE(policy)
  │
  ├─→ Create pointer P_i via DKG
  │
  ├─→ Submit to blockchain:
  │     - registerVersion(hash, version, P_i, ε_budget)
  │
  └─→ Confirmation
```

### 2.2 Read Flow (with DP)
```
Client
  │
  ├─→ Request version V_i
  │
  ├─→ Verify ABE policy satisfaction
  │
  ├─→ Request t-of-n decryption shares
  │     │
  │     └─→ DKG Nodes verify credentials
  │           │
  │           └─→ Return shares
  │
  ├─→ Reconstruct K_i from shares
  │
  ├─→ Decrypt pointer P_i
  │
  ├─→ Fetch blob from IPFS
  │
  ├─→ Apply DP noise (if querying)
  │
  ├─→ Generate ZK proof of correct noise
  │
  ├─→ Submit proof + consume budget
  │
  └─→ Return noisy result
```

### 2.3 Deletion Flow
```
Client
  │
  ├─→ Request deletion of V_i
  │
  ├─→ Verify deletion authority
  │
  ├─→ Initiate DKG key destruction
  │     │
  │     └─→ Each node deletes share + generates proof
  │
  ├─→ Aggregate deletion proofs
  │
  ├─→ Submit to blockchain:
  │     - submitDeletionProof(V_i, proof)
  │
  ├─→ Mark pointer as invalid
  │
  └─→ Blob becomes irrecoverable
```

## 3. Security Properties

### 3.1 Threat Model
- **Adversary Type**: Honest-but-curious
- **Collusion Threshold**: < t authorities
- **Byzantine Tolerance**: < n/3 malicious nodes

### 3.2 Security Guarantees

| Property | Mechanism | Strength |
|----------|-----------|----------|
| Confidentiality | CP-ABE + AES-256 | IND-CPA |
| Access Control | Attribute policies | Fine-grained |
| Privacy | Differential Privacy | (ε,δ)-DP |
| Integrity | SHA-256 + Blockchain | Immutable |
| Verifiable Deletion | ZK proofs + DKG | Cryptographic |
| Key Safety | Threshold (t-of-n) | t-1 corruption resistant |

### 3.3 Attack Resistance

**Privacy Budget Exhaustion:**
- On-chain enforcement prevents exceeding ε_total
- ZK proof validates noise magnitude

**Key Compromise:**
- Threshold prevents single-point failure
- Requires t colluding authorities

**Deletion Denial:**
- Multi-party protocol ensures liveness
- Proof of deletion verifiable on-chain

## 4. Performance Characteristics

### 4.1 Expected Latencies

| Operation | Latency | Notes |
|-----------|---------|-------|
| Write (on-chain) | ~2-5s | Fabric block time |
| Read (ABE decrypt) | ~500ms | t-of-n threshold |
| DP Query | ~200ms | Noise + ZK proof |
| Deletion | ~1-2s | DKG coordination |

### 4.2 Scalability

- **Throughput**: ~500-1000 TPS (Fabric capacity)
- **Storage**: Off-chain (IPFS) scales independently
- **DKG Nodes**: Horizontal scaling (5-10 nodes typical)

## 5. Compliance Mapping

| Regulation | Mechanism | Coverage |
|------------|-----------|----------|
| **GDPR Art. 17** | Verifiable deletion | Right to erasure |
| **HIPAA Security** | Encryption + audit | Data protection |
| **CCPA** | Access logs + deletion | Consumer rights |
| **SOC 2** | Immutable audit trail | Integrity |

## 6. Future Extensions

- **Quantum Resistance**: Post-quantum ABE schemes
- **Cross-Chain**: Inter-blockchain communication
- **ML Integration**: Federated learning with DP
- **Homomorphic Encryption**: Computation on encrypted data

---

**Document Version:** 1.0  
**Last Updated:** November 2025
