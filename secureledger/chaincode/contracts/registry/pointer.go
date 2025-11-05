package registry

import (
	"encoding/json"
	"fmt"
	"time"

	"github.com/hyperledger/fabric-contract-api-go/contractapi"
)

// ========================================================================
// PointerContract - Manages encrypted pointers to off-chain storage
// ========================================================================

type PointerContract struct {
	contractapi.Contract
}

// EncryptedPointer represents a DKG-encrypted storage pointer
type EncryptedPointer struct {
	VersionID        string    `json:"versionID"`
	PointerData      string    `json:"pointerData"`      // DKG-encrypted IPFS CID or S3 path
	EncryptionKeyID  string    `json:"encryptionKeyID"`  // ID of DKG session used
	StorageType      string    `json:"storageType"`      // ipfs, s3, etc.
	IsValid          bool      `json:"isValid"`          // false after deletion
	CreatedAt        time.Time `json:"createdAt"`
	InvalidatedAt    time.Time `json:"invalidatedAt"`
	IntegrityHash    string    `json:"integrityHash"`    // Hash for integrity verification
}

// StorePointer creates an encrypted pointer entry
func (c *PointerContract) StorePointer(
	ctx contractapi.TransactionContextInterface,
	versionID string,
	pointerData string,
	encryptionKeyID string,
	storageType string,
	integrityHash string,
) error {
	if versionID == "" || pointerData == "" {
		return fmt.Errorf("versionID and pointerData cannot be empty")
	}

	// Check if pointer already exists
	exists, err := c.PointerExists(ctx, versionID)
	if err != nil {
		return err
	}
	if exists {
		return fmt.Errorf("pointer already exists for version %s", versionID)
	}

	pointer := EncryptedPointer{
		VersionID:       versionID,
		PointerData:     pointerData,
		EncryptionKeyID: encryptionKeyID,
		StorageType:     storageType,
		IsValid:         true,
		CreatedAt:       time.Now(),
		InvalidatedAt:   time.Time{},
		IntegrityHash:   integrityHash,
	}

	pointerJSON, err := json.Marshal(pointer)
	if err != nil {
		return err
	}

	key := fmt.Sprintf("pointer_%s", versionID)
	return ctx.GetStub().PutState(key, pointerJSON)
}

// GetPointer retrieves an encrypted pointer
func (c *PointerContract) GetPointer(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) (*EncryptedPointer, error) {
	key := fmt.Sprintf("pointer_%s", versionID)
	pointerJSON, err := ctx.GetStub().GetState(key)
	if err != nil {
		return nil, err
	}
	if pointerJSON == nil {
		return nil, fmt.Errorf("pointer not found for version %s", versionID)
	}

	var pointer EncryptedPointer
	err = json.Unmarshal(pointerJSON, &pointer)
	if err != nil {
		return nil, err
	}

	return &pointer, nil
}

// InvalidatePointer marks a pointer as invalid (for deletion)
func (c *PointerContract) InvalidatePointer(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) error {
	pointer, err := c.GetPointer(ctx, versionID)
	if err != nil {
		return err
	}

	pointer.IsValid = false
	pointer.InvalidatedAt = time.Now()

	pointerJSON, err := json.Marshal(pointer)
	if err != nil {
		return err
	}

	key := fmt.Sprintf("pointer_%s", versionID)
	return ctx.GetStub().PutState(key, pointerJSON)
}

// VerifyPointerIntegrity verifies the integrity hash
func (c *PointerContract) VerifyPointerIntegrity(
	ctx contractapi.TransactionContextInterface,
	versionID string,
	providedHash string,
) (bool, error) {
	pointer, err := c.GetPointer(ctx, versionID)
	if err != nil {
		return false, err
	}

	return pointer.IntegrityHash == providedHash, nil
}

// PointerExists checks if a pointer exists
func (c *PointerContract) PointerExists(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) (bool, error) {
	key := fmt.Sprintf("pointer_%s", versionID)
	pointerJSON, err := ctx.GetStub().GetState(key)
	if err != nil {
		return false, err
	}
	return pointerJSON != nil, nil
}
