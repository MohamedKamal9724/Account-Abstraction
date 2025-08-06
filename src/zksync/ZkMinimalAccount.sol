// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

// zkSync Era Imports
import {
    IAccount,
    ACCOUNT_VALIDATION_SUCCESS_MAGIC
} from "lib/foundry-era-contracts/src/system-contracts/contracts/interfaces/IAccount.sol";
import {
    Transaction,
    MemoryTransactionHelper
} from "lib/foundry-era-contracts/src/system-contracts/contracts/libraries/MemoryTransactionHelper.sol";
import {SystemContractsCaller} from
    "lib/foundry-era-contracts/src/system-contracts/contracts/libraries/SystemContractsCaller.sol";
import {
    NONCE_HOLDER_SYSTEM_CONTRACT,
    BOOTLOADER_FORMAL_ADDRESS,
    DEPLOYER_SYSTEM_CONTRACT
} from "lib/foundry-era-contracts/src/system-contracts/contracts/Constants.sol";
import {INonceHolder} from "lib/foundry-era-contracts/src/system-contracts/contracts/interfaces/INonceHolder.sol";
import {Utils} from "lib/foundry-era-contracts/src/system-contracts/contracts/libraries/Utils.sol";

// OZ Imports
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title ZkMinimalAccount
 * @author Mohamed Kamal
 * @notice A minimal implementation of a native Account Abstraction (AA) compliant smart account for zkSync Era.
 * @dev This contract demonstrates the core lifecycle functions (`validateTransaction`, `executeTransaction`, `payForTransaction`)
 * required by zkSync Era's native AA. It allows an owner to manage its funds and execute calls.
 *
 * Lifecycle of a type 113 (0x71) transaction on zkSync Era:
 * msg.sender is the bootloader system contract.
 *
 * Phase 1: Validation
 * 1. The user sends the transaction to the "zkSync API client" (sort of a "light node").
 * 2. The zkSync API client checks to see if the nonce is unique by querying the NonceHolder system contract.
 * 3. The zkSync API client calls `validateTransaction`, which MUST update the nonce.
 * 4. The zkSync API client checks the nonce is updated.
 * 5. The zkSync API client calls `payForTransaction`, or `prepareForPaymaster` & `validateAndPayForPaymasterTransaction`.
 * 6. The zkSync API client verifies that the bootloader gets paid.
 *
 * Phase 2: Execution
 * 7. The zkSync API client passes the validated transaction to the main node / sequencer (as of today, they are the same).
 * 8. The main node calls `executeTransaction`.
 * 9. If a paymaster was used, the `postTransaction` is called.
 */
contract ZkMinimalAccount is IAccount, Ownable {
    // Enables `MemoryTransactionHelper` functions on `Transaction` structs.
    using MemoryTransactionHelper for Transaction;

    /*//////////////////////////////////////////////////////////////
                                ERRORS
    //////////////////////////////////////////////////////////////*/
    // Custom error for calls not originating from the Bootloader.
    error ZkMinimalAccount__NotFromBootLoader();
    // Custom error for calls not originating from the Bootloader or the owner.
    error ZkMinimalAccount__NotFromBootLoaderOrOwner();
    // Custom error for when an internal call initiated by `_executeTransaction` fails.
    error ZkMinimalAccount__ExecutionFailed();
    // Custom error for when the account does not have enough balance to cover the transaction fees.
    error ZkMinimalAccount__NotEnoughBalance();
    // Custom error for when the transaction payment to the bootloader fails.
    error ZkMinimalAccount__FailedToPay();
    // Custom error for when the provided signature is invalid.
    error ZkMinimalAccount__InvalidSignature();

    /*//////////////////////////////////////////////////////////////
                                MODIFIERS
    //////////////////////////////////////////////////////////////*/
    /**
     * @dev Ensures that the calling address (`msg.sender`) is the Bootloader system contract.
     * Reverts with `ZkMinimalAccount__NotFromBootLoader` if not.
     */
    modifier requireFromBootLoader() {
        if (msg.sender != BOOTLOADER_FORMAL_ADDRESS) {
            revert ZkMinimalAccount__NotFromBootLoader();
        }
        _;
    }

    /**
     * @dev Ensures that the calling address (`msg.sender`) is either the Bootloader system contract or the account's owner.
     * Reverts with `ZkMinimalAccount__NotFromBootLoaderOrOwner` if not.
     */
    modifier requireFromBootLoaderOrOwner() {
        if (msg.sender != BOOTLOADER_FORMAL_ADDRESS && msg.sender != owner()) {
            revert ZkMinimalAccount__NotFromBootLoaderOrOwner();
        }
        _;
    }

    /*//////////////////////////////////////////////////////////////
                            CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Constructor for the ZkMinimalAccount contract.
     * @dev Initializes the account by setting the deployer as the initial owner.
     * On zkSync Era, the EntryPoint is a system contract, so it's not passed in the constructor like on Ethereum.
     */
    constructor() Ownable(msg.sender) {}

    /*//////////////////////////////////////////////////////////////
                            RECEIVE FUNCTION
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Allows the account to receive Ether.
     * @dev This `receive` function is automatically executed when Ether is sent to the account
     * without any calldata.
     */
    receive() external payable {}

    /*//////////////////////////////////////////////////////////////
                            EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Validates a transaction for zkSync Era's native Account Abstraction.
     * @dev This function is called by the Bootloader. It must increment the nonce,
     * validate the transaction's signature (checking if the owner signed it), and
     * ensure the account has sufficient funds.
     * @param _txHash The hash of the transaction.
     * @param _suggestedSignedHash The suggested hash to sign (not used in this minimal implementation).
     * @param _transaction The `Transaction` struct containing details of the operation.
     * @return magic A `bytes4` magic value indicating validation success (`ACCOUNT_VALIDATION_SUCCESS_MAGIC`) or failure.
     */
    function validateTransaction(bytes32, /*_txHash*/ bytes32, /*_suggestedSignedHash*/ Transaction memory _transaction)
        external
        payable
        requireFromBootLoader // Only the Bootloader can call this
        returns (bytes4 magic)
    {
        return _validateTransaction(_transaction);
    }

    /**
     * @notice Executes the transaction's payload.
     * @dev This function is called by the Bootloader after successful validation.
     * It performs the actual call specified in the `_transaction` data.
     * It can also be called by the owner for direct execution.
     * @param _txHash The hash of the transaction.
     * @param _suggestedSignedHash The suggested hash to sign (not used in this minimal implementation).
     * @param _transaction The `Transaction` struct containing details of the operation.
     */
    function executeTransaction(bytes32, /*_txHash*/ bytes32, /*_suggestedSignedHash*/ Transaction memory _transaction)
        external
        payable
        requireFromBootLoaderOrOwner // Can be called by Bootloader or owner
    {
        _executeTransaction(_transaction);
    }

    /**
     * @notice Executes a transaction initiated from outside the Bootloader.
     * @dev This function first validates the transaction (including signature and nonce increment)
     * and then executes it. It's an entry point for transactions not coming directly from the Bootloader.
     * @param _transaction The `Transaction` struct containing details of the operation.
     */
    function executeTransactionFromOutside(Transaction memory _transaction) external payable {
        bytes4 magic = _validateTransaction(_transaction);
        if (magic != ACCOUNT_VALIDATION_SUCCESS_MAGIC) {
            revert ZkMinimalAccount__InvalidSignature(); // Revert if validation fails
        }
        _executeTransaction(_transaction); // Execute if validation is successful
    }

    /**
     * @notice Handles payment for the transaction.
     * @dev This function is called by the Bootloader after `validateTransaction` to collect fees.
     * It transfers the required balance to the Bootloader.
     * @param _txHash The hash of the transaction.
     * @param _suggestedSignedHash The suggested hash to sign (not used in this minimal implementation).
     * @param _transaction The `Transaction` struct containing details of the operation.
     */
    function payForTransaction(bytes32, /*_txHash*/ bytes32, /*_suggestedSignedHash*/ Transaction memory _transaction)
        external
        payable
    {
        // Pay the total required balance to the Bootloader.
        bool success = _transaction.payToTheBootloader();
        if (!success) {
            revert ZkMinimalAccount__FailedToPay(); // Revert if payment fails
        }
    }

    /**
     * @notice Prepares the account for interaction with a paymaster.
     * @dev This function is part of the paymaster flow in ERC-4337.
     * (Currently empty in this minimal implementation, but required by `IAccount` interface).
     * @param _txHash The hash of the transaction.
     * @param _possibleSignedHash The hash that might have been signed.
     * @param _transaction The `Transaction` struct.
     */
    function prepareForPaymaster(bytes32 _txHash, bytes32 _possibleSignedHash, Transaction memory _transaction)
        external
        payable
    {}

    /*//////////////////////////////////////////////////////////////
                            INTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/
    /**
     * @dev Internal logic for validating a transaction.
     * It increments the account's nonce, checks for sufficient balance, and validates the signature.
     * @param _transaction The `Transaction` struct to validate.
     * @return magic A `bytes4` magic value indicating validation success or failure.
     */
    function _validateTransaction(Transaction memory _transaction) internal returns (bytes4 magic) {
        // Increment nonce via the NonceHolder system contract.
        // `systemCallWithPropagatedRevert` ensures reverts from the system call are propagated.
        SystemContractsCaller.systemCallWithPropagatedRevert(
            uint32(gasleft()), // Forward all remaining gas
            address(NONCE_HOLDER_SYSTEM_CONTRACT), // Target NonceHolder system contract
            0, // No ETH value
            abi.encodeCall(INonceHolder.incrementMinNonceIfEquals, (_transaction.nonce)) // Call to increment nonce
        );

        // Check for sufficient balance to cover transaction fees.
        uint256 totalRequiredBalance = _transaction.totalRequiredBalance();
        if (totalRequiredBalance > address(this).balance) {
            revert ZkMinimalAccount__NotEnoughBalance(); // Revert if insufficient balance
        }

        // Validate the signature.
        bytes32 txHash = _transaction.encodeHash(); // Get the transaction hash to be signed
        // bytes32 convertedHash = MessageHashUtils.toEthSignedMessageHash(txHash); // Not needed for zkSync native AA
        address signer = ECDSA.recover(txHash, _transaction.signature); // Recover signer from hash and signature
        bool isValidSigner = signer == owner(); // Check if recovered signer is the account owner

        if (isValidSigner) {
            magic = ACCOUNT_VALIDATION_SUCCESS_MAGIC; // Set magic value for success
        } else {
            magic = bytes4(0); // Set magic value for failure
        }
        return magic;
    }

    /**
     * @dev Internal logic for executing a transaction.
     * It performs the actual call specified in the `_transaction` data.
     * @param _transaction The `Transaction` struct to execute.
     */
    function _executeTransaction(Transaction memory _transaction) internal {
        address to = address(uint160(_transaction.to)); // Convert target address to address type
        uint128 value = Utils.safeCastToU128(_transaction.value); // Safely cast value to uint128
        bytes memory data = _transaction.data; // Get call data

        // If the target is the Deployer system contract, use a system call.
        if (to == address(DEPLOYER_SYSTEM_CONTRACT)) {
            uint32 gas = Utils.safeCastToU32(gasleft()); // Forward all remaining gas
            SystemContractsCaller.systemCallWithPropagatedRevert(gas, to, value, data);
        } else {
            // For other addresses, perform a regular low-level call.
            bool success;
            assembly {
                // Call `to` with `value` and `data`.
                // `add(data, 0x20)` gets the actual start of data (skipping length prefix).
                // `mload(data)` gets the length of the data.
                success := call(gas(), to, value, add(data, 0x20), mload(data), 0, 0)
            }
            if (!success) {
                revert ZkMinimalAccount__ExecutionFailed(); // Revert if the call fails
            }
        }
    }
}
