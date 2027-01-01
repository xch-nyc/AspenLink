# EVM profile (`eip155`): Ethereum and Base

Status: **Planned**, Tier 1. Follows the [Profile Standard](../../standards/profile-standard.md); design in [chain-modules.md](../chain-modules.md). First user: warp.green.

One profile covers every EVM chain. Ethereum is `eip155:1` and Base is `eip155:8453`; testnets are `eip155:11155111` (Sepolia) and `eip155:84532` (Base Sepolia). Accounts are CAIP-10 (`eip155:8453:0xabc…`).

The authority is the EIPs. This profile writes no new EVM semantics. It lists methods, gives each one the core metadata, and maps errors.

## Feature sets and methods

| Feature set | Methods | Class | Idempotent | Standard |
|---|---|---|---|---|
| `eip155:core` | `eth_requestAccounts`, `eth_accounts`, `eth_chainId` | identity / read | yes | EIP-1193 (Final) |
| | `personal_sign` | sign | no | EIP-191 |
| | `eth_sendTransaction` | spend | no | EIP-1193 |
| | `wallet_switchEthereumChain` | read | yes | EIP-3326 |
| | `wallet_addEthereumChain` | identity | yes | EIP-3085 (Stagnant, still widely used) |
| | `wallet_watchAsset` | identity | yes | EIP-747 (Final) |
| `eip155:typedData` | `eth_signTypedData_v4` | sign | no | EIP-712 |
| `eip155:calls` | `wallet_getCapabilities` | read | yes | EIP-5792 (Final) |
| | `wallet_sendCalls` | spend | no | EIP-5792; atomic batches; EIP-7702 upgrades reported as `atomic: "ready"` |
| | `wallet_getCallsStatus`, `wallet_showCallsStatus` | read | yes | EIP-5792 |
| `eip155:permissions` (later) | `wallet_requestExecutionPermissions`, `wallet_getSupportedExecutionPermissions`, `wallet_revokeExecutionPermission` | spend / read / destructive | — | ERC-7715 (Draft) |

`eth_sign` and `eth_signTransaction` are not in the profile.

**Node RPC methods** (`eth_call`, `eth_getBalance`, `eth_blockNumber`, `eth_estimateGas`, `eth_getTransactionReceipt` and the other read methods) are marked `route: node`. The dApp SDK sends them to the dApp's own RPC endpoint, as wagmi's transports already do, and never to the wallet over relays.

**Request IDs:** EIP-5792's call-bundle `id` serves as the profile's request ID. A `wallet_sendCalls` whose reply was lost is resolved with `wallet_getCallsStatus`, the EVM equivalent of `chia_getRequestResult`. A plain `eth_sendTransaction` has no such ID, so a lost reply leaves the result unknown. The SDK reports orphan risk and dApps should prefer `wallet_sendCalls` when the wallet supports it.

## Events

`accountsChanged`, `chainChanged` (EIP-1193). `disconnect` comes from the core.

## Errors

| Core reason | Code |
|---|---|
| `user_rejected` | 4001 |
| `unauthorized` | 4100 |
| `unsupported_method` | 4200 |
| `session_ended` | 4900 |
| chain not granted | 4901 |
| `invalid_params` | -32602 |
| `wallet_error` | -32603 |
| `expired`, `too_large`, `rate_limited`, `unsupported_version` | 5xxx range reserved by AspenLink, with `data.al` set |

EIP-5792's own codes (5700 to 5760) pass through unchanged.

## Facade

- An **EIP-1193 provider**, announced with **EIP-6963** under the name of the connected wallet ("Sage via AspenLink").
- A **wagmi connector**, `aspenLink()`. It works with Reown AppKit's wagmi adapter, RainbowKit and ConnectKit, because they all accept wagmi connectors.
- The provider holds a current chain, as EIP-1193 expects. Requests are scoped to it. `wallet_switchEthereumChain` to an already-granted chain switches locally and emits `chainChanged` without a prompt. A chain that isn't granted goes to the wallet.

## WalletConnect binding

Identity mapping: namespace `eip155`, same method names and events. Session properties are passed through.

## warp.green

warp.green today ([warp-ui](https://github.com/warpdotgreen/warp-ui)):

- **EVM side:** Reown AppKit with the wagmi adapter (wagmi v3, viem), using its own WalletConnect project ID. Networks are Ethereum, Base, Sepolia and Base Sepolia.
- **Chia side:** a hand-written `ChiaWalletManager` with Goby, Sage and generic WalletConnect modules, and a second project ID. The generic module requests reference-wallet method names, and Sage has its own module ([survey](../../research/walletconnect-survey.md)).

Plan:

| Step | warp.green change | Needs |
|---|---|---|
| 1 | Replace `ChiaWalletManager` with `@aspenlink/chia`. Keep AppKit for EVM. | Chia profile, Sage and reference-wallet adapters, WalletConnect transport. Covers the warp.green items in the survey |
| 2 | Add the `aspenLink()` wagmi connector to the existing AppKit config. | This profile and its facade. No visible change for EVM users who don't pick it |
| 3 | One connect dialog for both sides of a transfer: "Chia: Sage ✓, Base: needed". | Multi-session routing in the dApp SDK |
| 4 | A wallet holding both Chia and EVM keys pairs both scopes in one session. | A wallet that does this. None exists yet |

The goal is for all of warp.green's wallet connections to go through AspenLink. Step 1 delivers the most value soonest and doesn't depend on any EVM wallet adopting AspenLink. After step 3, warp.green can drop its direct AppKit dependency: AppKit's EVM wallet list stays available through the AspenLink SDK's WalletConnect transport.

## Conformance

- Vectors for every method, including EIP-712 and EIP-5792 payloads.
- The facade passes wagmi's connector tests and viem's EIP-1193 provider tests.
- A mock EVM wallet built on viem's local accounts, for dApp tests.
