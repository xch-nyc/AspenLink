# Chia WalletConnect survey (December 2026)

How the Chia wallets and dApps that use WalletConnect do it, and where they differ. This survey is the evidence behind the [Chia profile](../technical/profiles/chia.md), the [draft CHIP](../chips/chip-draft-wallet-connection-profile.md) and the SDK's [compatibility layer](../technical/walletconnect-compat.md).

It describes each project at the commit listed. Projects change, so check the current code before relying on a detail. Nothing here is a criticism of these projects: each one solved the same missing-standard problem on its own, and the profile is built from their solutions.

## What was read

| Project | Role | Commit | WalletConnect code |
|---|---|---|---|
| [Chia reference wallet](https://github.com/Chia-Network/chia-blockchain-gui) | Wallet | `2c2a353` (2026-12-09) | `packages/gui/src/electron/commands/`, `components/walletConnect/WalletConnectProvider.tsx`, `@types/WcError.ts` |
| [Sage](https://github.com/xch-dev/sage) | Wallet | `7f7dfe5` (2026-12-13) | `src/walletconnect/`, `src/contexts/WalletConnectContext.tsx` |
| Timberswap (closed source) | dApp | December 2026 | `wallet/sage.ts`, `wallet/types.ts`, `wallet/cloud/` |
| [Chia Gaming](https://github.com/Chia-Network/chia-gaming) | dApp | `66260ce` (2026-12-10) | `front-end/src/lib/wallet/`, `constants/wallet-connect.ts` |
| [warp.green](https://github.com/warpdotgreen/warp-ui) | dApp | `ff17d16` (2026-10-27) | `src/app/bridge/ChiaWalletManager/wallets/` |
| [TibetSwap](https://github.com/Yakuhito/tibet-ui) | dApp | `ee12ec7` (2026-09-16) | `src/utils/walletIntegration/wallets/walletConnect.ts` |
| [Chia sample dApp](https://github.com/Chia-Network/walletconnect-rpcs-dapp) | dApp | `1de7027` (2026-07-15) | `src/contexts/`, `src/constants/wallet-connect.ts` |

## Summary

The two wallets expose different method sets, and no spec ties them together. The reference wallet has 93 `chia_*` methods that wrap its RPC, plus a per-request `fingerprint`, and none of CHIP-0002. Sage has 28 methods: CHIP-0002 as `chip0002_*` plus asset-level `chia_*` helpers. Six names overlap, and four of those take different parameters. Neither wallet emits events. The error codes differ. No method carries a request ID, so a dApp can't tell what happened after a lost reply. Each dApp handles this differently: Timberswap supports Sage only, warp.green asks the user to pick, TibetSwap infers the wallet from an error, and Chia Gaming keeps two method profiles.

## Implementations

### Chia reference wallet

- **How:** one registry (`Commands.ts`) holds each method's schema, prompt text, `requiresSync`, `destructive` and `allowConfirmationBypass`. `parseDappParams` snake-cases params, rejects any key not in the schema, applies defaults and parses big integers. The session account is `chia:<network>:<fingerprint>`, and errors use JSON-RPC and WalletConnect codes.
- **Carried into the profile:** a single registry that drives parsing, prompts and docs; the strict allow-list; distinct error codes.
- **Differs from the profile:**
  - Offers are made by wallet ID, so dApps call `getWallets` and add missing CATs first.
  - `createOfferForIds` takes no expiry.
  - No CHIP-0002 methods, so no general coin-spend signing.
  - No events.
  - No limit on pending prompts.
  - Replies to `createOfferForIds` are camel-cased at the top level only, so they mix `tradeId` and `trade_id`.

### Sage

- **How:** one zod schema per method, with a `confirm` flag. `approveChiaNamespace` grants only the optional methods Sage implements. Each session is bound to one account. At most 3 prompts can wait per session. Requests for offers that have already expired are rejected before prompting. Watch-only wallets refuse signing.
- **Carried into the profile:** grants that reflect real capability; offers by asset ID with `expiresAt`; partial offers; limits on pending prompts; machine-readable `data.code`.
- **Differs from the profile:**
  - Every error is code 4001, which CHIP-0002 defines as "unauthorized".
  - Required methods Sage doesn't implement are approved, and answer with an error when called.
  - No events.
  - No chain reads.
  - Requests are answered one at a time ([sage#1046](https://github.com/xch-dev/sage/issues/1046)).
  - `chip0002_getAssetBalance` sums 10 coins.
  - XCH is `""` in offer params and `null` in balances.

### Timberswap

- **How:** one `Wallet` interface (`wallet/types.ts`) has two implementations: Sage over WalletConnect, and the Chia Cloud Wallet over OAuth and GraphQL. Amounts are `bigint` throughout. Optional features are capabilities on the wallet object, switched on from the session's granted methods. Missing methods become a user-facing "connection is out of date" notice.
  - The WalletConnect client loads lazily, stores under its own `timberswap` prefix and detects the relay refusing the project ID or origin.
  - It retries only after "Failed to publish payload", when the request is known not to have left.
  - Reads time out after 8 to 20 seconds and stay out of the way of a pending prompt.
  - Balance reads are batched into one call per 100 assets. Coin lists are paged at 10. Sign requests over 60 kB are refused.
  - It works around Sage's 10-coin balance cap and detects a Sage that drops `expiresAt`.
  - It is the only dApp that subscribes to `session_event`.
- **Carried into the SDK:** the `Wallet` interface, which is the model for the profile's high-level API. Also the capability flags, the missing-methods notice, the retry rule, balance batching and the size guard.
- **Left for the SDK to add:**
  - A WalletConnect path for the reference wallet. Those users get offer files today.
  - Testnet, and a configurable relay URL.
  - Timeouts and lost-reply checks for writes.
  - Fees as strings, not `Number`.
  - The Sage-specific handling, moved into a shared adapter.

### Chia Gaming

- **How:** two method profiles, `chia-wallet` (14 reference-wallet methods) and `sage` (CHIP-0002), picked by the user. It records which stored session the app trusts.
  - Every request goes through one queue with a 50 ms gap; writes go before polling.
  - Before sending, it checks the session, chain, account and epoch, and waits for the relay.
  - Only requests that are safe to repeat get a 30 s timeout, followed by a relay restart.
  - Errors are typed by outcome: not started, transport (unknown) or response.
  - Big integers stay `bigint` end to end.
  - Sage coins are paged at 10, with an in-memory coin ledger. Pushes fall back to Coinset `push_tx`.
- **Carried into the SDK:** essentially the whole transport layer ([reliability principles](../technical/reliability.md)).
- **Left for the SDK to add:** the method profile chosen from the session, not by the user; a coin ledger that survives reloads; a way to resolve a write whose reply was lost ([chia-gaming#433](https://github.com/Chia-Network/chia-gaming/issues/433) describes such a case).

### warp.green

- **How:** separate Sage and generic-WalletConnect connectors, each with its own `SignClient` and storage prefix. The user picks the wallet. The Sage path uses `chia_createOffer`. The reference-wallet path uses `getWallets` followed by `createOfferForIds`. `bridge/wc/page.tsx` exposes the pairing URI on `window.xch_wc_uri`, so pairing can be automated.
- **Relevant to the profile and SDK:**
  - Amounts are sent as JSON numbers ([warp-ui#62](https://github.com/warpdotgreen/warp-ui/issues/62)). The profile uses decimal strings.
  - The two wallet paths take different offer parameters and handle fees differently. The profile defines one `chia_createOffer`.
  - Client creation and storage clean-up are handled per connector ([warp-ui#69](https://github.com/warpdotgreen/warp-ui/issues/69), [warp-ui#66](https://github.com/warpdotgreen/warp-ui/issues/66)). The SDK creates its client lazily and keeps storage under its own prefix.

### TibetSwap

- **How:** one connector for both wallets. It asks for the union of their methods as required. It identifies Sage when `chia_getWallets` fails with 4001 and the text "Unsupported method". For the reference wallet, it walks the user through adding missing CATs before `createOfferForIds`.
- **Relevant to the profile and SDK:**
  - The wallet is identified from an error, because no capability discovery exists. The profile adds `chia_getCapabilities` and `sessionProperties`.
  - Amounts are sent as JSON numbers. The profile uses decimal strings.
  - The reference wallet's `wallet_id` has to be derived by the dApp. The profile addresses assets by asset ID.

### Chia sample dApp

Requires all 40 of its reference-wallet methods and copies `fingerprint` into every request. Many community integrations started from it.

## Method compatibility

| Capability | Reference wallet | Sage | Used by |
|---|---|---|---|
| Receive address | `chia_getCurrentAddress` / `chia_getNextAddress` | `chia_getAddress` | Timberswap, warp.green, TibetSwap, Chia Gaming |
| One balance | `chia_getWalletBalance` (`walletId`) | `chip0002_getAssetBalance` | Timberswap, Chia Gaming |
| Many balances | `chia_getWalletBalances` (`walletIds`) | `chia_getWalletBalances` (`assetIds`) | Timberswap |
| List assets | `chia_getWallets` | none | warp.green, TibetSwap, Chia Gaming |
| Add a CAT | `chia_addCATToken` | automatic; `chia_updateCat` labels | warp.green, TibetSwap |
| Make an offer | `chia_createOfferForIds` (wallet IDs, no expiry) | `chia_createOffer` (asset IDs, `expiresAt`) | all |
| Partial offer (CHIP-0052) | none | `chia_createPartialOffer` | Timberswap |
| Save an offer | none | `chia_importOffer` | Timberswap |
| Take an offer | `chia_takeOffer` | `chia_takeOffer` (+ `amount`) | Timberswap |
| Cancel an offer | `chia_cancelOffer` (`tradeId`, `secure`) | `chia_cancelOffer` (`id`, `offChain`) | Timberswap, Chia Gaming |
| List offers | `chia_getAllOffers` (`start`, `end`…) | `chia_getAllOffers` (`offset`, `limit`, `status`…) | Timberswap |
| Send | `chia_sendTransaction`, `chia_spendCAT` | `chia_send` | none |
| List coins | `chia_selectCoins`, `chia_getSpendableCoins` | `chip0002_getAssetCoins` | Timberswap, Chia Gaming |
| Sign coin spends | none | `chip0002_signCoinSpends` | Timberswap, Chia Gaming |
| Broadcast | `chia_pushTransactions`, `chia_pushTx` | `chip0002_sendTransaction` | Chia Gaming |
| Sign message | `chia_signMessageByAddress`, `chia_signMessageById` | `chia_signMessageByAddress`, `chip0002_signMessage` | none |
| Chain reads | `chia_getCoinRecordsByNames`, `chia_getHeightInfo`, … | none | Chia Gaming |
| NFTs, DIDs, VCs, DataLayer | about 45 methods | `chia_getNfts`, `chia_bulkMintNfts` | none |

## What no implementation has

1. No shared method spec, and names drift (`chia_getNFTs` vs `chia_getNfts`).
2. No events, although CHIP-0002 defines `accountChanged` and `chainChanged`.
3. No request IDs, so lost replies are ambiguous.
4. Error codes differ between the wallets, and from CHIP-0002.
5. No capability discovery, so dApps infer which wallet they are talking to.
6. Amounts are JSON numbers in two dApps, which lose precision above 2^53 − 1 mojos.
7. Most dApps put methods in `requiredNamespaces`, not `optionalNamespaces`.
8. The relay's payload limit (around 100 kB) isn't documented, so each dApp sets its own size guard.
9. `chia:testnet` doesn't say which testnet, and no genesis challenge is carried.

## What this means for AspenLink

- The Chia profile covers the reference wallet, which has no `chip0002_*` methods today.
- The WalletConnect transport inside the SDK has per-wallet adapters, because most sessions reach a wallet that predates the profile ([WalletConnect compatibility](../technical/walletconnect-compat.md)).
- The [draft CHIP](../chips/chip-draft-wallet-connection-profile.md) standardizes the method layer for every transport.

## Related work not reviewed in depth

[@maximedogawa/chia-wallet-connect-react](https://www.pkgstats.com/pkg:@maximedogawa/chia-wallet-connect-react) and [pengui#120](https://github.com/maximedogawa/pengui/pull/120): community wallet abstractions.
