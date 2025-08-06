// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script} from "forge-std/Script.sol";
import {EntryPoint} from "lib/account-abstraction/contracts/core/EntryPoint.sol";
import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";
import {console2} from "forge-std/console2.sol"; // Using console2 for logging

/**
 * @title HelperConfig
 * @author Mohamed Kamal
 * @notice This contract provides network-specific configuration details for Account Abstraction projects.
 * @dev It handles switching between real EntryPoint and USDC token addresses for various networks
 * and deploys mock contracts for local development environments (e.g., Anvil).
 */
contract HelperConfig is Script {
    /*//////////////////////////////////////////////////////////////
                                ERRORS
    //////////////////////////////////////////////////////////////*/
    // Custom error for when an unsupported or invalid chain ID is encountered.
    error HelperConfig__InvalidChainId();

    /*//////////////////////////////////////////////////////////////
                                TYPES
    //////////////////////////////////////////////////////////////*/
    /**
     * @notice Struct to hold network-specific configuration parameters.
     * @param entryPoint The address of the Account Abstraction EntryPoint contract.
     * @param usdc The address of the USDC token contract (or a mock).
     * @param account The address of the default account to use for deployments/interactions on this network.
     */
    struct NetworkConfig {
        address entryPoint;
        address usdc;
        address account;
    }

    /*//////////////////////////////////////////////////////////////
                           STATE VARIABLES
    //////////////////////////////////////////////////////////////*/
    // Common Chain IDs for various Ethereum networks.
    uint256 constant ETH_MAINNET_CHAIN_ID = 1;
    uint256 constant ETH_SEPOLIA_CHAIN_ID = 11155111;
    uint256 constant ZKSYNC_SEPOLIA_CHAIN_ID = 300; // ZkSync Sepolia testnet
    uint256 constant LOCAL_CHAIN_ID = 31337; // Anvil/Hardhat local development chain
    uint256 constant ARBITRUM_MAINNET_CHAIN_ID = 42_161;
    uint256 constant ZKSYNC_MAINNET_CHAIN_ID = 324; // ZkSync Era mainnet

    // A burner wallet address, often used for testing or as a default account.
    address constant BURNER_WALLET = 0x643315C9Be056cDEA171F4e7b2222a4ddaB9F88D;
    // The default account address used by Anvil.
    address constant ANVIL_DEFAULT_ACCOUNT = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;

    // Stores the active network configuration for local development (Anvil).
    NetworkConfig public localNetworkConfig;
    // Mapping to store network configurations by their chain ID.
    mapping(uint256 chainId => NetworkConfig) public networkConfigs;

    /*//////////////////////////////////////////////////////////////
                            FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Constructor for the HelperConfig contract.
     * @dev Initializes the `networkConfigs` mapping with predefined configurations
     * for various Ethereum networks (Mainnet, Sepolia, ZkSync, Arbitrum).
     */
    constructor() {
        networkConfigs[ETH_SEPOLIA_CHAIN_ID] = getEthSepoliaConfig();
        networkConfigs[ETH_MAINNET_CHAIN_ID] = getEthMainnetConfig();
        networkConfigs[ZKSYNC_MAINNET_CHAIN_ID] = getZkSyncConfig();
        networkConfigs[ARBITRUM_MAINNET_CHAIN_ID] = getArbMainnetConfig();
        // ZKSYNC_SEPOLIA_CHAIN_ID is not directly assigned here but can be fetched via getConfigByChainId
    }

    /**
     * @notice Retrieves the network configuration for the current blockchain.
     * @dev This function calls `getConfigByChainId` with the current `block.chainid`.
     * @return A `NetworkConfig` struct containing the configuration for the current chain.
     */
    function getConfig() public returns (NetworkConfig memory) {
        return getConfigByChainId(block.chainid);
    }

    /**
     * @notice Retrieves the network configuration for a given chain ID.
     * @dev If the chain ID is `LOCAL_CHAIN_ID` (Anvil), it calls `getOrCreateAnvilEthConfig`
     * to deploy mocks if necessary. Otherwise, it returns the stored configuration for the chain ID.
     * Reverts with `HelperConfig__InvalidChainId` if the chain ID is not recognized.
     * @param chainId The ID of the blockchain network.
     * @return A `NetworkConfig` struct containing the configuration for the specified chain.
     */
    function getConfigByChainId(uint256 chainId) public returns (NetworkConfig memory) {
        if (chainId == LOCAL_CHAIN_ID) {
            return getOrCreateAnvilEthConfig();
        } else if (networkConfigs[chainId].account != address(0)) {
            // Check if a configuration exists for the given chainId (by checking if account is not zero address)
            return networkConfigs[chainId];
        } else {
            revert HelperConfig__InvalidChainId(); // Revert if chainId is not supported
        }
    }

    /*//////////////////////////////////////////////////////////////
                                CONFIGS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Provides the hardcoded network configuration for Ethereum Mainnet.
     * @dev This is a pure function. It returns the EntryPoint V7 address and a common USDC address.
     * @return A `NetworkConfig` struct for Ethereum Mainnet.
     */
    function getEthMainnetConfig() public pure returns (NetworkConfig memory) {
        // EntryPoint V7 address for Mainnet: https://blockscan.com/address/0x0000000071727De22E5E9d8BAf0edAc6f37da032
        return NetworkConfig({
            entryPoint: 0x0000000071727De22E5E9d8BAf0edAc6f37da032,
            usdc: 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48,
            account: BURNER_WALLET // Uses a predefined burner wallet for interactions
        });
    }

    /**
     * @notice Provides the hardcoded network configuration for Ethereum Sepolia Testnet.
     * @dev This is a pure function. It returns the official Sepolia EntryPoint address and a mock USDC address.
     * @return A `NetworkConfig` struct for Ethereum Sepolia.
     */
    function getEthSepoliaConfig() public pure returns (NetworkConfig memory) {
        return NetworkConfig({
            entryPoint: 0x5FF137D4b0FDCD49DcA30c7CF57E578a026d2789,
            usdc: 0x53844F9577C2334e541Aec7Df7174ECe5dF1fCf0, // Update with your own mock token if needed
            account: BURNER_WALLET
        });
    }

    /**
     * @notice Provides the hardcoded network configuration for Arbitrum Mainnet.
     * @dev This is a pure function. It returns the EntryPoint V7 address and a common USDC address.
     * @return A `NetworkConfig` struct for Arbitrum Mainnet.
     */
    function getArbMainnetConfig() public pure returns (NetworkConfig memory) {
        return NetworkConfig({
            entryPoint: 0x0000000071727De22E5E9d8BAf0edAc6f37da032,
            usdc: 0xaf88d065e77c8cC2239327C5EDb3A432268e5831,
            account: BURNER_WALLET
        });
    }

    /**
     * @notice Provides the hardcoded network configuration for ZkSync Sepolia Testnet.
     * @dev This is a pure function. ZkSync supports native Account Abstraction, so no external EntryPoint is needed.
     * @return A `NetworkConfig` struct for ZkSync Sepolia.
     */
    function getZkSyncSepoliaConfig() public pure returns (NetworkConfig memory) {
        return NetworkConfig({
            entryPoint: address(0), // No external EntryPoint needed for native AA on ZkSync
            usdc: 0x5A7d6b2F92C77FAD6CCaBd7EE0624E64907Eaf3E, // Note: This is not the real USDC on ZkSync Sepolia
            account: BURNER_WALLET
        });
    }

    /**
     * @notice Provides the hardcoded network configuration for ZkSync Era Mainnet.
     * @dev This is a pure function. ZkSync supports native Account Abstraction, so no external EntryPoint is needed.
     * @return A `NetworkConfig` struct for ZkSync Era Mainnet.
     */
    function getZkSyncConfig() public pure returns (NetworkConfig memory) {
        return NetworkConfig({
            entryPoint: address(0), // Supports native AA, so no entry point needed
            usdc: 0x1d17CBcF0D6D143135aE902365D2E5e2A16538D4, // USDC address on ZkSync Era Mainnet
            account: BURNER_WALLET
        });
    }

    /**
     * @notice Gets or creates the network configuration for the local Anvil development chain.
     * @dev If a local configuration with a non-zero account address already exists, it returns the cached one.
     * Otherwise, it deploys mock `EntryPoint` and `ERC20Mock` (for USDC) contracts,
     * and returns their addresses along with the `ANVIL_DEFAULT_ACCOUNT`.
     * @return A `NetworkConfig` struct containing mock addresses for Anvil.
     */
    function getOrCreateAnvilEthConfig() public returns (NetworkConfig memory) {
        // Check if a mock configuration has already been deployed and cached for the local network.
        if (localNetworkConfig.account != address(0)) {
            return localNetworkConfig; // Return the cached configuration.
        }

        console2.log("Deploying mocks...");
        // Start broadcasting transactions to deploy the mocks from the Anvil default account.
        vm.startBroadcast(ANVIL_DEFAULT_ACCOUNT);
        // Deploy a new mock EntryPoint contract.
        EntryPoint entryPoint = new EntryPoint();
        // Deploy a new mock ERC20 token (for USDC).
        ERC20Mock erc20Mock = new ERC20Mock();
        // Stop broadcasting transactions.
        vm.stopBroadcast();
        console2.log("Mocks deployed!");

        // Create the NetworkConfig struct with the addresses of the newly deployed mocks.
        localNetworkConfig =
            NetworkConfig({entryPoint: address(entryPoint), usdc: address(erc20Mock), account: ANVIL_DEFAULT_ACCOUNT});
        // Return the new Anvil configuration.
        return localNetworkConfig;
    }
}
