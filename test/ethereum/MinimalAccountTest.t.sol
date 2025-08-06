// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {MinimalAccount} from "src/ethereum/MinimalAccount.sol";
import {DeployMinimal} from "script/DeployMinimal.s.sol";
import {HelperConfig} from "script/HelperConfig.s.sol";
import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";
import {SendPackedUserOp, PackedUserOperation, IEntryPoint} from "script/SendPackedUserOp.s.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";
import {ZkSyncChainChecker} from "lib/foundry-devops/src/ZkSyncChainChecker.sol";

/**
 * @title MinimalAccountTest
 * @author Mohamed Kamal
 * @notice This contract contains unit and integration tests for the MinimalAccount smart contract,
 * focusing on its ERC-4337 (Account Abstraction) compliance on Ethereum-like chains.
 * @dev It verifies owner-controlled execution, UserOperation validation, and interaction with an EntryPoint.
 * Tests are skipped on ZkSync chains due to differing AA implementations.
 */
contract MinimalAccountTest is Test, ZkSyncChainChecker {
    using MessageHashUtils for bytes32; // Enables `toEthSignedMessageHash` on bytes32

    /*//////////////////////////////////////////////////////////////
                           STATE VARIABLES
    //////////////////////////////////////////////////////////////*/
    HelperConfig helperConfig; // Instance of the HelperConfig script for network configurations
    MinimalAccount minimalAccount; // Instance of the deployed MinimalAccount contract under test
    ERC20Mock usdc; // Mock USDC token used for testing ERC20 interactions
    SendPackedUserOp sendPackedUserOp; // Instance of the SendPackedUserOp script for generating UserOps

    address randomuser = makeAddr("randomUser"); // A simulated random user for testing access control

    uint256 constant AMOUNT = 1e18; // A constant amount (1 token with 18 decimals) used in tests

    /*//////////////////////////////////////////////////////////////
                                SETUP
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Sets up the testing environment before each test function runs.
     * @dev Deploys the `MinimalAccount` and `ERC20Mock` contracts.
     * This setup is skipped if running on a ZkSync chain, as this test suite is for Ethereum-like AA.
     */
    function setUp() public skipZkSync {
        // Deploy the MinimalAccount and get HelperConfig instance.
        DeployMinimal deployMinimal = new DeployMinimal();
        (helperConfig, minimalAccount) = deployMinimal.deployMinimalAccount();
        // Deploy a mock USDC token.
        usdc = new ERC20Mock();
        // Initialize the SendPackedUserOp script.
        sendPackedUserOp = new SendPackedUserOp();
    }

    /*//////////////////////////////////////////////////////////////
                             UNIT TESTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Tests that the owner of the MinimalAccount can successfully execute commands.
     * @dev Mints USDC to the MinimalAccount by calling `execute` from the account's owner.
     */
    function testOwnerCanExecuteCommands() public skipZkSync {
        // Arrange
        // Assert initial USDC balance of MinimalAccount is 0.
        assertEq(usdc.balanceOf(address(minimalAccount)), 0);
        address dest = address(usdc); // Target address for the call is the mock USDC contract
        uint256 value = 0; // No ETH value sent with the call
        // Encode the function data for `ERC20Mock.mint(address account, uint256 amount)`.
        bytes memory functionData = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);

        // Act
        // Prank as the MinimalAccount's owner and call `execute`.
        vm.prank(minimalAccount.owner());
        minimalAccount.execute(dest, value, functionData);

        // Assert
        // Verify that the USDC balance of MinimalAccount increased by `AMOUNT`.
        assertEq(usdc.balanceOf(address(minimalAccount)), AMOUNT);
    }

    /**
     * @notice Tests that a non-owner cannot execute commands on the MinimalAccount.
     * @dev Attempts to call `execute` from a random user and expects a revert.
     */
    function testNonOwnerCannotExecuteCommands() public skipZkSync {
        // Arrange
        // Assert initial USDC balance of MinimalAccount is 0.
        assertEq(usdc.balanceOf(address(minimalAccount)), 0);
        address dest = address(usdc);
        uint256 value = 0;
        bytes memory functionData = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);

        // Act
        // Prank as a random user (not the owner).
        vm.prank(randomuser);
        // Expect a revert with `MinimalAccount__NotFromEntryPointOrOwner` error.
        vm.expectRevert(MinimalAccount.MinimalAccount__NotFromEntryPointOrOwner.selector);
        minimalAccount.execute(dest, value, functionData); // Attempt to execute as non-owner
    }

    /**
     * @notice Tests the signature recovery of a `PackedUserOperation`.
     * @dev Generates a signed UserOperation, then recovers the signer from its hash and signature,
     * asserting that the recovered signer is the MinimalAccount's owner.
     */
    function testRecoverSignedOp() public skipZkSync {
        // Arrange
        // Assert initial USDC balance of MinimalAccount is 0.
        assertEq(usdc.balanceOf(address(minimalAccount)), 0);
        address dest = address(usdc);
        uint256 value = 0;
        // Encode the function data for `ERC20Mock.mint`.
        bytes memory functionData = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);
        // Encode the `execute` call data for the UserOperation.
        bytes memory executeCallData =
            abi.encodeWithSelector(MinimalAccount.execute.selector, dest, value, functionData);
        // Generate a fully signed UserOperation.
        PackedUserOperation memory packedUserOp = sendPackedUserOp.generateSignedUserOperation(
            executeCallData, helperConfig.getConfig(), address(minimalAccount)
        );
        // Get the UserOperation hash from the EntryPoint.
        bytes32 userOperationHash = IEntryPoint(helperConfig.getConfig().entryPoint).getUserOpHash(packedUserOp);

        // Act
        // Recover the signer address from the UserOperation hash and its signature.
        address actualSigner = ECDSA.recover(userOperationHash.toEthSignedMessageHash(), packedUserOp.signature);

        // Assert
        // Verify that the recovered signer is indeed the owner of the MinimalAccount.
        assertEq(actualSigner, minimalAccount.owner());
    }

    /**
     * @notice Tests the `validateUserOp` function of the MinimalAccount.
     * @dev Simulates the EntryPoint calling `validateUserOp` and asserts the returned validation data.
     */
    function testValidationOfUserOps() public skipZkSync {
        // Arrange
        // Assert initial USDC balance of MinimalAccount is 0.
        assertEq(usdc.balanceOf(address(minimalAccount)), 0);
        address dest = address(usdc);
        uint256 value = 0;
        // Encode function data for minting.
        bytes memory functionData = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);
        // Encode execute call data.
        bytes memory executeCallData =
            abi.encodeWithSelector(MinimalAccount.execute.selector, dest, value, functionData);
        // Generate a signed UserOperation.
        PackedUserOperation memory packedUserOp = sendPackedUserOp.generateSignedUserOperation(
            executeCallData, helperConfig.getConfig(), address(minimalAccount)
        );
        // Get UserOperation hash.
        bytes32 userOperationHash = IEntryPoint(helperConfig.getConfig().entryPoint).getUserOpHash(packedUserOp);
        uint256 missingAccountFunds = 1e18; // Simulate some missing funds for pre-payment test

        // Act
        // Prank as the EntryPoint and call `validateUserOp`.
        vm.prank(helperConfig.getConfig().entryPoint);
        uint256 validationData = minimalAccount.validateUserOp(packedUserOp, userOperationHash, missingAccountFunds);
        // Assert that validation data is 0 (which corresponds to SIG_VALIDATION_SUCCESS in Helpers.sol).
        assertEq(validationData, 0);
    }

    /**
     * @notice Tests that the EntryPoint can successfully execute commands on the MinimalAccount.
     * @dev Simulates the full ERC-4337 flow: an EntryPoint receiving a UserOperation and executing it.
     */
    function testEntryPointCanExecuteCommands() public skipZkSync {
        // Arrange
        // Assert initial USDC balance of MinimalAccount is 0.
        assertEq(usdc.balanceOf(address(minimalAccount)), 0);
        address dest = address(usdc);
        uint256 value = 0;
        // Encode function data for minting.
        bytes memory functionData = abi.encodeWithSelector(ERC20Mock.mint.selector, address(minimalAccount), AMOUNT);
        // Encode execute call data.
        bytes memory executeCallData =
            abi.encodeWithSelector(MinimalAccount.execute.selector, dest, value, functionData);
        // Generate a signed UserOperation.
        PackedUserOperation memory packedUserOp = sendPackedUserOp.generateSignedUserOperation(
            executeCallData, helperConfig.getConfig(), address(minimalAccount)
        );

        // Fund the MinimalAccount with some ETH for gas fees (simulated).
        vm.deal(address(minimalAccount), 1e18);

        // Place the UserOperation into an array for `handleOps`.
        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = packedUserOp;

        // Act
        // Prank as a random user (beneficiary) and call `handleOps` on the EntryPoint.
        // This simulates a bundler sending the UserOperation to the EntryPoint.
        vm.prank(randomuser);
        IEntryPoint(helperConfig.getConfig().entryPoint).handleOps(ops, payable(randomuser));

        // Assert
        // Verify that the USDC balance of MinimalAccount increased, indicating successful execution.
        assertEq(usdc.balanceOf(address(minimalAccount)), AMOUNT);
    }
}
