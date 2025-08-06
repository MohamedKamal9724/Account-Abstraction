// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test, console2} from "forge-std/Test.sol";
import {ZkMinimalAccount} from "src/zksync/ZkMinimalAccount.sol";
import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";

// Era Imports
import {
    Transaction,
    MemoryTransactionHelper
} from "lib/foundry-era-contracts/src/system-contracts/contracts/libraries/MemoryTransactionHelper.sol";
import {BOOTLOADER_FORMAL_ADDRESS} from "lib/foundry-era-contracts/src/system-contracts/contracts/Constants.sol";
import {ACCOUNT_VALIDATION_SUCCESS_MAGIC} from
    "lib/foundry-era-contracts/src/system-contracts/contracts/interfaces/IAccount.sol";

// OZ Imports
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

// Foundry Devops
import {ZkSyncChainChecker} from "lib/foundry-devops/src/ZkSyncChainChecker.sol";

/**
 * @title ZkMinimalAccountTest
 * @author Mohamed Kamal
 * @notice This contract contains unit and integration tests for the ZkMinimalAccount smart contract,
 * focusing on its native Account Abstraction (AA) compliance on zkSync Era.
 * @dev It verifies owner-controlled execution, transaction validation (including nonce and signature),
 * and interaction with zkSync Era's system contracts (like Bootloader).
 */
contract ZkMinimalAccountTest is Test, ZkSyncChainChecker {
    using MessageHashUtils for bytes32; // Enables `toEthSignedMessageHash` on bytes32 (though not strictly needed for zkSync native AA hash)

    /*//////////////////////////////////////////////////////////////
                           STATE VARIABLES
    //////////////////////////////////////////////////////////////*/
    ZkMinimalAccount minimalAccount; // Instance of the deployed ZkMinimalAccount contract under test
    ERC20Mock usdc; // Mock USDC token used for testing ERC20 interactions
    bytes4 constant EIP1271_SUCCESS_RETURN_VALUE = 0x1626ba7e; // Standard return value for EIP-1271 signature validation success

    uint256 constant AMOUNT = 1e18; // A constant amount (1 token with 18 decimals) used in tests
    bytes32 constant EMPTY_BYTES32 = bytes32(0); // A constant for an empty bytes32 value
    address constant ANVIL_DEFAULT_ACCOUNT = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266; // Default account used by Anvil

    /*//////////////////////////////////////////////////////////////
                                SETUP
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Sets up the testing environment before each test function runs.
     * @dev Deploys the `ZkMinimalAccount` and `ERC20Mock` contracts.
     * It also transfers ownership of the `ZkMinimalAccount` to `ANVIL_DEFAULT_ACCOUNT`
     * and funds the `ZkMinimalAccount` with some ETH.
     */
    function setUp() public {
        minimalAccount = new ZkMinimalAccount(); // Deploy the ZkMinimalAccount
        // Transfer ownership to the default Anvil account for consistent testing.
        minimalAccount.transferOwnership(ANVIL_DEFAULT_ACCOUNT);
        usdc = new ERC20Mock(); // Deploy a mock USDC token
        // Fund the minimal account with some Ether for transaction fees.
        vm.deal(address(minimalAccount), AMOUNT);
    }

    /*//////////////////////////////////////////////////////////////
                             UNIT TESTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Tests that the owner of the `ZkMinimalAccount` can successfully execute commands.
     * @dev Mints USDC to the `ZkMinimalAccount` by calling `executeTransaction` from the account's owner.
     */
    function testZkOwnerCanExecuteCommands() public {
        // Arrange
        address dest = address(usdc); // Target address for the call is the mock USDC contract
        uint256 value = 0; // No ETH value sent with the call
        // Encode the function data for `ERC20Mock.mint(address account, uint256 amount)`.
        bytes memory functionData = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);

        // Create an unsigned transaction for the owner to execute.
        Transaction memory transaction =
            _createUnsignedTransaction(minimalAccount.owner(), 113, dest, value, functionData);

        // Act
        // Prank as the `ZkMinimalAccount`'s owner and call `executeTransaction`.
        vm.prank(minimalAccount.owner());
        // On zkSync, `executeTransaction` can be called directly by the owner (or bootloader).
        minimalAccount.executeTransaction(EMPTY_BYTES32, EMPTY_BYTES32, transaction);

        // Assert
        // Verify that the USDC balance of `ZkMinimalAccount` increased by `AMOUNT`.
        assertEq(usdc.balanceOf(address(minimalAccount)), AMOUNT);
    }

    /**
     * @notice Tests the `validateTransaction` function of the `ZkMinimalAccount`.
     * @dev Simulates the Bootloader calling `validateTransaction` and asserts the returned magic value.
     * This test requires `--system-mode=true` when running Foundry tests on zkSync.
     */
    function testZkValidateTransaction() public onlyZkSync {
        // Arrange
        address dest = address(usdc); // Target address for the call
        uint256 value = 0; // No ETH value sent
        // Encode the function data for `ERC20Mock.mint`.
        bytes memory functionData = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);
        // Create an unsigned transaction.
        Transaction memory transaction =
            _createUnsignedTransaction(minimalAccount.owner(), 113, dest, value, functionData);
        // Sign the transaction.
        transaction = _signTransaction(transaction);

        // Act
        // Prank as the `BOOTLOADER_FORMAL_ADDRESS` and call `validateTransaction`.
        vm.prank(BOOTLOADER_FORMAL_ADDRESS);
        bytes4 magic = minimalAccount.validateTransaction(EMPTY_BYTES32, EMPTY_BYTES32, transaction);

        // Assert
        // Verify that the returned magic value indicates successful validation.
        assertEq(magic, ACCOUNT_VALIDATION_SUCCESS_MAGIC);
    }

    /*//////////////////////////////////////////////////////////////
                                HELPERS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Signs a `Transaction` object using the default Anvil private key.
     * @dev This helper function is used to simulate the signing of a transaction off-chain.
     * @param transaction The unsigned `Transaction` struct.
     * @return The `Transaction` struct with the `signature` field populated.
     */
    function _signTransaction(Transaction memory transaction) internal view returns (Transaction memory) {
        // Encode the transaction hash for signing.
        bytes32 unsignedTransactionHash = MemoryTransactionHelper.encodeHash(transaction);
        // Note: For zkSync, `toEthSignedMessageHash` is typically NOT used for native AA transactions.
        // The raw transaction hash is signed.
        // bytes32 digest = unsignedTransactionHash.toEthSignedMessageHash();

        uint8 v;
        bytes32 r;
        bytes32 s;
        // The default private key for Anvil local blockchain.
        uint256 ANVIL_DEFAULT_KEY = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;
        // Sign the transaction hash with the default Anvil private key.
        (v, r, s) = vm.sign(ANVIL_DEFAULT_KEY, unsignedTransactionHash);

        // Create a new Transaction object to avoid modifying the `transaction` parameter directly
        // if it's `calldata` or if we want to return a new instance.
        Transaction memory signedTransaction = transaction;
        // Encode the signature components (r, s, v) into bytes and attach to the transaction.
        signedTransaction.signature = abi.encodePacked(r, s, v);
        return signedTransaction;
    }

    /**
     * @notice Creates an unsigned `Transaction` object for zkSync Era.
     * @dev This helper function populates a `Transaction` struct with common parameters
     * for testing.
     * @param from The sender address of the transaction.
     * @param transactionType The type of the transaction (e.g., 113 for EIP-1559-like transactions on zkSync).
     * @param to The recipient address of the transaction.
     * @param value The amount of Ether to send with the transaction.
     * @param data The calldata for the transaction.
     * @return An unsigned `Transaction` struct.
     */
    function _createUnsignedTransaction(
        address from,
        uint8 transactionType,
        address to,
        uint256 value,
        bytes memory data
    ) internal view returns (Transaction memory) {
        // Get the current nonce of the minimal account.
        uint256 nonce = vm.getNonce(address(minimalAccount));
        // Factory dependencies (for deploying new contracts via AA) - empty for this example.
        bytes32[] memory factoryDeps = new bytes32[](0);

        return Transaction({
            txType: transactionType, // Type 113 (0x71) for zkSync Era transactions.
            from: uint256(uint160(from)), // Sender address (converted to uint256)
            to: uint256(uint160(to)), // Recipient address (converted to uint256)
            gasLimit: 16777216, // Example gas limit
            gasPerPubdataByteLimit: 16777216, // Example gas limit for pubdata
            maxFeePerGas: 16777216, // Example max fee per gas
            maxPriorityFeePerGas: 16777216, // Example max priority fee per gas
            paymaster: 0, // No paymaster in this example
            nonce: nonce, // Transaction nonce
            value: value, // ETH value to send
            reserved: [uint256(0), uint256(0), uint256(0), uint256(0)], // Reserved fields
            data: data, // Call data
            signature: hex"", // Signature will be added later
            factoryDeps: factoryDeps, // Factory dependencies
            paymasterInput: hex"", // Paymaster input
            reservedDynamic: hex"" // Reserved dynamic data
        });
    }
}
