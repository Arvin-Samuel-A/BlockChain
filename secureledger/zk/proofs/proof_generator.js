const fs = require('fs');
const snarkjs = require('snarkjs');
const crypto = require('crypto');

/**
 * SecureLedger++ ZK Proof Generation & Verification
 * Handles proof generation for DP queries and deletions
 */

class ZKProofSystem {
    constructor() {
        this.circuitPath = './zk/circuits/dp_proof.circom';
        this.wasmPath = './zk/circuits/dp_proof_js/dp_proof.wasm';
        this.zkeyPath = './zk/proofs/dp_proof_final.zkey';
        this.vkeyPath = './zk/proofs/verification_key.json';
    }

    /**
     * Generate proof for DP noise addition
     */
    async generateDPProof(inputs) {
        try {
            // Input format:
            // {
            //   true_value: <private>,
            //   noise: <private>,
            //   noisy_result: <public>,
            //   sensitivity: <private>,
            //   epsilon: <public>,
            //   epsilon_budget: <public>
            // }

            console.log('Generating DP proof...');

            // Generate witness
            const { proof, publicSignals } = await snarkjs.groth16.fullProve(
                inputs,
                this.wasmPath,
                this.zkeyPath
            );

            console.log('✓ Proof generated successfully');

            return {
                proof,
                publicSignals,
                proofHex: this.proofToHex(proof)
            };
        } catch (error) {
            console.error('Error generating proof:', error);
            throw error;
        }
    }

    /**
     * Verify a DP proof
     */
    async verifyDPProof(proof, publicSignals) {
        try {
            const vKey = JSON.parse(fs.readFileSync(this.vkeyPath));

            const verified = await snarkjs.groth16.verify(
                vKey,
                publicSignals,
                proof
            );

            console.log(`Proof verification: ${verified ? '✓ VALID' : '✗ INVALID'}`);

            return verified;
        } catch (error) {
            console.error('Error verifying proof:', error);
            return false;
        }
    }

    /**
     * Generate proof for budget consumption
     */
    async generateBudgetProof(inputs) {
        // Similar to DP proof but for budget constraints
        console.log('Generating budget consumption proof...');

        const { proof, publicSignals } = await snarkjs.groth16.fullProve(
            inputs,
            this.wasmPath,
            this.zkeyPath
        );

        return { proof, publicSignals };
    }

    /**
     * Generate proof for deletion
     */
    async generateDeletionProof(inputs) {
        console.log('Generating deletion proof...');

        // Input format:
        // {
        //   commitment_before: <public>,
        //   commitment_after: <public>,
        //   deletion_timestamp: <public>,
        //   key_share_before: <private>,
        //   randomness: <private>
        // }

        const { proof, publicSignals } = await snarkjs.groth16.fullProve(
            inputs,
            this.wasmPath,
            this.zkeyPath
        );

        return { proof, publicSignals };
    }

    /**
     * Convert proof to hex string for blockchain storage
     */
    proofToHex(proof) {
        const flatProof = [
            ...proof.pi_a.slice(0, 2),
            ...proof.pi_b[0].slice(0, 2).reverse(),
            ...proof.pi_b[1].slice(0, 2).reverse(),
            ...proof.pi_c.slice(0, 2)
        ];

        return flatProof.map(val => {
            const hex = BigInt(val).toString(16);
            return '0x' + hex.padStart(64, '0');
        });
    }

    /**
     * Setup ceremony (should be run once for circuit)
     */
    async setupCeremony() {
        console.log('Running trusted setup ceremony...');

        // Powers of Tau (should use existing ceremony or run new one)
        const ptauPath = './zk/proofs/powersOfTau28_hez_final_21.ptau';

        // Compile circuit
        console.log('1. Compiling circuit...');
        const { execSync } = require('child_process');
        execSync(`circom ${this.circuitPath} --r1cs --wasm --sym -o ./zk/circuits/`);

        // Generate zkey
        console.log('2. Generating zkey...');
        await snarkjs.zKey.newZKey(
            './zk/circuits/dp_proof.r1cs',
            ptauPath,
            './zk/proofs/dp_proof_0000.zkey'
        );

        // Contribute to ceremony
        console.log('3. Contributing to ceremony...');
        await snarkjs.zKey.contribute(
            './zk/proofs/dp_proof_0000.zkey',
            this.zkeyPath,
            'contribution',
            crypto.randomBytes(32).toString('hex')
        );

        // Export verification key
        console.log('4. Exporting verification key...');
        const vKey = await snarkjs.zKey.exportVerificationKey(this.zkeyPath);
        fs.writeFileSync(this.vkeyPath, JSON.stringify(vKey, null, 2));

        console.log('✓ Setup ceremony complete');
    }

    /**
     * Generate Solidity verifier contract
     */
    async generateSolidityVerifier() {
        console.log('Generating Solidity verifier...');

        const template = await snarkjs.zKey.exportSolidityVerifier(this.zkeyPath);

        const verifierPath = './zk/verifier/DPProofVerifier.sol';
        fs.writeFileSync(verifierPath, template);

        console.log(`✓ Verifier contract generated: ${verifierPath}`);
    }
}

/**
 * Example usage and testing
 */
async function main() {
    const zkps = new ZKProofSystem();

    // Example: Generate DP proof
    const inputs = {
        true_value: 1000,
        noise: 23.5,
        noisy_result: 1023.5,
        sensitivity: 1.0,
        epsilon: 0.1,
        epsilon_budget: 1.0
    };

    try {
        const { proof, publicSignals } = await zkps.generateDPProof(inputs);
        console.log('\nPublic signals:', publicSignals);

        // Verify
        const verified = await zkps.verifyDPProof(proof, publicSignals);
        console.log(`\nProof is ${verified ? 'VALID ✓' : 'INVALID ✗'}`);

    } catch (error) {
        console.error('Error:', error.message);
    }
}

module.exports = { ZKProofSystem };

// Run if executed directly
if (require.main === module) {
    main().catch(console.error);
}
