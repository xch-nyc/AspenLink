# Rollout and adoption

## Thesis

Adoption is gated by wallets, and the project writes the integrations for the first three wallets itself. So the deciding factor is **quality**: AspenLink has to be measurably more reliable than WalletConnect, observable, and nearly free for wallet teams to adopt. Everything below is designed to make that true and visible before asking.

First wallets: **Sage, the Chia reference wallet, and Chia Cloud Wallet**.

There is a second, earlier problem ([WalletConnect survey](../research/walletconnect-survey.md)). The wallets don't agree on *what* a dApp can ask for, whatever the transport:

- The reference wallet implements none of CHIP-0002.
- Sage and the reference wallet use different parameters, error codes and XCH encodings for the same methods.
- Neither emits events.
- Every surveyed dApp works around this differently.

So the rollout runs on two tracks that share one SDK:

| Track | What | Ships as |
|---|---|---|
| **Profile** | One method set, encoding, error model and event set for Chia dApps and wallets ([draft CHIP](../chips/chip-draft-wallet-connection-profile.md)) | A CHIP. The SDK's profile layer and adapters. Small PRs to Sage and the reference wallet |
| **Transport** | Nostr relays, direct paths, metrics | AspenLink protocol, nodes and SDK transports |

The profile track ships first. A dApp can adopt the AspenLink SDK with only its WalletConnect transport and get the profile layer's fixes right away. That gives the transport track real users and baseline metrics before its first gate.

## Answers for wallet teams

| Concern | Answer |
|---|---|
| "How much work?" | The project writes and submits the integration PR. One dependency; their existing CHIP-0002 handlers are reused. |
| "Do we have to change our methods?" | Little. The profile's extension methods are Sage's shapes, so Sage needs a short list of fixes (errors, events, `sessionProperties`, XCH as `null`). The reference wallet adds CHIP-0002 and the canonical methods alongside its existing ones and keeps every legacy name. |
| "Will it break things?" | No. The AspenLink SDK speaks WalletConnect internally, so a wallet that swaps its WalletConnect SDK for AspenLink's still pairs with every WalletConnect dapp, and upgraded dapps still work with old wallets. Either side upgrades in any order; no flag day. Shipped behind a feature flag at first. |
| "Is it stable?" | Public soak-test results, conformance suite in CI, months of production on Timberswap with a public status page. |
| "Is it secure?" | External review of the core crate; E2E encryption; threat model in the repo; they review the PR. Clear signing is a profile requirement. |
| "Who runs the servers?" | Nobody needs to. Works on public Nostr relays; the project runs public relays on xch.nyc; anyone can run more. No vendor lock-in. |
| "What do our users get?" | Fewer failed connections, sessions that survive sleep, "Open in wallet" one-click pairing, faster direct paths, and dApps that work the same with every wallet. |
| "Who maintains it?" | Versioned SDK, changelog, compatibility table, named maintainers, issue SLAs. The profile is a public CHIP, owned by the Chia community. |

## What dapp teams gain

Each surveyed dApp maintains its own wallet code. The SDK replaces it, and the project offers the port as a pull request.

| dApp | Gains from the SDK |
|---|---|
| Timberswap | Reference-wallet support for limit orders and swaps; write timeouts and lost-reply checks; testnet over WalletConnect; Sage handling moved into the shared adapter |
| warp.green | One connector for both wallets, with no wallet picker; exact amounts as decimal strings; the caller's fee and requested assets honoured on both wallet paths |
| TibetSwap | Wallet capabilities read from the session; asset IDs in place of wallet IDs; exact amounts as decimal strings |
| Chia Gaming | The method profile chosen from the session; a coin ledger that survives reloads; lost-reply checks for offer creation. Its transport code is the starting point for the SDK's, with credit |

## Stability gates (must pass before each stage)

| Gate | Criteria |
|---|---|
| G0 Profile SDK → other dapps | Profile conformance suite green against Sage, the reference wallet and the mock wallet; Timberswap on the SDK (WalletConnect transport only) in production for 2 weeks with offer and pairing success no worse than before |
| G1 Alpha → Beta | Conformance suite green on all bindings; fuzzing in CI; deterministic simulation (drops, duplicates, reordering, partitions, crashes, clock skew) green for 1,000,000 seeds; Timberswap + patched Sage working on testnet for 2 weeks |
| G2 Beta → Mainnet opt-in | 72 h soak test ≥ 99.9% delivery with injected relay outages; external security review done, findings fixed; 4 weeks on testnet with ≥ 2 wallets; both wallets pass the profile conformance suite natively |
| G3 Opt-in → Default | 8 weeks on mainnet; pairing success ≥ 95%, delivery ≥ 99.5%; no Sev-1 incidents for 4 weeks; better than WalletConnect on the same metrics (from Timberswap's side-by-side data) |

## Stages

### Stage 0: Quick wins (independent of AspenLink)
- Sage registers `wc:` and `sage-wc:` deep links so dapps can show "Open in Sage".
- Timberswap adds `window.chia` support and WalletConnect funnel telemetry to get a baseline failure rate.
- Draft CHIP shared in the Chia Discord `#chips` channel to check the idea is viable, before formal submission.
- Small Sage PRs toward the profile, each useful alone:
  - Proper error codes instead of 4001 for everything.
  - `accountChanged` and `chainChanged` events.
  - `sessionProperties`.
  - `chip0002_getAssetBalance` sums every coin.
  - XCH as `null` everywhere.
  - `transactionId` from `chia_send`.
- Report the survey's findings to each project upstream, where they aren't already tracked.

### Stage 1: Profile SDK (WalletConnect transport only)
- `profiles/chia` (`@aspenlink/chia`): method schemas, approval classes, the high-level `ChiaWallet` API (from Timberswap's `Wallet` interface), and adapters for Sage and the reference wallet.
- WalletConnect transport with Chia Gaming's and Timberswap's reliability rules: one queue, outcome-typed errors, retry only when the request never left, lost-reply checks, a persistent coin ledger, size-aware paging.
- Profile conformance suite and mock wallet in `conformance/`.
- Port Timberswap first. After G0, offer ports to warp.green, TibetSwap and Chia Gaming.
- Reference wallet PR: CHIP-0002 methods and canonical `chia_*` methods behind the existing WalletConnect integration.

### Stage 2: Alpha (internal)
- Protocol draft, sans-I/O core crate with its deterministic simulator (built first, so every later feature is tested under faults), Nostr transport, TS dapp SDK, Rust wallet SDK (with the profile's wallet side: namespace approval, parameter parsing, prompt limits, error encoding, events, request-ID store), node with dashboard.
- `relay.xch.nyc` (allowlist) deployed; Timberswap testnet build; Sage fork on testnet.

### Stage 3: Beta (testnet, wallets behind a flag)
- PRs to Sage, the Chia reference wallet and Chia Cloud Wallet adding AspenLink behind a setting ("Experimental: AspenLink").
- `public-us` and `public-eu.xch.nyc` live with a public status page.
- The dApps ported in Stage 1 try the Nostr transport on testnet; collect feedback.
- CHIP submitted to Chia-Network/chips as a Draft, with Sage and the reference wallet as implementations.
- Origin assurance v1: wallets show "claims to be <url>", and "verified by your browser" on the injected and localhost paths ([origin assurance](../technical/origin-assurance.md)).

### Stage 4: Mainnet opt-in
- Wallets ship AspenLink on by default for *receiving* (they accept `aspenlink://` links); dapps opt in.
- Timberswap uses AspenLink first, WalletConnect fallback second; publish side-by-side reliability numbers.
- CHIP moves to Review, then Final once both wallets pass the conformance suite.
- Optional `attestation` extension (domain-linked keys) if dApps ask for it.

### Stage 5: Default
- AspenLink is the recommended connection method in wallet and dapp docs.
- WalletConnect fallback stays until its share of sessions is under 2% for 60 days.
- Each wallet adapter is removed once that wallet declares profile version 1 and adapter-routed sessions fall under 2%.
- Recruit community relay operators; diversify the SDK's bootstrap list.

## Metrics added for the profile track

The dashboard and client telemetry also report:

- Sessions by wallet and profile version.
- Sessions that needed an adapter.
- Lost-reply checks run and how each resolved.
- Requests refused for size.
- Errors by code.

These show when the adapters can go, and give wallet teams concrete numbers.

## Community and dapp adoption

- **Docs first:** 15-minute "add AspenLink to your dapp" guide; 15-minute "run a relay" guide; generated method reference from the profile schemas.
- **Show the numbers:** public status pages and a monthly reliability report comparing AspenLink and WalletConnect for Timberswap.
- **Make it free and boring:** permissive license, no accounts, no API keys, public relays included.
- **Reference integrations:** Timberswap and one more dapp as examples; a minimal example dapp in this repo that runs against Sage, the reference wallet and the mock wallet.
- **Offer the port:** a PR to each surveyed dApp that moves it onto the SDK.
- **Channels:** Chia developer Discord, the CHIP process, wallet teams' channels.
