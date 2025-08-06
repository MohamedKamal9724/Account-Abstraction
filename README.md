# Foundry Account Abstraction (AA) Project

## Project Overview

This project provides a robust and illustrative implementation of **Account Abstraction (AA)**, adhering to **ERC-4337 standards on Ethereum** and showcasing **native AA capabilities on zkSync Era**. Developed entirely within the **Foundry** framework, this system demonstrates how smart contract wallets can manage user funds and execute transactions without relying on externally owned accounts (EOAs) for signing. It's a foundational example for building advanced, flexible, and customizable on-chain accounts.

The project clearly highlights the core components of Account Abstraction, including **UserOperations**, **EntryPoints**, and custom **Smart Accounts**. It offers a comprehensive understanding of how these elements interact to enable a seamless and powerful user experience in a decentralized environment.

---

## Core Features

This project explores Account Abstraction across different EVM environments:

* **Smart Accounts**: Implements custom smart contract wallets (`MinimalAccount.sol` for Ethereum-like chains and `ZkMinimalAccount.sol` for zkSync Era) that directly own funds and execute transactions.
* **UserOperations (ERC-4337)**: Demonstrates the construction, signing, and submission of `UserOperations` – the pseudo-transactions that bundlers pick up and relay to the `EntryPoint` for execution.
* **EntryPoint Interaction (Ethereum)**: Shows how a smart account on Ethereum interacts with a centralized `EntryPoint` contract to validate and execute `UserOperations`, adhering to the ERC-4337 standard.
* **Native Account Abstraction (zkSync Era)**: Highlights the unique native AA implementation on zkSync Era, where the `Bootloader` directly interacts with the smart account, eliminating the need for an external `EntryPoint` contract for a more integrated experience.
* **Flexible Transaction Execution**: Smart accounts can execute arbitrary calls (`execute` function) to any destination contract, enabling complex multi-call transactions.
* **Signature Validation**: Implements custom signature validation logic within the smart accounts, allowing for flexible signature schemes beyond traditional ECDSA (e.g., multi-sig, social recovery, or other cryptographic curves).
* **Gas Sponsorship (Conceptual)**: The underlying framework supports paymasters, allowing third parties to sponsor transaction fees, significantly improving user experience by removing the need for native token gas payments. (Note: A paymaster is not fully implemented in this minimal example).
* **Foundry-Native Development**: Leverages Foundry's powerful toolkit for efficient contract development, robust testing (including cross-chain and system-level tests for zkSync), and streamlined deployment.

---

## Technological Stack

This project is built upon a cutting-edge Web3 development stack:

* **[Foundry](https://book.getfoundry.sh/)**: The high-performance toolkit for Ethereum smart contract development, providing `forge` for compiling, testing, and deploying, and `cast` for command-line interaction.
* **[Solidity](https://soliditylang.org/)**: The primary language for smart contract implementation on EVM-compatible blockchains.
* **[OpenZeppelin Contracts](https://openzeppelin.com/contracts/)**: A library of battle-tested smart contracts, providing secure and audited implementations for `Ownable`, `ERC20Mock`, and cryptography utilities (`ECDSA`, `MessageHashUtils`).
* **[Account Abstraction Contracts](https://github.com/eth-infinitism/account-abstraction)**: The official ERC-4337 smart contracts, including `EntryPoint` and `PackedUserOperation` interfaces, forming the backbone of the AA implementation.
* **[Foundry Era Contracts](https://github.com/matter-labs/foundry-era-contracts)**: Specialized contracts and libraries for developing and testing on zkSync Era, including `IAccount` and `Transaction` types for native AA.
* **[Foundry-DevOps](https://github.com/cyfrin/foundry-devops)**: A collection of useful scripts and tools, including `ZkSyncChainChecker` for conditional testing across different chain types.

---

## Getting Started

Follow these steps to set up and run the Foundry Account Abstraction project on your local machine.

### Prerequisites

Before you begin, ensure you have the following installed:

* **Foundry**: Install Foundry by following the instructions on the [official Foundry Book](https://book.getfoundry.sh/getting-started/installation).
* **Git**: Ensure Git is installed for cloning the repository.
* **`.env` file**: Create a `.env` file in the root directory of your project. This file will store your sensitive environment variables (e.g., RPC URLs, private keys). An example `.env.example` file will be provided in the repository for guidance.

### Project Setup

1.  **Clone the repository**:
    ```bash
    git clone [your-repository-url] # Replace with your project's GitHub URL
    cd [your-project-directory]     # Navigate into the cloned project
    ```

2.  **Initialize Foundry & Install Dependencies**:
    ```bash
    forge init --force # Initializes a new Foundry project structure (if not already done)
    make install       # Executes Makefile command to install required Git submodules (e.g., Account Abstraction, OpenZeppelin)
    ```

---

## Usage Guide

This section details how to build, test, deploy, and interact with your Account Abstraction smart contracts.

### Build and Compile Contracts

Compile all Solidity smart contracts and scripts. This process checks for syntax errors and generates the necessary artifacts.

```bash
forge build
```

### Testing

Run the comprehensive test suites to ensure the correctness and security of your `MinimalAccount` (Ethereum) and `ZkMinimalAccount` (zkSync) implementations.

* **Run All Tests**:
    ```bash
    forge test
    ```

* **Run Specific Test**:
    ```bash
    forge test --match-test <testFunctionName>
    # Example: forge test --match-test testOwnerCanExecuteCommands (for Ethereum AA)
    # Example: forge test --match-test testZkValidateTransaction --system-mode=true (for zkSync AA)
    ```
    * **Note for zkSync Tests**: Tests for `ZkMinimalAccount` often require Foundry to be run in system mode. Use the flag `--system-mode=true` when executing these tests.

* **Generate Code Coverage Report**:
    ```bash
    forge coverage
    ```
    For a detailed report showing untested code paths:
    ```bash
    forge coverage --report debug > coverage.txt
    ```

* **Debug a Test**: Step through the contract's execution opcode by opcode for in-depth analysis.
    ```bash
    forge test --debug <testFunctionName>
    ```

### Local Development Chain (Anvil)

Anvil is Foundry's fast local Ethereum blockchain, ideal for rapid prototyping and testing.

* **Start Anvil**: Open a new terminal and run:
    ```bash
    anvil -m 'test test test test test test test test test test test junk' --steps-tracing --block-time 1
    ```
    (Keep this terminal running while you deploy/test locally.)

### Deployment

Deploy your `MinimalAccount` smart account to your local Anvil chain or a public testnet. `ZkMinimalAccount` is typically deployed differently on zkSync Era (often via a factory). Ensure your `.env` file is correctly configured with the required RPC URLs and private keys.

* **Deploy `MinimalAccount` (Ethereum-like chains)**:
    ```bash
    forge script script/DeployMinimal.s.sol:DeployMinimal --rpc-url <YOUR_RPC_URL> --private-key <YOUR_PRIVATE_KEY> --broadcast
    ```
    *(This script deploys the `MinimalAccount` and transfers its ownership.)*

### Contract Interactions (Example `cast` Commands)

Interact with your deployed smart accounts and the EntryPoint contract using `cast` commands.

* **Send a `PackedUserOperation` (Ethereum AA)**:
    *(This script constructs, signs, and sends a `UserOperation` to the EntryPoint.)*
    ```bash
    forge script script/SendPackedUserOp.s.sol:SendPackedUserOp --rpc-url <YOUR_RPC_URL> --private-key <YOUR_PRIVATE_KEY> --broadcast
    ```
    *(The `UserOperation` in the script is configured to approve a random address to spend USDC from your `MinimalAccount`.)*

* **Get `MinimalAccount` EntryPoint Address**:
    ```bash
    cast call <MINIMAL_ACCOUNT_ADDRESS> "getEntryPoint()(address)" --rpc-url <your_rpc_url>
    ```

* **Check Token Balance of Smart Account**:
    ```bash
    cast call <USDC_TOKEN_ADDRESS> "balanceOf(address)(uint256)" <SMART_ACCOUNT_ADDRESS> --rpc-url <your_rpc_url>
    ```

* **Get Owner of Smart Account**:
    ```bash
    cast call <SMART_ACCOUNT_ADDRESS> "owner()(address)" --rpc-url <your_rpc_url>
    ```

* **For zkSync Era Native AA**: Interaction patterns are slightly different as `UserOperations` are native transactions. You would typically use zkSync-specific SDKs or tools to construct and send these transactions, which are then processed directly by the Bootloader. The `ZkMinimalAccountTest.t.sol` provides examples of how the Bootloader interacts with the account.
