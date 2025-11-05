package registry

import (
	"encoding/json"
	"fmt"
	"time"

	"github.com/hyperledger/fabric-contract-api-go/contractapi"
)

// ========================================================================
// DPBudgetContract - Manages differential privacy budget ledger
// ========================================================================

// DPBudgetContract provides functions for DP budget management
type DPBudgetContract struct {
	contractapi.Contract
}

// DPBudgetEntry represents a DP budget allocation
type DPBudgetEntry struct {
	VersionID        string    `json:"versionID"`
	TotalBudget      float64   `json:"totalBudget"`      // Total epsilon allocated
	ConsumedBudget   float64   `json:"consumedBudget"`   // Epsilon consumed so far
	RemainingBudget  float64   `json:"remainingBudget"`  // Epsilon remaining
	Delta            float64   `json:"delta"`            // Delta parameter for (ε,δ)-DP
	CreatedAt        time.Time `json:"createdAt"`
	LastConsumedAt   time.Time `json:"lastConsumedAt"`
	ConsumptionCount int       `json:"consumptionCount"` // Number of queries
}

// DPConsumption represents a single DP budget consumption event
type DPConsumption struct {
	ConsumptionID string    `json:"consumptionID"`
	VersionID     string    `json:"versionID"`
	Epsilon       float64   `json:"epsilon"`         // Epsilon consumed in this query
	Delta         float64   `json:"delta"`           // Delta for this query
	QueryType     string    `json:"queryType"`       // Type of query (sum, count, etc.)
	ZKProof       string    `json:"zkProof"`         // Zero-knowledge proof of correct noise
	ConsumedBy    string    `json:"consumedBy"`      // Client identity
	ConsumedAt    time.Time `json:"consumedAt"`
	MechanismUsed string    `json:"mechanismUsed"`   // Laplace, Gaussian, etc.
}

// ========================================================================
// Core Functions
// ========================================================================

// AllocateBudget initializes DP budget for a version
func (c *DPBudgetContract) AllocateBudget(
	ctx contractapi.TransactionContextInterface,
	versionID string,
	epsilon float64,
	delta float64,
) error {
	// Validate inputs
	if epsilon <= 0 {
		return fmt.Errorf("epsilon must be positive")
	}
	if delta < 0 || delta >= 1 {
		return fmt.Errorf("delta must be in [0, 1)")
	}

	// Check if budget already exists
	exists, err := c.BudgetExists(ctx, versionID)
	if err != nil {
		return err
	}
	if exists {
		return fmt.Errorf("budget already allocated for version %s", versionID)
	}

	// Create budget entry
	budget := DPBudgetEntry{
		VersionID:        versionID,
		TotalBudget:      epsilon,
		ConsumedBudget:   0,
		RemainingBudget:  epsilon,
		Delta:            delta,
		CreatedAt:        time.Now(),
		LastConsumedAt:   time.Time{},
		ConsumptionCount: 0,
	}

	budgetJSON, err := json.Marshal(budget)
	if err != nil {
		return err
	}

	key := fmt.Sprintf("budget_%s", versionID)
	return ctx.GetStub().PutState(key, budgetJSON)
}

// ConsumeBudget records DP budget consumption with ZK proof
func (c *DPBudgetContract) ConsumeBudget(
	ctx contractapi.TransactionContextInterface,
	consumptionID string,
	versionID string,
	epsilon float64,
	delta float64,
	queryType string,
	zkProof string,
	mechanismUsed string,
) error {
	// Validate inputs
	if epsilon <= 0 {
		return fmt.Errorf("epsilon must be positive")
	}

	if zkProof == "" {
		return fmt.Errorf("ZK proof is required for budget consumption")
	}

	// Get current budget
	budget, err := c.GetBudget(ctx, versionID)
	if err != nil {
		return err
	}

	// Check if sufficient budget remains
	if budget.RemainingBudget < epsilon {
		return fmt.Errorf("insufficient DP budget: requested=%.6f, available=%.6f",
			epsilon, budget.RemainingBudget)
	}

	// Verify ZK proof (placeholder - actual verification in Phase 3)
	// TODO: Integrate ZK proof verification
	if !c.verifyZKProof(zkProof) {
		return fmt.Errorf("invalid ZK proof")
	}

	// Get caller identity
	clientID, err := ctx.GetClientIdentity().GetID()
	if err != nil {
		return err
	}

	// Create consumption record
	consumption := DPConsumption{
		ConsumptionID: consumptionID,
		VersionID:     versionID,
		Epsilon:       epsilon,
		Delta:         delta,
		QueryType:     queryType,
		ZKProof:       zkProof,
		ConsumedBy:    clientID,
		ConsumedAt:    time.Now(),
		MechanismUsed: mechanismUsed,
	}

	consumptionJSON, err := json.Marshal(consumption)
	if err != nil {
		return err
	}

	// Store consumption record
	consumptionKey := fmt.Sprintf("consumption_%s", consumptionID)
	err = ctx.GetStub().PutState(consumptionKey, consumptionJSON)
	if err != nil {
		return err
	}

	// Update budget
	budget.ConsumedBudget += epsilon
	budget.RemainingBudget -= epsilon
	budget.LastConsumedAt = time.Now()
	budget.ConsumptionCount++

	budgetJSON, err := json.Marshal(budget)
	if err != nil {
		return err
	}

	budgetKey := fmt.Sprintf("budget_%s", versionID)
	err = ctx.GetStub().PutState(budgetKey, budgetJSON)
	if err != nil {
		return err
	}

	// Create composite key for version-consumption index
	indexKey, err := ctx.GetStub().CreateCompositeKey("version~consumption",
		[]string{versionID, consumptionID})
	if err != nil {
		return err
	}

	value := []byte{0x00}
	return ctx.GetStub().PutState(indexKey, value)
}

// GetBudget retrieves the current budget for a version
func (c *DPBudgetContract) GetBudget(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) (*DPBudgetEntry, error) {
	key := fmt.Sprintf("budget_%s", versionID)
	budgetJSON, err := ctx.GetStub().GetState(key)
	if err != nil {
		return nil, fmt.Errorf("failed to read budget: %v", err)
	}
	if budgetJSON == nil {
		return nil, fmt.Errorf("budget not found for version %s", versionID)
	}

	var budget DPBudgetEntry
	err = json.Unmarshal(budgetJSON, &budget)
	if err != nil {
		return nil, err
	}

	return &budget, nil
}

// GetRemainingBudget returns only the remaining budget value
func (c *DPBudgetContract) GetRemainingBudget(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) (float64, error) {
	budget, err := c.GetBudget(ctx, versionID)
	if err != nil {
		return 0, err
	}

	return budget.RemainingBudget, nil
}

// BudgetExists checks if budget allocation exists
func (c *DPBudgetContract) BudgetExists(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) (bool, error) {
	key := fmt.Sprintf("budget_%s", versionID)
	budgetJSON, err := ctx.GetStub().GetState(key)
	if err != nil {
		return false, err
	}

	return budgetJSON != nil, nil
}

// GetConsumptionHistory returns all budget consumptions for a version
func (c *DPBudgetContract) GetConsumptionHistory(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) ([]*DPConsumption, error) {
	// Query using composite key
	resultsIterator, err := ctx.GetStub().GetStateByPartialCompositeKey(
		"version~consumption", []string{versionID})
	if err != nil {
		return nil, err
	}
	defer resultsIterator.Close()

	var consumptions []*DPConsumption
	for resultsIterator.HasNext() {
		queryResponse, err := resultsIterator.Next()
		if err != nil {
			return nil, err
		}

		// Extract consumption ID from composite key
		_, compositeKeyParts, err := ctx.GetStub().SplitCompositeKey(queryResponse.Key)
		if err != nil {
			return nil, err
		}

		if len(compositeKeyParts) > 1 {
			consumptionID := compositeKeyParts[1]
			consumption, err := c.GetConsumption(ctx, consumptionID)
			if err != nil {
				continue
			}
			consumptions = append(consumptions, consumption)
		}
	}

	return consumptions, nil
}

// GetConsumption retrieves a specific consumption record
func (c *DPBudgetContract) GetConsumption(
	ctx contractapi.TransactionContextInterface,
	consumptionID string,
) (*DPConsumption, error) {
	key := fmt.Sprintf("consumption_%s", consumptionID)
	consumptionJSON, err := ctx.GetStub().GetState(key)
	if err != nil {
		return nil, err
	}
	if consumptionJSON == nil {
		return nil, fmt.Errorf("consumption %s not found", consumptionID)
	}

	var consumption DPConsumption
	err = json.Unmarshal(consumptionJSON, &consumption)
	if err != nil {
		return nil, err
	}

	return &consumption, nil
}

// IncreaseBudget increases the total budget (admin only)
func (c *DPBudgetContract) IncreaseBudget(
	ctx contractapi.TransactionContextInterface,
	versionID string,
	additionalEpsilon float64,
) error {
	// Check admin role
	isAdmin, err := c.hasRole(ctx, "admin")
	if err != nil || !isAdmin {
		return fmt.Errorf("unauthorized: admin role required")
	}

	if additionalEpsilon <= 0 {
		return fmt.Errorf("additional epsilon must be positive")
	}

	budget, err := c.GetBudget(ctx, versionID)
	if err != nil {
		return err
	}

	budget.TotalBudget += additionalEpsilon
	budget.RemainingBudget += additionalEpsilon

	budgetJSON, err := json.Marshal(budget)
	if err != nil {
		return err
	}

	key := fmt.Sprintf("budget_%s", versionID)
	return ctx.GetStub().PutState(key, budgetJSON)
}

// AuditBudgetUsage provides audit information (admin/auditor only)
func (c *DPBudgetContract) AuditBudgetUsage(
	ctx contractapi.TransactionContextInterface,
	versionID string,
) (map[string]interface{}, error) {
	// Check authorization
	isAdmin, _ := c.hasRole(ctx, "admin")
	isAuditor, _ := c.hasRole(ctx, "auditor")

	if !isAdmin && !isAuditor {
		return nil, fmt.Errorf("unauthorized: admin or auditor role required")
	}

	budget, err := c.GetBudget(ctx, versionID)
	if err != nil {
		return nil, err
	}

	consumptions, err := c.GetConsumptionHistory(ctx, versionID)
	if err != nil {
		return nil, err
	}

	// Calculate statistics
	var totalQueries int = len(consumptions)
	var avgEpsilon float64 = 0
	if totalQueries > 0 {
		avgEpsilon = budget.ConsumedBudget / float64(totalQueries)
	}

	audit := map[string]interface{}{
		"versionID":        versionID,
		"totalBudget":      budget.TotalBudget,
		"consumedBudget":   budget.ConsumedBudget,
		"remainingBudget":  budget.RemainingBudget,
		"utilizationRate":  (budget.ConsumedBudget / budget.TotalBudget) * 100,
		"totalQueries":     totalQueries,
		"avgEpsilonPerQuery": avgEpsilon,
		"createdAt":        budget.CreatedAt,
		"lastConsumedAt":   budget.LastConsumedAt,
		"consumptions":     consumptions,
	}

	return audit, nil
}

// ========================================================================
// Helper Functions
// ========================================================================

// verifyZKProof verifies a zero-knowledge proof (placeholder)
func (c *DPBudgetContract) verifyZKProof(proof string) bool {
	// TODO: Integrate actual ZK proof verification in Phase 3
	// For now, accept non-empty proofs
	return proof != ""
}

// hasRole checks if the caller has a specific role
func (c *DPBudgetContract) hasRole(
	ctx contractapi.TransactionContextInterface,
	role string,
) (bool, error) {
	val, ok, err := ctx.GetClientIdentity().GetAttributeValue("role")
	if err != nil {
		return false, err
	}
	if !ok {
		return false, nil
	}

	return val == role, nil
}
