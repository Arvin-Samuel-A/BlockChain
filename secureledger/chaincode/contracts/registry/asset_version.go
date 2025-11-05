package registry

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"time"

	"github.com/hyperledger/fabric-contract-api-go/contractapi"
)

// ========================================================================
// AssetVersionContract - Manages versioned asset metadata
// ========================================================================

// AssetVersionContract provides functions for managing asset versions
type AssetVersionContract struct {
	contractapi.Contract
}

// AssetVersion represents a versioned asset with encrypted pointer
type AssetVersion struct {
	AssetID          string    `json:"assetID"`
	VersionID        string    `json:"versionID"`
	Hash             string    `json:"hash"`             // SHA-256 of content
	EncryptedPointer string    `json:"encryptedPointer"` // DKG-encrypted IPFS CID
	EncryptedKey     string    `json:"encryptedKey"`     // ABE-encrypted symmetric key
	DPBudget         float64   `json:"dpBudget"`         // Allocated DP budget (epsilon)
	Metadata         string    `json:"metadata"`         // Additional metadata (JSON)
	CreatedBy        string    `json:"createdBy"`
	CreatedAt        time.Time `json:"createdAt"`
	UpdatedAt        time.Time `json:"updatedAt"`
	Status           string    `json:"status"` // active, deleted, invalidated
}

// ========================================================================
// Core Functions
// ========================================================================

// RegisterVersion creates a new asset version on the ledger
func (c *AssetVersionContract) RegisterVersion(
	ctx contractapi.TransactionContextInterface,
	assetID string,
	versionID string,
	hash string,
	encryptedPointer string,
	encryptedKey string,
	dpBudget float64,
	metadata string,
) error {
	// Validate inputs
	if assetID == "" || versionID == "" {
		return fmt.Errorf("assetID and versionID cannot be empty")
	}

	if hash == "" {
		return fmt.Errorf("content hash cannot be empty")
	}

	if dpBudget < 0 {
		return fmt.Errorf("DP budget cannot be negative")
	}

	// Check if version already exists
	exists, err := c.VersionExists(ctx, versionID)
	if err != nil {
		return err
	}
	if exists {
		return fmt.Errorf("version %s already exists", versionID)
	}

	// Get caller identity
	clientID, err := ctx.GetClientIdentity().GetID()
	if err != nil {
		return fmt.Errorf("failed to get client identity: %v", err)
	}

	// Create asset version
	version := AssetVersion{
		AssetID:          assetID,
		VersionID:        versionID,
		Hash:             hash,
		EncryptedPointer: encryptedPointer,
		EncryptedKey:     encryptedKey,
		DPBudget:         dpBudget,
		Metadata:         metadata,
		CreatedBy:        clientID,
		CreatedAt:        time.Now(),
		UpdatedAt:        time.Now(),
		Status:           "active",
	}

	versionJSON, err := json.Marshal(version)
	if err != nil {
		return err
	}

	// Store in world state
	err = ctx.GetStub().PutState(versionID, versionJSON)
	if err != nil {
		return fmt.Errorf("failed to put version to world state: %v", err)
	}

	// Create composite key for asset-version index
	indexKey, err := ctx.GetStub().CreateCompositeKey("asset~version", []string{assetID, versionID})
	if err != nil {
		return err
	}

	// Store index entry
	value := []byte{0x00}
	return ctx.GetStub().PutState(indexKey, value)
}

// GetVersion retrieves an asset version from the ledger
func (c *AssetVersionContract) GetVersion(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) (*AssetVersion, error) {
	versionJSON, err := ctx.GetStub().GetState(versionID)
	if err != nil {
		return nil, fmt.Errorf("failed to read from world state: %v", err)
	}
	if versionJSON == nil {
		return nil, fmt.Errorf("version %s does not exist", versionID)
	}

	var version AssetVersion
	err = json.Unmarshal(versionJSON, &version)
	if err != nil {
		return nil, err
	}

	return &version, nil
}

// VersionExists checks if a version exists
func (c *AssetVersionContract) VersionExists(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) (bool, error) {
	versionJSON, err := ctx.GetStub().GetState(versionID)
	if err != nil {
		return false, fmt.Errorf("failed to read from world state: %v", err)
	}

	return versionJSON != nil, nil
}

// ListVersions returns all versions for a given asset
func (c *AssetVersionContract) ListVersions(
	ctx contractapi.TransactionContextInterface,
	assetID string,
) ([]*AssetVersion, error) {
	// Query using composite key
	resultsIterator, err := ctx.GetStub().GetStateByPartialCompositeKey("asset~version", []string{assetID})
	if err != nil {
		return nil, err
	}
	defer resultsIterator.Close()

	var versions []*AssetVersion
	for resultsIterator.HasNext() {
		queryResponse, err := resultsIterator.Next()
		if err != nil {
			return nil, err
		}

		// Extract version ID from composite key
		_, compositeKeyParts, err := ctx.GetStub().SplitCompositeKey(queryResponse.Key)
		if err != nil {
			return nil, err
		}

		if len(compositeKeyParts) > 1 {
			versionID := compositeKeyParts[1]
			version, err := c.GetVersion(ctx, versionID)
			if err != nil {
				continue
			}
			versions = append(versions, version)
		}
	}

	return versions, nil
}

// UpdateMetadata updates the metadata field of a version
func (c *AssetVersionContract) UpdateMetadata(
	ctx contractapi.TransactionContextInterface,
	versionID string,
	metadata string,
) error {
	version, err := c.GetVersion(ctx, versionID)
	if err != nil {
		return err
	}

	// Check authorization
	clientID, err := ctx.GetClientIdentity().GetID()
	if err != nil {
		return err
	}

	if version.CreatedBy != clientID {
		// Check if caller has admin role
		isAdmin, err := c.hasRole(ctx, "admin")
		if err != nil || !isAdmin {
			return fmt.Errorf("unauthorized: only creator or admin can update metadata")
		}
	}

	version.Metadata = metadata
	version.UpdatedAt = time.Now()

	versionJSON, err := json.Marshal(version)
	if err != nil {
		return err
	}

	return ctx.GetStub().PutState(versionID, versionJSON)
}

// UpdateStatus updates the status of a version
func (c *AssetVersionContract) UpdateStatus(
	ctx contractapi.TransactionContextInterface,
	versionID string,
	status string,
) error {
	// Validate status
	validStatuses := map[string]bool{
		"active":       true,
		"deleted":      true,
		"invalidated":  true,
	}

	if !validStatuses[status] {
		return fmt.Errorf("invalid status: %s", status)
	}

	version, err := c.GetVersion(ctx, versionID)
	if err != nil {
		return err
	}

	version.Status = status
	version.UpdatedAt = time.Now()

	versionJSON, err := json.Marshal(version)
	if err != nil {
		return err
	}

	return ctx.GetStub().PutState(versionID, versionJSON)
}

// VerifyHash verifies the content hash of a version
func (c *AssetVersionContract) VerifyHash(
	ctx contractapi.TransactionContextInterface,
	versionID string,
	content []byte,
) (bool, error) {
	version, err := c.GetVersion(ctx, versionID)
	if err != nil {
		return false, err
	}

	// Compute hash of provided content
	hash := sha256.Sum256(content)
	computedHash := fmt.Sprintf("%x", hash)

	return computedHash == version.Hash, nil
}

// GetVersionHistory returns the history of changes for a version
func (c *AssetVersionContract) GetVersionHistory(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) ([]map[string]interface{}, error) {
	resultsIterator, err := ctx.GetStub().GetHistoryForKey(versionID)
	if err != nil {
		return nil, err
	}
	defer resultsIterator.Close()

	var history []map[string]interface{}
	for resultsIterator.HasNext() {
		response, err := resultsIterator.Next()
		if err != nil {
			return nil, err
		}

		var version AssetVersion
		if len(response.Value) > 0 {
			err = json.Unmarshal(response.Value, &version)
			if err != nil {
				return nil, err
			}
		}

		record := map[string]interface{}{
			"txId":      response.TxId,
			"timestamp": response.Timestamp,
			"isDelete":  response.IsDelete,
			"value":     version,
		}

		history = append(history, record)
	}

	return history, nil
}

// ========================================================================
// Helper Functions
// ========================================================================

// hasRole checks if the caller has a specific role
func (c *AssetVersionContract) hasRole(
	ctx contractapi.TransactionContextInterface,
	role string,
) (bool, error) {
	// Get attribute from client identity
	val, ok, err := ctx.GetClientIdentity().GetAttributeValue("role")
	if err != nil {
		return false, err
	}
	if !ok {
		return false, nil
	}

	return val == role, nil
}

// GetAllVersions returns all versions (for admin purposes)
func (c *AssetVersionContract) GetAllVersions(
	ctx contractapi.TransactionContextInterface,
) ([]*AssetVersion, error) {
	// Check admin role
	isAdmin, err := c.hasRole(ctx, "admin")
	if err != nil || !isAdmin {
		return nil, fmt.Errorf("unauthorized: admin role required")
	}

	// Query all versions
	resultsIterator, err := ctx.GetStub().GetStateByRange("", "")
	if err != nil {
		return nil, err
	}
	defer resultsIterator.Close()

	var versions []*AssetVersion
	for resultsIterator.HasNext() {
		queryResponse, err := resultsIterator.Next()
		if err != nil {
			return nil, err
		}

		var version AssetVersion
		err = json.Unmarshal(queryResponse.Value, &version)
		if err != nil {
			continue // Skip non-version entries
		}

		// Check if it's actually a version object
		if version.VersionID != "" {
			versions = append(versions, &version)
		}
	}

	return versions, nil
}
