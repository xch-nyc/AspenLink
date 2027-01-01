# WalletConnect compatibility

Goal: **either side can upgrade on its own, safely.** The AspenLink SDK speaks WalletConnect v2 internally on both the dapp and the wallet side, so an app swaps its WalletConnect SDK for the AspenLink SDK and nothing breaks for anyone still on WalletConnect. When both sides have upgraded, sessions run over AspenLink.

## Compatibility matrix

| Dapp | Wallet | What happens |
|---|---|---|
| WalletConnect only | WalletConnect only | Unchanged: plain WalletConnect. |
| **AspenLink** | WalletConnect only | Dapp shows a `wc:` link with an `al=` parameter. The wallet ignores `al=` and pairs over WalletConnect. Dapp SDK uses its built-in WalletConnect transport. Keeps working. |
| WalletConnect only | **AspenLink** | Wallet receives a plain `wc:` link (no `al=`) and pairs using the WalletConnect transport built into the wallet SDK. Keeps working. |
| **AspenLink** | **AspenLink** | Wallet sees `al=` (or an `aspenlink://` link) and pairs over AspenLink: multi-relay, metrics, direct paths. |

Consequences:

- Apps **remove the WalletConnect SDK and its configuration from their own code** and depend only on the AspenLink SDK. WalletConnect becomes an internal, optional transport inside the SDK (it needs a Reown project ID, set in AspenLink's config; without one the fallback is off and users see a friendly message, see below).
- No flag day: dapps and wallets upgrade in any order.
- Once WalletConnect usage is negligible, the transport is switched off in config, and later removed from the SDK.

## Wallets that predate the Chia profile

Sessions over the WalletConnect transport usually reach a wallet that doesn't implement the [Chia profile](profiles/chia.md) yet. The SDK's profile layer therefore routes each high-level call through an adapter. The adapter is chosen from the methods the session grants and the profile version the wallet declares, never from the wallet's name or from error text.

| Wallet | Adapter |
|---|---|
| Declares profile version 1 | None |
| Sage | Translates its 4001 errors into the profile's reasons. Accepts `""` for XCH. Sums balances itself where `chip0002_getAssetBalance` counts 10 coins. Detects a version that drops `expiresAt` |
| Chia reference wallet | Builds offers through `chia_getWallets`, `chia_addCATToken` and `chia_createOfferForIds`. Sends through `chia_sendTransaction` and `chia_spendCAT`. Pushes through `chia_pushTransactions` with `sign: false`. Normalises its mixed-case replies |

The call-by-call mapping is in the [Chia profile](profiles/chia.md#wallets-that-predate-the-profile). The [survey](../research/walletconnect-survey.md) documents the wallet behaviour behind it.

Adapters are temporary. Each is removed once its wallet declares profile version 1 and adapter-routed sessions fall under 2%. The dashboard tracks that share.

The profile layer and adapters don't depend on the Nostr transport. A dapp can use the AspenLink SDK with only the WalletConnect transport enabled. The transport's own reliability rules are in [sdk.md](sdk.md#walletconnect-transport).

## Fallback only when a Reown project ID is configured

The WalletConnect transport is enabled **only if a Reown project ID is set** in that app's AspenLink config. Without one, the SDK never attempts WalletConnect and shows a friendly message instead of failing silently.

| Side | No project ID configured | Message (default text, overridable and localized) |
|---|---|---|
| Dapp | QR and "Open in wallet" carry a plain `aspenlink://` link (no `wc:` wrapper). If no wallet connects within 30 s, a hint appears under the QR. | "Nothing happening? Your wallet may not support AspenLink yet. Update your wallet, or try a wallet that does." (with a link to a supported-wallets page) |
| Wallet | A plain `wc:` link (from a WalletConnect-only dapp) is recognised but not paired. | "This site uses WalletConnect, which isn't enabled in this wallet. Ask the site to add AspenLink support, or connect with another wallet." |

Errors are typed (`WalletConnectUnavailable`, reason `no_project_id`) so apps can replace the default UI. The dashboard counts these events, so operators can see how often a missing fallback turns users away.

## Why both SDKs speak WalletConnect

WalletConnect-only wallets connect to WalletConnect's relay, whose URL is hardcoded in the wallet (e.g. Sage sets `relayUrl: 'wss://relay.walletconnect.org'`; the Chia reference wallet pins WalletConnect relays in its Content-Security-Policy). They never reach AspenLink relays. So the SDKs speak both protocols, on both sides.

There is no server-side bridge between the two networks. A bridge would have to decrypt every message to translate it, which breaks end-to-end encryption.

## Dapp side

- The dapp SDK bundles WalletConnect's `SignClient` as a second transport behind the same `request()` API.
- **One QR code:** a standard `wc:` URI with an extra `al=` parameter carrying the AspenLink link (URL-encoded):
  `wc:<topic>@2?relay-protocol=irn&symKey=...&expiryTimestamp=...&al=aspenlink%3A%2F%2F...`
- An AspenLink wallet sees `al=` and pairs over AspenLink, ignoring WalletConnect.
- A WalletConnect-only wallet ignores the unknown parameter and pairs over WalletConnect. This must be tested against each wallet's URI parser. If a wallet rejects unknown parameters, the dialog shows two QR codes instead.
- The SDK reports which protocol each session used.

## Wallet side

- The wallet SDK accepts `aspenlink://` links, `wc:` links with `al=`, and plain `wc:` links.
- Plain `wc:` links are handled by the WalletConnect transport inside the wallet SDK, which hands requests to the same request loop and the same CHIP-0002 handlers as AspenLink sessions. The wallet's UI and handlers don't need to know which protocol a session uses.
- Existing WalletConnect sessions are migrated or kept alive by the SDK on upgrade, so users don't have to re-pair.

## Degraded mode means

- WalletConnect relay reliability.
- A Reown project ID is required; without it there is no fallback (see above).
- Only client-side metrics (no node metrics).
- No direct-path upgrades.

## Exit

The dashboard tracks the WalletConnect share of sessions. When it stays under 2% for 60 days, dapps can turn the fallback off.
