package main

import (
	"log"

	"github.com/hyperledger/fabric-contract-api-go/contractapi"
	"github.com/vit/secureledger/chaincode/contracts/registry"
)

func main() {
	assetContract := new(registry.AssetVersionContract)
	budgetContract := new(registry.DPBudgetContract)
	pointerContract := new(registry.PointerContract)
	deletionContract := new(registry.DeletionProofContract)

	chaincode, err := contractapi.NewChaincode(
		assetContract,
		budgetContract,
		pointerContract,
		deletionContract,
	)

	if err != nil {
		log.Panicf("Error creating SecureLedger chaincode: %v", err)
	}

	if err := chaincode.Start(); err != nil {
		log.Panicf("Error starting SecureLedger chaincode: %v", err)
	}
}
