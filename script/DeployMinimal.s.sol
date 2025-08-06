// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script} from "forge-std/Script.sol";
import {MinimalAccount} from "src/ethereum/MinimalAccount.sol";
import {HelperConfig} from "script/HelperConfig.s.sol";

/**
 * @title DeployMinimal
 * @author Mohamed Kamal
 * @notice This script handles the deployment of the MinimalAccount smart contract.
 * @dev It fetches network configuration, deploys the `MinimalAccount` with a specified EntryPoint,
 * and transfers its ownership.
 */
contract DeployMinimal is Script {
    /*//////////////////////////////////////////////////////////////
                            FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice The main function to run this deployment script.
     * @dev It calls the `deployMinimalAccount` helper function.
     */
    function run() public {
        deployMinimalAccount();
    }

    /**
     * @notice Deploys a new MinimalAccount contract.
     * @dev This function retrieves network configuration (including EntryPoint and deployer account)
     * from `HelperConfig`, deploys the `MinimalAccount` contract, and transfers its ownership
     * to the configured account.
     * @return helperConfig The `HelperConfig` instance used.
     * @return minimalAccount The deployed `MinimalAccount` contract instance.
     */
    function deployMinimalAccount() public returns (HelperConfig, MinimalAccount) {
        // Initialize HelperConfig to get network-specific configurations.
        HelperConfig helperConfig = new HelperConfig();
        // Get the active network configuration.
        HelperConfig.NetworkConfig memory config = helperConfig.getConfig();

        // Start broadcasting transactions from the configured deployer account.
        vm.startBroadcast(config.account);
        // Deploy the MinimalAccount contract, passing the EntryPoint address to its constructor.
        MinimalAccount minimalAccount = new MinimalAccount(config.entryPoint);
        // Transfer ownership of the MinimalAccount to the configured deployer account.
        minimalAccount.transferOwnership(config.account);
        // Stop broadcasting transactions.
        vm.stopBroadcast();

        // Return the HelperConfig instance and the deployed MinimalAccount contract.
        return (helperConfig, minimalAccount);
    }
}
