package registry

import (
	"encoding/json"
	"fmt"
	"time"

	"github.com/hyperledger/fabric-contract-api-go/contractapi"
)

// ========================================================================
// DeletionProofContract - Manages verifiable deletion proofs
// ========================================================================

type DeletionProofContract struct {
	contractapi.Contract
}

// DeletionProof represents proof of verifiable deletion
type DeletionProof struct {
	VersionID       string    `json:"versionID"`
	ProofData       string    `json:"proofData"`       // Aggregated deletion proof
	ProofType       string    `json:"proofType"`       // zk, tee, multi-party
	DKGNodes        []string  `json:"dkgNodes"`        // Nodes that participated
	Threshold       int       `json:"threshold"`       // Required threshold
	TotalNodes      int       `json:"totalNodes"`      // Total DKG nodes
	IsVerified      bool      `json:"isVerified"`      // Verification status
	DeletedAt       time.Time `json:"deletedAt"`
	DeletedBy       string    `json:"deletedBy"`
	VerifiedAt      time.Time `json:"verifiedAt"`
	AttestationData string    `json:"attestationData"` // Additional attestation
}

// SubmitDeletionProof records a deletion proof on the ledger
func (c *DeletionProofContract) SubmitDeletionProof(
	ctx contractapi.TransactionContextInterface,
	versionID string,
	proofData string,
	proofType string,
	dkgNodes []string,
	threshold int,
	totalNodes int,
	attestationData string,
) error {
	if versionID == "" || proofData == "" {
		return fmt.Errorf("versionID and proofData cannot be empty")
	}

	// Verify threshold
	if len(dkgNodes) < threshold {
		return fmt.Errorf("insufficient DKG nodes: got %d, need %d", len(dkgNodes), threshold)
	}

	// Get caller identity
	clientID, err := ctx.GetClientIdentity().GetID()
	if err != nil {
		return err
	}

	// Verify proof (placeholder)
	isVerified := c.verifyDeletionProof(proofData, proofType)

	proof := DeletionProof{
		VersionID:       versionID,
		ProofData:       proofData,
		ProofType:       proofType,
		DKGNodes:        dkgNodes,
		Threshold:       threshold,
		TotalNodes:      totalNodes,
		IsVerified:      isVerified,
		DeletedAt:       time.Now(),
		DeletedBy:       clientID,
		VerifiedAt:      time.Now(),
		AttestationData: attestationData,
	}

	proofJSON, err := json.Marshal(proof)
	if err != nil {
		return err
	}

	key := fmt.Sprintf("deletion_%s", versionID)
	return ctx.GetStub().PutState(key, proofJSON)
}

// GetDeletionProof retrieves a deletion proof
func (c *DeletionProofContract) GetDeletionProof(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) (*DeletionProof, error) {
	key := fmt.Sprintf("deletion_%s", versionID)
	proofJSON, err := ctx.GetStub().GetState(key)
	if err != nil {
		return nil, err
	}
	if proofJSON == nil {
		return nil, fmt.Errorf("deletion proof not found for version %s", versionID)
	}

	var proof DeletionProof
	err = json.Unmarshal(proofJSON, &proof)
	if err != nil {
		return nil, err
	}

	return &proof, nil
}

// VerifyDeletion checks if a version has been deleted
func (c *DeletionProofContract) VerifyDeletion(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) (bool, error) {
	key := fmt.Sprintf("deletion_%s", versionID)
	proofJSON, err := ctx.GetStub().GetState(key)
	if err != nil {
		return false, err
	}

	if proofJSON == nil {
		return false, nil
	}

	var proof DeletionProof
	err = json.Unmarshal(proofJSON, &proof)
	if err != nil {
		return false, err
	}

	return proof.IsVerified, nil
}

// GetDeletionHistory returns all deletions for an asset
func (c *DeletionProofContract) GetDeletionHistory(
	ctx contractapi.TransactionContextInterface,
	assetID string,
) ([]*DeletionProof, error) {
	// This would require querying versions first, then getting their deletion proofs
	// Simplified implementation for now
	return []*DeletionProof{}, nil
}

// verifyDeletionProof verifies the cryptographic proof
func (c *DeletionProofContract) verifyDeletionProof(proofData string, proofType string) bool {
	// TODO: Implement actual verification in Phase 4
	return proofData != ""
}
