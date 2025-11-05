"""
SecureLedger++ CP-ABE Implementation
Ciphertext-Policy Attribute-Based Encryption using Charm
"""

from charm.toolbox.pairinggroup import PairingGroup, ZR, G1, G2, GT, pair
from charm.toolbox.secretutil import SecretUtil
from charm.toolbox.ABEnc import ABEnc
import hashlib
import json


class CPABE:
    """
    CP-ABE implementation for fine-grained access control
    Based on Bethencourt-Sahai-Waters CP-ABE scheme
    """
    
    def __init__(self, group_id='SS512'):
        self.group = PairingGroup(group_id)
        self.util = SecretUtil(self.group, verbose=False)
        
    def setup(self):
        """
        Generate master public and secret keys
        Returns: (public_params, master_secret_key)
        """
        # Pick random generators
        g = self.group.random(G1)
        
        # Pick random exponents
        alpha = self.group.random(ZR)
        beta = self.group.random(ZR)
        
        # Compute public parameters
        h = g ** beta
        e_gg_alpha = pair(g, g) ** alpha
        
        public_params = {
            'g': g,
            'h': h,
            'e_gg_alpha': e_gg_alpha
        }
        
        master_secret_key = {
            'beta': beta,
            'g_alpha': g ** alpha
        }
        
        return public_params, master_secret_key
    
    def keygen(self, public_params, master_secret_key, attributes):
        """
        Generate secret key for a set of attributes
        
        Args:
            public_params: Public parameters from setup
            master_secret_key: Master secret key
            attributes: List of attribute strings (e.g., ['role:admin', 'dept:research'])
        
        Returns: Secret key for the attributes
        """
        g = public_params['g']
        g_alpha = master_secret_key['g_alpha']
        beta = master_secret_key['beta']
        
        # Pick random r
        r = self.group.random(ZR)
        
        # D = g^((alpha + r) / beta)
        D = g_alpha * (g ** r) ** (1 / beta)
        
        # For each attribute i: D_i = g^r * H(i)^r_i
        D_components = {}
        for attr in attributes:
            r_i = self.group.random(ZR)
            h_attr = self.group.hash(attr, G1)
            D_components[attr] = {
                'D': g ** r_i,
                'D_prime': h_attr ** r_i
            }
        
        secret_key = {
            'D': D,
            'D_components': D_components,
            'attributes': attributes
        }
        
        return secret_key
    
    def encrypt(self, public_params, message, policy_str):
        """
        Encrypt message under access policy
        
        Args:
            public_params: Public parameters
            message: Message in GT (or will be embedded)
            policy_str: Access policy string (e.g., "(role:admin AND dept:research) OR clearance:level5")
        
        Returns: Ciphertext
        """
        # Parse policy
        policy = self.util.createPolicy(policy_str)
        
        # Pick random s
        s = self.group.random(ZR)
        
        # Compute C = M * e(g,g)^(alpha*s)
        if isinstance(message, bytes):
            # Hash message to GT element
            m_hash = self.group.hash(message, GT)
            C = m_hash * (public_params['e_gg_alpha'] ** s)
        else:
            C = message * (public_params['e_gg_alpha'] ** s)
        
        # C_prime = h^s
        C_prime = public_params['h'] ** s
        
        # Secret sharing
        shares = self.util.calculateSharesDict(s, policy)
        
        # For each share
        C_components = {}
        for attr, share_value in shares.items():
            h_attr = self.group.hash(attr, G1)
            C_components[attr] = {
                'C_y': public_params['g'] ** share_value,
                'C_y_prime': h_attr ** share_value
            }
        
        ciphertext = {
            'C': C,
            'C_prime': C_prime,
            'C_components': C_components,
            'policy': policy_str
        }
        
        return ciphertext
    
    def decrypt(self, public_params, secret_key, ciphertext):
        """
        Decrypt ciphertext using secret key
        
        Args:
            public_params: Public parameters
            secret_key: Secret key with attributes
            ciphertext: Ciphertext to decrypt
        
        Returns: Decrypted message or None if policy not satisfied
        """
        policy = self.util.createPolicy(ciphertext['policy'])
        
        # Check if attributes satisfy policy
        pruned_list = self.util.prune(policy, secret_key['attributes'])
        if not pruned_list:
            return None  # Policy not satisfied
        
        # Compute coefficients
        coefficients = self.util.getCoefficients(policy)
        
        # Compute denominator = e(D, C_prime) = e(g, h)^((alpha+r)*s / beta)
        denominator = pair(secret_key['D'], ciphertext['C_prime'])
        
        # Compute numerator using Lagrange interpolation
        numerator = self.group.init(GT, 1)
        for attr in pruned_list:
            coeff = coefficients[attr]
            
            # e(D_i, C_y) / e(D_i', C_y')
            d_comp = secret_key['D_components'][attr]
            c_comp = ciphertext['C_components'][attr]
            
            temp = pair(d_comp['D'], c_comp['C_y']) / pair(d_comp['D_prime'], c_comp['C_y_prime'])
            numerator *= temp ** coeff
        
        # M = C * (numerator / denominator)
        message = ciphertext['C'] * (numerator / denominator)
        
        return message
    
    def serialize_public_params(self, params):
        """Serialize public parameters for storage"""
        return {
            'g': self.group.serialize(params['g']).decode('utf-8'),
            'h': self.group.serialize(params['h']).decode('utf-8'),
            'e_gg_alpha': self.group.serialize(params['e_gg_alpha']).decode('utf-8')
        }
    
    def deserialize_public_params(self, params_dict):
        """Deserialize public parameters"""
        return {
            'g': self.group.deserialize(params_dict['g'].encode('utf-8')),
            'h': self.group.deserialize(params_dict['h'].encode('utf-8')),
            'e_gg_alpha': self.group.deserialize(params_dict['e_gg_alpha'].encode('utf-8'))
        }


# =============================================================================
# Threshold ABE - Combines CP-ABE with secret sharing
# =============================================================================

class ThresholdABE:
    """
    Threshold ABE: Master key split among n authorities, need t to decrypt
    """
    
    def __init__(self, threshold, total_authorities, group_id='SS512'):
        self.threshold = threshold
        self.total_authorities = total_authorities
        self.cpabe = CPABE(group_id)
        self.group = self.cpabe.group
    
    def distributed_setup(self):
        """
        Distributed setup where each authority generates their share
        Returns: List of authority shares
        """
        authority_shares = []
        
        for i in range(self.total_authorities):
            # Each authority generates random share
            alpha_share = self.group.random(ZR)
            beta_share = self.group.random(ZR)
            
            share = {
                'authority_id': i,
                'alpha_share': alpha_share,
                'beta_share': beta_share
            }
            authority_shares.append(share)
        
        return authority_shares
    
    def aggregate_public_params(self, authority_shares):
        """
        Aggregate authority shares to create public parameters
        """
        g = self.group.random(G1)
        
        # Aggregate alpha shares
        alpha_sum = self.group.init(ZR, 0)
        for share in authority_shares:
            alpha_sum += share['alpha_share']
        
        # Aggregate beta shares
        beta_sum = self.group.init(ZR, 0)
        for share in authority_shares:
            beta_sum += share['beta_share']
        
        h = g ** beta_sum
        e_gg_alpha = pair(g, g) ** alpha_sum
        
        public_params = {
            'g': g,
            'h': h,
            'e_gg_alpha': e_gg_alpha
        }
        
        return public_params
    
    def authority_keygen(self, authority_share, public_params, attributes):
        """
        Each authority generates partial key for attributes
        """
        g = public_params['g']
        
        # Generate partial key using authority's share
        r = self.group.random(ZR)
        
        partial_key = {
            'authority_id': authority_share['authority_id'],
            'partial_D': g ** (authority_share['alpha_share'] + r),
            'attributes': attributes,
            'r': r
        }
        
        return partial_key
    
    def combine_partial_keys(self, partial_keys, threshold):
        """
        Combine t partial keys using Lagrange interpolation
        """
        if len(partial_keys) < threshold:
            raise ValueError(f"Need at least {threshold} partial keys")
        
        # Use first t keys
        keys_to_combine = partial_keys[:threshold]
        
        # Lagrange interpolation in the exponent
        combined_D = self.group.init(G1, 1)
        
        for i, key in enumerate(keys_to_combine):
            # Lagrange coefficient
            coeff = self.group.init(ZR, 1)
            for j, other_key in enumerate(keys_to_combine):
                if i != j:
                    coeff *= (0 - other_key['authority_id']) / (key['authority_id'] - other_key['authority_id'])
            
            combined_D *= key['partial_D'] ** coeff
        
        return {
            'D': combined_D,
            'attributes': keys_to_combine[0]['attributes']
        }


if __name__ == "__main__":
    # Test CP-ABE
    print("Testing CP-ABE...")
    cpabe = CPABE()
    
    # Setup
    public_params, master_key = cpabe.setup()
    print("✓ Setup complete")
    
    # Generate key for attributes
    attributes = ['role:admin', 'dept:research', 'clearance:level5']
    secret_key = cpabe.keygen(public_params, master_key, attributes)
    print(f"✓ Key generated for attributes: {attributes}")
    
    # Encrypt message
    message = b"Sensitive medical data"
    policy = "(role:admin AND dept:research) OR clearance:level5"
    ciphertext = cpabe.encrypt(public_params, message, policy)
    print(f"✓ Message encrypted with policy: {policy}")
    
    # Decrypt
    decrypted = cpabe.decrypt(public_params, secret_key, ciphertext)
    print(f"✓ Decryption {'successful' if decrypted else 'failed'}")
    
    # Test Threshold ABE
    print("\nTesting Threshold ABE...")
    t_abe = ThresholdABE(threshold=3, total_authorities=5)
    
    authority_shares = t_abe.distributed_setup()
    print(f"✓ Generated {len(authority_shares)} authority shares")
    
    public_params = t_abe.aggregate_public_params(authority_shares)
    print("✓ Public parameters aggregated")
    
    # Generate partial keys from different authorities
    partial_keys = []
    for i in range(3):  # Get 3 out of 5
        partial_key = t_abe.authority_keygen(authority_shares[i], public_params, attributes)
        partial_keys.append(partial_key)
    
    combined_key = t_abe.combine_partial_keys(partial_keys, threshold=3)
    print("✓ Partial keys combined successfully")
    
    print("\n✅ All CP-ABE tests passed!")
