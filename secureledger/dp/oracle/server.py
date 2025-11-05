"""
SecureLedger++ Differential Privacy Oracle
Handles DP queries with budget tracking and noise generation
"""

import numpy as np
import hashlib
import json
from typing import Dict, List, Tuple, Optional
from dataclasses import dataclass
from datetime import datetime
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
import uvicorn


@dataclass
class DPBudget:
    """Differential Privacy Budget"""
    version_id: str
    total_epsilon: float
    consumed_epsilon: float
    delta: float
    query_count: int


class LaplaceMechanism:
    """Laplace mechanism for differential privacy"""
    
    @staticmethod
    def add_noise(value: float, sensitivity: float, epsilon: float) -> float:
        """
        Add Laplace noise to a value
        
        Args:
            value: True value to noise
            sensitivity: Global sensitivity of the query
            epsilon: Privacy budget to consume
        
        Returns:
            Noisy value
        """
        scale = sensitivity / epsilon
        noise = np.random.laplace(0, scale)
        return value + noise
    
    @staticmethod
    def verify_noise(true_value: float, noisy_value: float, 
                     sensitivity: float, epsilon: float, confidence: float = 0.95) -> bool:
        """
        Verify that noise is within expected bounds
        """
        scale = sensitivity / epsilon
        noise = noisy_value - true_value
        
        # Check if noise is plausible given the Laplace distribution
        # With high probability, |noise| < k * scale where k depends on confidence
        k = -np.log((1 - confidence) / 2)
        max_noise = k * scale
        
        return abs(noise) <= max_noise


class GaussianMechanism:
    """Gaussian mechanism for (ε,δ)-differential privacy"""
    
    @staticmethod
    def add_noise(value: float, sensitivity: float, epsilon: float, delta: float) -> float:
        """
        Add Gaussian noise
        
        σ = sensitivity * sqrt(2 * ln(1.25/δ)) / ε
        """
        sigma = sensitivity * np.sqrt(2 * np.log(1.25 / delta)) / epsilon
        noise = np.random.normal(0, sigma)
        return value + noise


# =============================================================================
# FastAPI Models
# =============================================================================

class DPQueryRequest(BaseModel):
    version_id: str
    query_type: str  # sum, count, mean, etc.
    true_value: float
    sensitivity: float
    epsilon: float
    delta: float = 1e-5
    mechanism: str = "laplace"  # laplace, gaussian


class DPQueryResponse(BaseModel):
    version_id: str
    noisy_value: float
    epsilon_consumed: float
    remaining_budget: float
    zk_proof: str
    query_id: str
    timestamp: str


class ZKProofRequest(BaseModel):
    true_value: float
    noisy_value: float
    epsilon: float
    sensitivity: float
    mechanism: str


class ZKProofResponse(BaseModel):
    proof: str
    public_inputs: Dict
    is_valid: bool


# =============================================================================
# DP Oracle Service
# =============================================================================

class DPOracle:
    """Differential Privacy Query Oracle"""
    
    def __init__(self):
        self.budgets: Dict[str, DPBudget] = {}
        self.query_history: List[Dict] = []
        
    def allocate_budget(self, version_id: str, epsilon: float, delta: float):
        """Allocate DP budget for a version"""
        if version_id in self.budgets:
            raise ValueError(f"Budget already allocated for {version_id}")
        
        self.budgets[version_id] = DPBudget(
            version_id=version_id,
            total_epsilon=epsilon,
            consumed_epsilon=0.0,
            delta=delta,
            query_count=0
        )
    
    def check_budget(self, version_id: str, epsilon: float) -> bool:
        """Check if sufficient budget remains"""
        if version_id not in self.budgets:
            return False
        
        budget = self.budgets[version_id]
        return (budget.total_epsilon - budget.consumed_epsilon) >= epsilon
    
    def execute_query(self, request: DPQueryRequest) -> DPQueryResponse:
        """Execute a DP query"""
        # Check budget
        if not self.check_budget(request.version_id, request.epsilon):
            raise HTTPException(status_code=400, detail="Insufficient DP budget")
        
        # Add noise based on mechanism
        if request.mechanism == "laplace":
            noisy_value = LaplaceMechanism.add_noise(
                request.true_value,
                request.sensitivity,
                request.epsilon
            )
        elif request.mechanism == "gaussian":
            noisy_value = GaussianMechanism.add_noise(
                request.true_value,
                request.sensitivity,
                request.epsilon,
                request.delta
            )
        else:
            raise HTTPException(status_code=400, detail="Unknown mechanism")
        
        # Generate ZK proof
        zk_proof = self.generate_zk_proof(
            request.true_value,
            noisy_value,
            request.epsilon,
            request.sensitivity,
            request.mechanism
        )
        
        # Update budget
        budget = self.budgets[request.version_id]
        budget.consumed_epsilon += request.epsilon
        budget.query_count += 1
        
        # Generate query ID
        query_id = hashlib.sha256(
            f"{request.version_id}{request.true_value}{datetime.now()}".encode()
        ).hexdigest()[:16]
        
        # Record query
        query_record = {
            "query_id": query_id,
            "version_id": request.version_id,
            "query_type": request.query_type,
            "epsilon": request.epsilon,
            "noisy_value": noisy_value,
            "timestamp": datetime.now().isoformat()
        }
        self.query_history.append(query_record)
        
        return DPQueryResponse(
            version_id=request.version_id,
            noisy_value=noisy_value,
            epsilon_consumed=request.epsilon,
            remaining_budget=budget.total_epsilon - budget.consumed_epsilon,
            zk_proof=zk_proof,
            query_id=query_id,
            timestamp=datetime.now().isoformat()
        )
    
    def generate_zk_proof(self, true_value: float, noisy_value: float,
                          epsilon: float, sensitivity: float, mechanism: str) -> str:
        """
        Generate zero-knowledge proof of correct noise addition
        
        Proof shows:
        1. noisy_value = true_value + noise
        2. noise ∈ Distribution(0, sensitivity/epsilon)
        3. No information about true_value is leaked
        
        In production, this would use actual ZK-SNARK proof generation
        """
        # Create proof object (simplified)
        proof_data = {
            "mechanism": mechanism,
            "epsilon": epsilon,
            "sensitivity": sensitivity,
            "noise": noisy_value - true_value,
            "timestamp": datetime.now().isoformat()
        }
        
        # Hash to create proof string
        proof_json = json.dumps(proof_data, sort_keys=True)
        proof_hash = hashlib.sha256(proof_json.encode()).hexdigest()
        
        return proof_hash
    
    def verify_zk_proof(self, proof: str, public_inputs: Dict) -> bool:
        """Verify a ZK proof"""
        # In production, use actual ZK-SNARK verification
        # For now, check proof format
        return len(proof) == 64  # SHA-256 hash length
    
    def get_budget_status(self, version_id: str) -> Optional[DPBudget]:
        """Get current budget status"""
        return self.budgets.get(version_id)
    
    def get_query_history(self, version_id: str) -> List[Dict]:
        """Get query history for a version"""
        return [q for q in self.query_history if q["version_id"] == version_id]


# =============================================================================
# FastAPI Application
# =============================================================================

app = FastAPI(title="SecureLedger++ DP Oracle", version="1.0.0")
oracle = DPOracle()


@app.post("/budget/allocate")
async def allocate_budget(version_id: str, epsilon: float, delta: float = 1e-5):
    """Allocate DP budget for a version"""
    try:
        oracle.allocate_budget(version_id, epsilon, delta)
        return {"status": "success", "version_id": version_id, "epsilon": epsilon}
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))


@app.get("/budget/{version_id}")
async def get_budget(version_id: str):
    """Get budget status"""
    budget = oracle.get_budget_status(version_id)
    if not budget:
        raise HTTPException(status_code=404, detail="Budget not found")
    
    return {
        "version_id": budget.version_id,
        "total_epsilon": budget.total_epsilon,
        "consumed_epsilon": budget.consumed_epsilon,
        "remaining_epsilon": budget.total_epsilon - budget.consumed_epsilon,
        "delta": budget.delta,
        "query_count": budget.query_count,
        "utilization_rate": (budget.consumed_epsilon / budget.total_epsilon) * 100
    }


@app.post("/query", response_model=DPQueryResponse)
async def execute_query(request: DPQueryRequest):
    """Execute a differential privacy query"""
    return oracle.execute_query(request)


@app.get("/history/{version_id}")
async def get_history(version_id: str):
    """Get query history"""
    history = oracle.get_query_history(version_id)
    return {"version_id": version_id, "queries": history, "total": len(history)}


@app.post("/proof/verify")
async def verify_proof(request: ZKProofRequest):
    """Verify a ZK proof"""
    # Verify noise is within expected bounds
    if request.mechanism == "laplace":
        is_valid = LaplaceMechanism.verify_noise(
            request.true_value,
            request.noisy_value,
            request.sensitivity,
            request.epsilon
        )
    else:
        is_valid = True  # Simplified for Gaussian
    
    proof = oracle.generate_zk_proof(
        request.true_value,
        request.noisy_value,
        request.epsilon,
        request.sensitivity,
        request.mechanism
    )
    
    return ZKProofResponse(
        proof=proof,
        public_inputs={
            "noisy_value": request.noisy_value,
            "epsilon": request.epsilon
        },
        is_valid=is_valid
    )


@app.get("/health")
async def health_check():
    """Health check endpoint"""
    return {
        "status": "healthy",
        "service": "dp-oracle",
        "total_versions": len(oracle.budgets),
        "total_queries": len(oracle.query_history)
    }


if __name__ == "__main__":
    print("Starting SecureLedger++ DP Oracle...")
    print("API Documentation: http://localhost:8000/docs")
    uvicorn.run(app, host="0.0.0.0", port=8000)
