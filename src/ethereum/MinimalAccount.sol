// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IAccount} from "lib/account-abstraction/contracts/interfaces/IAccount.sol";
import {PackedUserOperation} from "lib/account-abstraction/contracts/interfaces/PackedUserOperation.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {SIG_VALIDATION_FAILED, SIG_VALIDATION_SUCCESS} from "lib/account-abstraction/contracts/core/Helpers.sol";
import {IEntryPoint} from "lib/account-abstraction/contracts/interfaces/IEntryPoint.sol";

/**
 * @title MinimalAccount
 * @author Mohamed Kamal
 * @notice A minimal implementation of an ERC-4337 (Account Abstraction) compliant smart account.
 * @dev This contract allows an owner to manage its funds and execute calls through an EntryPoint contract.
 * It provides basic signature validation, execution, and fund pre-payment functionalities.
 */
contract MinimalAccount is IAccount, Ownable {
    /*//////////////////////////////////////////////////////////////
                                ERRORS
    //////////////////////////////////////////////////////////////*/
    // Custom error for calls not originating from the EntryPoint.
    error MinimalAccount__NotFromEntryPoint();
    // Custom error for calls not originating from the EntryPoint or the owner.
    error MinimalAccount__NotFromEntryPointOrOwner();
    // Custom error for when an internal call initiated by `execute` fails.
    error MinimalAccount__CallFailed(bytes);

    /*//////////////////////////////////////////////////////////////
                           STATE VARIABLES
    //////////////////////////////////////////////////////////////*/
    // Immutable reference to the EntryPoint contract.
    IEntryPoint private immutable i_entryPoint;

    /*//////////////////////////////////////////////////////////////
                                MODIFIERS
    //////////////////////////////////////////////////////////////*/
    /**
     * @dev Ensures that the calling address (`msg.sender`) is the EntryPoint contract.
     * Reverts with `MinimalAccount__NotFromEntryPoint` if not.
     */
    modifier requireFromEntryPoint() {
        if (msg.sender != address(i_entryPoint)) {
            revert MinimalAccount__NotFromEntryPoint();
        }
        _;
    }

    /**
     * @dev Ensures that the calling address (`msg.sender`) is either the EntryPoint contract or the account's owner.
     * Reverts with `MinimalAccount__NotFromEntryPointOrOwner` if not.
     */
    modifier requireFromEntryPointOrOwner() {
        if (msg.sender != address(i_entryPoint) && msg.sender != owner()) {
            revert MinimalAccount__NotFromEntryPointOrOwner();
        }
        _;
    }

    /*//////////////////////////////////////////////////////////////
                            CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Constructor for the MinimalAccount contract.
     * @dev Initializes the account by setting the immutable EntryPoint address
     * and setting the deployer as the initial owner.
     * @param entryPoint The address of the ERC-4337 EntryPoint contract.
     */
    constructor(address entryPoint) Ownable(msg.sender) {
        i_entryPoint = IEntryPoint(entryPoint);
    }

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
     * @notice Executes an arbitrary call from the smart account.
     * @dev This function can only be called by the EntryPoint contract or the account's owner.
     * It performs a low-level call to a `dest` address with a specified `value` and `functionData`.
     * Reverts with `MinimalAccount__CallFailed` if the call fails.
     * @param dest The target address for the call.
     * @param value The amount of Ether to send with the call.
     * @param functionData The calldata for the function to be called on `dest`.
     */
    function execute(address dest, uint256 value, bytes calldata functionData) external requireFromEntryPointOrOwner {
        (bool success, bytes memory result) = dest.call{value: value}(functionData);
        if (!success) {
            revert MinimalAccount__CallFailed(result);
        }
    }

    /**
     * @notice Validates a `UserOperation` for ERC-4337 compliance.
     * @dev This function is called by the EntryPoint contract to verify the UserOperation's signature,
     * nonce, and to pre-fund the transaction if necessary.
     * @param userOp The `PackedUserOperation` struct containing the details of the operation.
     * @param userOpHash The hash of the `UserOperation`.
     * @param missingAccountFunds The amount of funds the account needs to pay for the transaction.
     * @return validationData A uint256 indicating the validation status (success or failure) and other data.
     */
    function validateUserOp(PackedUserOperation calldata userOp, bytes32 userOpHash, uint256 missingAccountFunds)
        external
        requireFromEntryPoint // Only EntryPoint can call this
        returns (uint256 validationData)
    {
        // 1. Validate the signature.
        validationData = _validateSignature(userOp, userOpHash);
        // 2. Validate the nonce (not explicitly implemented here, but typically part of AA).
        // _validateNonce();
        // 3. Pay for the pre-fund if required.
        _payPrefund(missingAccountFunds);
    }

    /*//////////////////////////////////////////////////////////////
                            INTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/
    /**
     * @dev Validates the signature of a `UserOperation`.
     * It recovers the signer from the `userOpHash` (converted to an EIP-191 signed message hash)
     * and checks if the recovered signer is the account's owner.
     * @param userOp The `PackedUserOperation` struct.
     * @param userOpHash The hash of the `UserOperation`.
     * @return validationData `SIG_VALIDATION_SUCCESS` if valid, `SIG_VALIDATION_FAILED` otherwise.
     */
    function _validateSignature(PackedUserOperation calldata userOp, bytes32 userOpHash)
        internal
        view
        returns (uint256 validationData)
    {
        // Convert the `userOpHash` to an Ethereum Signed Message Hash (EIP-191 format) for ECDSA recovery.
        bytes32 ethSignedMessageHash = MessageHashUtils.toEthSignedMessageHash(userOpHash);
        // Recover the signer address from the signed message hash and the UserOperation's signature.
        address signer = ECDSA.recover(ethSignedMessageHash, userOp.signature);
        // Check if the recovered signer is the owner of this account.
        if (signer != owner()) {
            return SIG_VALIDATION_FAILED;
        }
        return SIG_VALIDATION_SUCCESS;
    }

    /**
     * @dev Pays the `missingAccountFunds` to the EntryPoint.
     * This function is called by the EntryPoint to collect funds from the account
     * to cover transaction costs.
     * @param missingAccountFunds The amount of Ether to pay to the EntryPoint.
     */
    function _payPrefund(uint256 missingAccountFunds) internal {
        if (missingAccountFunds != 0) {
            // Perform a low-level call to the EntryPoint to transfer funds.
            // `gas: type(uint256).max` forwards all available gas.
            (bool success,) = payable(msg.sender).call{value: missingAccountFunds, gas: type(uint256).max}("");
            // The `(success);` statement is to suppress "unused local variable" warning if `success` is not used.
            (success);
        }
    }

    /*//////////////////////////////////////////////////////////////
                                GETTERS
    //////////////////////////////////////////////////////////////*/
    /**
     * @notice Returns the address of the EntryPoint contract associated with this account.
     * @return The address of the EntryPoint.
     */
    function getEntryPoint() external view returns (address) {
        return address(i_entryPoint);
    }
}
