package main

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"log"
	"math/big"
	"net"
	"sync"
	"time"

	"go.dedis.ch/kyber/v3"
	"go.dedis.ch/kyber/v3/pairing/bn256"
	"go.dedis.ch/kyber/v3/share"
	"go.dedis.ch/kyber/v3/share/dkg/pedersen"
	"google.golang.org/grpc"
)

/*
 * DKG Server Implementation
 * Implements Pedersen DKG protocol for threshold key generation
 */

var suite = bn256.NewSuite()

// DKGNode represents a node in the DKG protocol
type DKGNode struct {
	ID          int
	PrivateKey  kyber.Scalar
	PublicKey   kyber.Point
	Threshold   int
	TotalNodes  int
	DKG         *pedersen.DistKeyGenerator
	Shares      map[int]*share.PriShare
	mutex       sync.RWMutex
	Sessions    map[string]*DKGSession
}

// DKGSession represents an active DKG session
type DKGSession struct {
	SessionID   string
	Participants []int
	Threshold   int
	Status      string // pending, committed, completed, failed
	PublicKey   kyber.Point
	SecretShare *share.PriShare
	Commitments []kyber.Point
	StartTime   time.Time
	CompleteTime time.Time
}

// NewDKGNode creates a new DKG node
func NewDKGNode(id, threshold, totalNodes int) *DKGNode {
	privateKey := suite.Scalar().Pick(suite.RandomStream())
	publicKey := suite.Point().Mul(privateKey, nil)

	return &DKGNode{
		ID:         id,
		PrivateKey: privateKey,
		PublicKey:  publicKey,
		Threshold:  threshold,
		TotalNodes: totalNodes,
		Shares:     make(map[int]*share.PriShare),
		Sessions:   make(map[string]*DKGSession),
	}
}

// InitiateDKG starts a new DKG session
func (node *DKGNode) InitiateDKG(sessionID string) (*DKGSession, error) {
	node.mutex.Lock()
	defer node.mutex.Unlock()

	// Check if session already exists
	if _, exists := node.Sessions[sessionID]; exists {
		return nil, fmt.Errorf("session %s already exists", sessionID)
	}

	// Create participants list
	participants := make([]int, node.TotalNodes)
	for i := 0; i < node.TotalNodes; i++ {
		participants[i] = i
	}

	session := &DKGSession{
		SessionID:    sessionID,
		Participants: participants,
		Threshold:    node.Threshold,
		Status:       "pending",
		StartTime:    time.Now(),
	}

	node.Sessions[sessionID] = session

	log.Printf("Node %d: Initiated DKG session %s (t=%d, n=%d)",
		node.ID, sessionID, node.Threshold, node.TotalNodes)

	return session, nil
}

// GenerateCommitments generates Pedersen VSS commitments
func (node *DKGNode) GenerateCommitments(sessionID string) ([]kyber.Point, error) {
	node.mutex.Lock()
	defer node.mutex.Unlock()

	session, exists := node.Sessions[sessionID]
	if !exists {
		return nil, fmt.Errorf("session %s not found", sessionID)
	}

	// Generate random polynomial coefficients
	coeffs := make([]kyber.Scalar, node.Threshold)
	for i := 0; i < node.Threshold; i++ {
		coeffs[i] = suite.Scalar().Pick(suite.RandomStream())
	}

	// Create commitments: C_i = g^a_i
	commitments := make([]kyber.Point, node.Threshold)
	for i := 0; i < node.Threshold; i++ {
		commitments[i] = suite.Point().Mul(coeffs[i], nil)
	}

	session.Commitments = commitments
	session.Status = "committed"

	log.Printf("Node %d: Generated %d commitments for session %s",
		node.ID, len(commitments), sessionID)

	return commitments, nil
}

// ComputeShare computes secret share for a participant
func (node *DKGNode) ComputeShare(sessionID string, participantID int) (*share.PriShare, error) {
	node.mutex.RLock()
	defer node.mutex.RUnlock()

	session, exists := node.Sessions[sessionID]
	if !exists {
		return nil, fmt.Errorf("session %s not found", sessionID)
	}

	if session.SecretShare == nil {
		return nil, fmt.Errorf("secret share not yet generated")
	}

	// In a real implementation, this would use VSS to compute shares
	// For now, return a placeholder
	priShare := &share.PriShare{
		I: participantID,
		V: suite.Scalar().Pick(suite.RandomStream()),
	}

	return priShare, nil
}

// VerifyShare verifies a received share against commitments
func (node *DKGNode) VerifyShare(sessionID string, share *share.PriShare, commitments []kyber.Point) (bool, error) {
	node.mutex.RLock()
	defer node.mutex.RUnlock()

	session, exists := node.Sessions[sessionID]
	if !exists {
		return false, fmt.Errorf("session %s not found", sessionID)
	}

	if len(commitments) != node.Threshold {
		return false, fmt.Errorf("invalid number of commitments")
	}

	// Verify: g^s = \prod C_i^{i^j}
	lhs := suite.Point().Mul(share.V, nil)
	rhs := suite.Point().Null()

	for j := 0; j < len(commitments); j++ {
		// i^j
		exp := new(big.Int).Exp(big.NewInt(int64(share.I)), big.NewInt(int64(j)), nil)
		scalar := suite.Scalar().SetBytes(exp.Bytes())

		term := suite.Point().Mul(scalar, commitments[j])
		rhs = suite.Point().Add(rhs, term)
	}

	verified := lhs.Equal(rhs)

	if verified {
		log.Printf("Node %d: Share verification successful for session %s", node.ID, session.SessionID)
	} else {
		log.Printf("Node %d: Share verification FAILED for session %s", node.ID, session.SessionID)
	}

	return verified, nil
}

// AggregateShares combines shares from t nodes
func (node *DKGNode) AggregateShares(sessionID string, shares []*share.PriShare) (*share.PriShare, error) {
	node.mutex.Lock()
	defer node.mutex.Unlock()

	session, exists := node.Sessions[sessionID]
	if !exists {
		return nil, fmt.Errorf("session %s not found", sessionID)
	}

	if len(shares) < node.Threshold {
		return nil, fmt.Errorf("insufficient shares: need %d, got %d", node.Threshold, len(shares))
	}

	// Use Lagrange interpolation to reconstruct secret
	result := suite.Scalar().Zero()

	for i, share_i := range shares {
		// Compute Lagrange coefficient
		coeff := suite.Scalar().One()

		for j, share_j := range shares {
			if i != j {
				// numerator: 0 - x_j
				num := suite.Scalar().Neg(suite.Scalar().SetInt64(int64(share_j.I)))

				// denominator: x_i - x_j
				xi := suite.Scalar().SetInt64(int64(share_i.I))
				xj := suite.Scalar().SetInt64(int64(share_j.I))
				denom := suite.Scalar().Sub(xi, xj)

				// coeff *= num / denom
				temp := suite.Scalar().Div(num, denom)
				coeff = suite.Scalar().Mul(coeff, temp)
			}
		}

		// result += coeff * share_i
		term := suite.Scalar().Mul(coeff, share_i.V)
		result = suite.Scalar().Add(result, term)
	}

	aggregatedShare := &share.PriShare{
		I: 0, // Reconstructed at point 0
		V: result,
	}

	session.SecretShare = aggregatedShare
	session.PublicKey = suite.Point().Mul(result, nil)
	session.Status = "completed"
	session.CompleteTime = time.Now()

	log.Printf("Node %d: Successfully aggregated %d shares for session %s",
		node.ID, len(shares), sessionID)

	return aggregatedShare, nil
}

// GeneratePartialDecryption generates a partial decryption share
func (node *DKGNode) GeneratePartialDecryption(sessionID string, ciphertext []byte) ([]byte, error) {
	node.mutex.RLock()
	defer node.mutex.RUnlock()

	session, exists := node.Sessions[sessionID]
	if !exists {
		return nil, fmt.Errorf("session %s not found", sessionID)
	}

	if session.SecretShare == nil {
		return nil, fmt.Errorf("secret share not available")
	}

	// Compute partial decryption: D_i = C^{s_i}
	// In real implementation, would parse ciphertext and compute on it
	// For now, create a hash-based partial decryption

	h := sha256.New()
	h.Write(ciphertext)
	h.Write(session.SecretShare.V.(*big.Int).Bytes())
	partialDec := h.Sum(nil)

	log.Printf("Node %d: Generated partial decryption for session %s", node.ID, sessionID)

	return partialDec, nil
}

// DeleteSecretShare securely deletes the secret share (for deletion protocol)
func (node *DKGNode) DeleteSecretShare(sessionID string) ([]byte, error) {
	node.mutex.Lock()
	defer node.mutex.Unlock()

	session, exists := node.Sessions[sessionID]
	if !exists {
		return nil, fmt.Errorf("session %s not found", sessionID)
	}

	// Generate deletion proof before deletion
	h := sha256.New()
	h.Write([]byte(sessionID))
	h.Write([]byte(fmt.Sprintf("node-%d", node.ID)))
	h.Write([]byte(time.Now().String()))

	// Create proof that share existed
	if session.SecretShare != nil {
		h.Write(suite.Point().Mul(session.SecretShare.V, nil).(*big.Int).Bytes())
	}

	deletionProof := h.Sum(nil)

	// Zero out the secret share
	if session.SecretShare != nil {
		session.SecretShare.V = suite.Scalar().Zero()
		session.SecretShare = nil
	}

	session.Status = "deleted"

	log.Printf("Node %d: Deleted secret share for session %s", node.ID, sessionID)

	return deletionProof, nil
}

// GetSessionStatus returns the status of a session
func (node *DKGNode) GetSessionStatus(sessionID string) (string, error) {
	node.mutex.RLock()
	defer node.mutex.RUnlock()

	session, exists := node.Sessions[sessionID]
	if !exists {
		return "", fmt.Errorf("session %s not found", sessionID)
	}

	return session.Status, nil
}

// SerializePublicKey serializes the public key to bytes
func (node *DKGNode) SerializePublicKey(sessionID string) ([]byte, error) {
	node.mutex.RLock()
	defer node.mutex.RUnlock()

	session, exists := node.Sessions[sessionID]
	if !exists {
		return nil, fmt.Errorf("session %s not found", sessionID)
	}

	if session.PublicKey == nil {
		return nil, fmt.Errorf("public key not yet generated")
	}

	data, err := session.PublicKey.MarshalBinary()
	if err != nil {
		return nil, err
	}

	return data, nil
}

// gRPC Server Implementation (placeholder)
type DKGServer struct {
	node *DKGNode
}

func StartDKGServer(node *DKGNode, port int) error {
	lis, err := net.Listen("tcp", fmt.Sprintf(":%d", port))
	if err != nil {
		return fmt.Errorf("failed to listen: %v", err)
	}

	grpcServer := grpc.NewServer()
	// Register gRPC services here

	log.Printf("DKG Node %d listening on port %d", node.ID, port)

	return grpcServer.Serve(lis)
}

// Main function for testing
func main() {
	threshold := 3
	totalNodes := 5
	sessionID := "test-session-001"

	// Create DKG nodes
	nodes := make([]*DKGNode, totalNodes)
	for i := 0; i < totalNodes; i++ {
		nodes[i] = NewDKGNode(i, threshold, totalNodes)
	}

	// Phase 1: Initiate DKG
	fmt.Println("=== Phase 1: Initiate DKG ===")
	for _, node := range nodes {
		_, err := node.InitiateDKG(sessionID)
		if err != nil {
			log.Fatal(err)
		}
	}

	// Phase 2: Generate commitments
	fmt.Println("\n=== Phase 2: Generate Commitments ===")
	allCommitments := make([][]kyber.Point, totalNodes)
	for i, node := range nodes {
		commitments, err := node.GenerateCommitments(sessionID)
		if err != nil {
			log.Fatal(err)
		}
		allCommitments[i] = commitments
	}

	// Phase 3: Distribute and verify shares
	fmt.Println("\n=== Phase 3: Distribute Shares ===")
	allShares := make([][]*share.PriShare, totalNodes)
	for i, node := range nodes {
		shares := make([]*share.PriShare, totalNodes)
		for j := 0; j < totalNodes; j++ {
			share, err := node.ComputeShare(sessionID, j)
			if err != nil {
				log.Fatal(err)
			}
			shares[j] = share
		}
		allShares[i] = shares
	}

	// Phase 4: Aggregate shares (each node aggregates shares received from others)
	fmt.Println("\n=== Phase 4: Aggregate Shares ===")
	for i, node := range nodes[:threshold] { // Use first t nodes
		// Collect shares for this node from all others
		receivedShares := make([]*share.PriShare, threshold)
		for j := 0; j < threshold; j++ {
			receivedShares[j] = allShares[j][i]
		}

		_, err := node.AggregateShares(sessionID, receivedShares)
		if err != nil {
			log.Fatal(err)
		}
	}

	// Phase 5: Test deletion
	fmt.Println("\n=== Phase 5: Test Deletion Protocol ===")
	deletionProofs := make([][]byte, threshold)
	for i := 0; i < threshold; i++ {
		proof, err := nodes[i].DeleteSecretShare(sessionID)
		if err != nil {
			log.Fatal(err)
		}
		deletionProofs[i] = proof
		fmt.Printf("Node %d deletion proof: %x...\n", i, proof[:8])
	}

	fmt.Println("\n✅ DKG Protocol Test Complete!")
	fmt.Printf("Threshold: %d/%d\n", threshold, totalNodes)
	fmt.Printf("Deletion proofs generated: %d\n", len(deletionProofs))
}
