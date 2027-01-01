# Chia profile

The Chia profile is specified by the [draft CHIP: dApp–wallet connection profile](../../chips/chip-draft-wallet-connection-profile.md). This page summarises it and adds what is specific to AspenLink. If the two disagree, the CHIP wins.

Chain IDs (CAIP-2): `chia:mainnet`, `chia:testnet11`. The handshake's `connect` result carries `"profiles": {"chia": 1}`, and each granted Chia scope carries its account and, in `capabilities`, the features (`chia:chip0002`, `chia:offers`, …) and genesis challenge ([protocol §5](../protocol.md#5-handshake)).

## Methods

The CHIP-0002 core, carried as `chip0002_*`, so dApp code written for `window.chia` works unchanged behind the SDK's provider:

| Method | Approval class | Notes |
|---|---|---|
| `chip0002_connect` | read | Returns `true` once paired |
| `chip0002_chainId` | read | |
| `chip0002_walletSwitchChain` | identity | Optional |
| `chip0002_getPublicKeys` | identity | |
| `chip0002_filterUnlockedCoins` | read | |
| `chip0002_getAssetCoins` | read | Paged. Keep pages small (10 coins) over WalletConnect |
| `chip0002_getAssetBalance` | read | Must sum every coin |
| `chip0002_signCoinSpends` | sign | Largest payloads; compression and chunking apply. Wallets must clear-sign |
| `chip0002_signMessage` | sign | |
| `chip0002_sendTransaction` | spend | |

Extensions, in the canonical shapes the CHIP defines (taken from Sage's current methods):

| Method | Approval class |
|---|---|
| `chia_getCapabilities` | read |
| `chia_getAddress` | identity |
| `chia_getWalletBalances` (`assetIds`) | read |
| `chia_send` | spend |
| `chia_createOffer` (asset IDs, `expiresAt`) | spend |
| `chia_takeOffer` | spend |
| `chia_cancelOffer` (`id`, `offChain`) | destructive |
| `chia_getAllOffers`, `chia_getOfferRecord` | read (identity with `includeOfferData`) |
| `chia_importOffer` | spend |
| `chia_createPartialOffer` (CHIP-0052) | spend |
| `chia_signMessageByAddress` | sign |
| `chia_getRequestResult` | read |

Wallets list what they support in the granted scope's `methods` and features.

## Encoding

Amounts are decimal strings. XCH is `null`. Keys are camelCase, except inside CHIP-0002 objects, which keep CHIP-0002's snake_case. Write methods accept an optional `requestId`. See the CHIP for details.

The profile's `requestId` (24 hours, with `chia_getRequestResult`) sits above the protocol's request `id` (which lasts until the request expires, with `al_getStatus`). It is what makes writes safe to resolve over the WalletConnect transport, which has no `id` of its own across reconnects ([reliability.md](../reliability.md)).

## Events

| Event | Data |
|---|---|
| `accountChanged` | `{ "account": "chia:mainnet:<fingerprint>" }`, or `{}` |
| `chainChanged` | `{ "chainId": "chia:testnet11" }` (CAIP-2; the injected provider passes CHIP-0002's `"testnet11"` form) |

## Errors

The CHIP's table: CHIP-0002's 4000 to 4005 and 4029, plus 4030 (expired), 4031 (too large), 4033 (account unavailable), 4034 (chain unavailable), 4100 (session ended) and 4500 (wallet error, with `data.reason`). Transport-level codes are in [../protocol.md](../protocol.md).

## Wallets that predate the profile

The SDK's profile layer adapts the same high-level calls to whatever a session grants ([WalletConnect compatibility](../walletconnect-compat.md#wallets-that-predate-the-chia-profile)):

| High-level call | Profile wallet / Sage | Reference wallet today |
|---|---|---|
| `getAddress()` | `chia_getAddress` | `chia_getCurrentAddress` (`walletId: 1`) |
| `getBalances()` | `chia_getWalletBalances` | `chia_getWallets` + `chia_getWalletBalances` (`walletIds`) |
| `createOffer()` | `chia_createOffer` | `chia_getWallets` → `chia_addCATToken` (asks the app) → `chia_createOfferForIds`. Fails with `unsupported` if `expiresAt` is set |
| `takeOffer()` / `cancelOffer()` | same names | same names; `id` sent as `tradeId` |
| `send()` | `chia_send` | `chia_sendTransaction` / `chia_spendCAT` |
| `coinSigner` | `chip0002_getAssetCoins` + `chip0002_signCoinSpends` | not available |
| `pushSpendBundle()` | `chip0002_sendTransaction`, then optional Coinset `push_tx` | `chia_pushTransactions` (`sign: false`), then optional Coinset |

The Sage adapter also translates Sage's 4001 errors into the profile's codes until Sage declares the profile.
