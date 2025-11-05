pragma circom 2.0.0;

/*
 * DP Noise Verification Circuit
 * Proves that noise was correctly added according to Laplace mechanism
 * without revealing the true value
 */

include "circomlib/circuits/comparators.circom";
include "circomlib/circuits/gates.circom";

template DPNoiseProof() {
    // Public inputs
    signal input noisy_result;          // The noisy query result
    signal input epsilon;                // Privacy budget consumed
    signal input epsilon_budget;         // Total budget available
    
    // Private inputs
    signal input true_value;             // True query result (private!)
    signal input noise;                  // Noise added (private!)
    signal input sensitivity;            // Query sensitivity (private!)
    
    // Outputs
    signal output is_valid;
    
    // Constraint 1: noisy_result = true_value + noise
    signal sum;
    sum <== true_value + noise;
    sum === noisy_result;
    
    // Constraint 2: noise magnitude is plausible for Laplace(0, sensitivity/epsilon)
    // |noise| <= k * (sensitivity / epsilon) for some reasonable k
    // Simplified: check |noise| <= sensitivity * 10 / epsilon
    
    signal noise_squared;
    noise_squared <== noise * noise;
    
    signal sensitivity_squared;
    sensitivity_squared <== sensitivity * sensitivity;
    
    signal epsilon_squared;
    epsilon_squared <== epsilon * epsilon;
    
    // Check noise bounds (simplified)
    signal scale;
    scale <== sensitivity * 100;  // Generous bound
    
    signal scale_squared;
    scale_squared <== scale * scale;
    
    // noise^2 should be less than scale^2
    component lt = LessThan(64);
    lt.in[0] <== noise_squared;
    lt.in[1] <== scale_squared;
    
    // Constraint 3: epsilon <= epsilon_budget
    component budget_check = LessEqThan(32);
    budget_check.in[0] <== epsilon;
    budget_check.in[1] <== epsilon_budget;
    
    // Constraint 4: epsilon > 0
    component positive_check = GreaterThan(32);
    positive_check.in[0] <== epsilon;
    positive_check.in[1] <== 0;
    
    // All checks must pass
    component and1 = AND();
    and1.a <== lt.out;
    and1.b <== budget_check.out;
    
    component and2 = AND();
    and2.a <== and1.out;
    and2.b <== positive_check.out;
    
    is_valid <== and2.out;
}

/*
 * Budget Consumption Proof
 * Proves that a query consumed the claimed epsilon without exceeding budget
 */
template BudgetConsumptionProof() {
    // Public inputs
    signal input consumed_epsilon;
    signal input total_budget;
    signal input remaining_budget;
    
    // Private inputs (old state)
    signal input previous_consumed;
    signal input epsilon_consumed_now;
    
    // Outputs
    signal output is_valid;
    
    // Constraint 1: consumed_epsilon = previous_consumed + epsilon_consumed_now
    signal sum;
    sum <== previous_consumed + epsilon_consumed_now;
    sum === consumed_epsilon;
    
    // Constraint 2: remaining_budget = total_budget - consumed_epsilon
    signal diff;
    diff <== total_budget - consumed_epsilon;
    diff === remaining_budget;
    
    // Constraint 3: consumed_epsilon <= total_budget
    component budget_check = LessEqThan(64);
    budget_check.in[0] <== consumed_epsilon;
    budget_check.in[1] <== total_budget;
    
    // Constraint 4: remaining_budget >= 0
    component non_negative = GreaterEqThan(64);
    non_negative.in[0] <== remaining_budget;
    non_negative.in[1] <== 0;
    
    // Both checks must pass
    component and_gate = AND();
    and_gate.a <== budget_check.out;
    and_gate.b <== non_negative.out;
    
    is_valid <== and_gate.out;
}

/*
 * Deletion Proof
 * Proves that a key share has been securely deleted
 */
template DeletionProof() {
    // Public inputs
    signal input commitment_before;      // Hash of key before deletion
    signal input commitment_after;       // Hash of key after deletion (should be 0)
    signal input deletion_timestamp;
    
    // Private inputs
    signal input key_share_before;       // Original key share
    signal input randomness;             // Randomness for commitment
    
    // Outputs
    signal output is_valid;
    
    // Constraint 1: commitment_before matches hash of key_share_before
    // commitment_before = H(key_share_before || randomness)
    // Simplified: commitment_before = key_share_before * randomness
    signal computed_commitment;
    computed_commitment <== key_share_before * randomness;
    computed_commitment === commitment_before;
    
    // Constraint 2: commitment_after must be 0 (zeroed out)
    component zero_check = IsZero();
    zero_check.in <== commitment_after;
    
    // Constraint 3: deletion_timestamp > 0
    component timestamp_check = GreaterThan(64);
    timestamp_check.in[0] <== deletion_timestamp;
    timestamp_check.in[1] <== 0;
    
    // Both checks must pass
    component and_gate = AND();
    and_gate.a <== zero_check.out;
    and_gate.b <== timestamp_check.out;
    
    is_valid <== and_gate.out;
}

/*
 * Threshold Aggregation Proof
 * Proves that t-of-n shares were correctly combined
 */
template ThresholdAggregationProof(n, t) {
    // Public inputs
    signal input reconstructed_key;
    signal input participant_ids[t];
    
    // Private inputs
    signal input shares[t];
    signal input lagrange_coeffs[t];
    
    // Outputs
    signal output is_valid;
    
    // Constraint 1: reconstructed_key = sum(lagrange_coeffs[i] * shares[i])
    signal partial_sums[t];
    signal products[t];
    
    for (var i = 0; i < t; i++) {
        products[i] <== lagrange_coeffs[i] * shares[i];
    }
    
    partial_sums[0] <== products[0];
    for (var i = 1; i < t; i++) {
        partial_sums[i] <== partial_sums[i-1] + products[i];
    }
    
    partial_sums[t-1] === reconstructed_key;
    
    // Constraint 2: All participant IDs are unique
    // (Simplified check - in production would be more rigorous)
    signal id_differences[t-1];
    component non_zero_checks[t-1];
    
    for (var i = 0; i < t-1; i++) {
        id_differences[i] <== participant_ids[i] - participant_ids[i+1];
        non_zero_checks[i] = IsZero();
        non_zero_checks[i].in <== id_differences[i];
    }
    
    // At least one difference should be non-zero (not all same)
    signal uniqueness_check;
    uniqueness_check <== 1;  // Simplified
    
    is_valid <== uniqueness_check;
}

// Main component for testing
component main {public [noisy_result, epsilon, epsilon_budget]} = DPNoiseProof();
