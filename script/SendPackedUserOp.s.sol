// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {PackedUserOperation} from "lib/account-abstraction/contracts/interfaces/PackedUserOperation.sol";
import {HelperConfig} from "script/HelperConfig.s.sol";
import {IEntryPoint} from "lib/account-abstraction/contracts/interfaces/IEntryPoint.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MinimalAccount} from "src/ethereum/MinimalAccount.sol";
import {DevOpsTools} from "lib/foundry-devops/src/DevOpsTools.sol";

/**
 * @title SendPackedUserOp
 * @author Mohamed Kamal
 * @notice This script demonstrates how to construct, sign, and send a UserOperation
 * for Account Abstraction (ERC-4337) to an EntryPoint contract.
 * @dev It specifically creates a UserOperation to approve a `RANDOM_APPROVER`
 * to spend USDC from a `MinimalAccount`. This is for testing purposes and should not be used on Mainnet.
 */
contract SendPackedUserOp is Script {
    using MessageHashUtils for bytes32; // Enables `toEthSignedMessageHash` on bytes32

    /*//////////////////////////////////////////////////////////////
                             CONSTANTS
    //////////////////////////////////////////////////////////////*/
    // A random address designated as an approver for testing purposes.
    // WARNING: Do not use this on Mainnet or with real funds!
    address constant RANDOM_APPROVER = 0x9EA9b0cc1919def1A3CfAEF4F7A66eE3c36F86fC;

    /*//////////////////////////////////////////////////////////////
                            FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice The main function to run this script.
     * @dev It sets up the UserOperation, signs it, and then sends it to the EntryPoint contract.
     * The UserOperation's callData is set to approve `RANDOM_APPROVER` to spend USDC.
     */
    function run() public {
        // Setup: Get network configuration and deployed account address.
        HelperConfig helperConfig = new HelperConfig();
        // `dest` is set to the USDC address from the HelperConfig.
        address dest = helperConfig.getConfig().usdc;
        uint256 value = 0; // No ETH value sent with the call

        // Get the address of the most recently deployed MinimalAccount.
        address minimalAccountAddress = DevOpsTools.get_most_recent_deployment("MinimalAccount", block.chainid);

        // Encode the function call data for `IERC20.approve(address spender, uint256 amount)`.
        // This UserOperation will approve RANDOM_APPROVER to spend 1e18 (1 USDC).
        bytes memory functionData = abi.encodeWithSelector(IERC20.approve.selector, RANDOM_APPROVER, 1e18);
        // Encode the `execute` function call for the MinimalAccount.
        // `MinimalAccount.execute(address dest, uint256 value, bytes calldata func)`
        bytes memory executeCalldata =
            abi.encodeWithSelector(MinimalAccount.execute.selector, dest, value, functionData);

        // Generate the signed UserOperation.
        PackedUserOperation memory userOp =
            generateSignedUserOperation(executeCalldata, helperConfig.getConfig(), minimalAccountAddress);
        // Place the UserOperation into an array (EntryPoint's `handleOps` expects an array).
        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = userOp;

        // Send the transaction to the EntryPoint.
        vm.startBroadcast();
        // Call `handleOps` on the EntryPoint contract to execute the UserOperation.
        // The `payable(helperConfig.getConfig().account)` is the beneficiary who receives gas fees.
        IEntryPoint(helperConfig.getConfig().entryPoint).handleOps(ops, payable(helperConfig.getConfig().account));
        vm.stopBroadcast();
    }

    /**
     * @notice Generates a signed UserOperation for an Account Abstraction account.
     * @dev This function constructs the unsigned UserOperation, calculates its hash,
     * signs it with the appropriate private key (Anvil default or configured account),
     * and returns the complete signed UserOperation.
     * @param callData The `callData` field for the UserOperation (e.g., encoded `execute` call).
     * @param config The network configuration from `HelperConfig` (used for EntryPoint and account).
     * @param minimalAccount The address of the MinimalAccount sender.
     * @return The fully signed `PackedUserOperation` struct.
     */
    function generateSignedUserOperation(
        bytes memory callData,
        HelperConfig.NetworkConfig memory config,
        address minimalAccount
    ) public view returns (PackedUserOperation memory) {
        // 1. Generate the unsigned UserOperation.
        // Get the nonce of the MinimalAccount. `vm.getNonce(minimalAccount) - 1` is used here,
        // implying a specific nonce management for testing.
        uint256 nonce = vm.getNonce(minimalAccount) - 1;
        PackedUserOperation memory userOp = _generateUnsignedUserOperation(callData, minimalAccount, nonce);

        // 2. Get the userOp Hash and then the EIP-191 signed message hash (digest).
        bytes32 userOpHash = IEntryPoint(config.entryPoint).getUserOpHash(userOp);
        bytes32 digest = userOpHash.toEthSignedMessageHash(); // Converts userOpHash to a standard message hash for signing

        // 3. Sign the digest.
        uint8 v;
        bytes32 r;
        bytes32 s;
        // The default private key for Anvil local blockchain.
        uint256 ANVIL_DEFAULT_KEY = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;

        // Sign based on the current chain ID.
        if (block.chainid == 31337) {
            // If on Anvil (local)
            (v, r, s) = vm.sign(ANVIL_DEFAULT_KEY, digest); // Sign with Anvil default key
        } else {
            // If on a testnet or mainnet
            (v, r, s) = vm.sign(config.account, digest); // Sign with the configured account's private key
        }
        // Encode the signature components (r, s, v) into bytes and attach to the UserOperation.
        userOp.signature = abi.encodePacked(r, s, v); // Note the order: r, s, v for standard ECDSA signature
        return userOp;
    }

    /**
     * @dev Internal pure function to generate an unsigned `PackedUserOperation` struct.
     * @param callData The `callData` field for the UserOperation.
     * @param sender The address of the sender (MinimalAccount).
     * @param nonce The nonce of the sender account.
     * @return An unsigned `PackedUserOperation` struct with default gas limits and fees.
     */
    function _generateUnsignedUserOperation(bytes memory callData, address sender, uint256 nonce)
        internal
        pure
        returns (PackedUserOperation memory)
    {
        // Define default gas limits and fees for the UserOperation.
        uint128 verificationGasLimit = 16777216; // Example gas limit for verification
        uint128 callGasLimit = verificationGasLimit; // Example gas limit for the call
        uint128 maxPriorityFeePerGas = 256; // Example max priority fee per gas
        uint128 maxFeePerGas = maxPriorityFeePerGas; // Example max fee per gas

        // Construct the PackedUserOperation struct.
        return PackedUserOperation({
            sender: sender,
            nonce: nonce,
            initCode: hex"", // No initCode (for creating new accounts) in this example
            callData: callData,
            // `accountGasLimits` packs `verificationGasLimit` and `callGasLimit` into a single bytes32.
            accountGasLimits: bytes32(uint256(verificationGasLimit) << 128 | callGasLimit),
            preVerificationGas: verificationGasLimit, // Pre-verification gas
            // `gasFees` packs `maxPriorityFeePerGas` and `maxFeePerGas` into a single bytes32.
            gasFees: bytes32(uint256(maxPriorityFeePerGas) << 128 | maxFeePerGas),
            paymasterAndData: hex"", // No paymaster in this example
            signature: hex"" // Signature will be added later
        });
    }
}
