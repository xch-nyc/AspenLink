# Product specification

## Problem

Chia dapps connect to mobile and desktop wallets through WalletConnect. Its relays are run by one company and can't be self-hosted, and dapp operators get no metrics from them: when a connection or signing request fails, nobody can tell whether the relay, the network or the wallet was at fault. The wallets also disagree on methods, parameters and error codes, so each dapp writes its own code for each wallet ([survey](../research/walletconnect-survey.md)).

## Vision

A free, open protocol and toolkit that lets any dapp talk to any wallet reliably, that anyone can host for a few dollars a month, and that shows exactly what is happening. Chia first, then Ethereum and Base; chain-neutral by design.

## Users

| User | Needs | Success looks like |
|---|---|---|
| **Dapp end user** (e.g. a Timberswap trader) | Connect a wallet in one step; requests reach the wallet; no repeated QR scanning | Connects first try; signing prompts arrive in seconds; sessions survive days |
| **Dapp developer / operator** (e.g. the Timberswap team) | Drop-in SDK, own relay, see failures, control costs | One-line integration, dashboard shows health, nobody else runs up their bill |
| **Wallet developer** (Sage, Chia reference wallet, Chia Cloud Wallet) | One dependency that "just works", no server to run, clear spec | Integration in days; fewer support tickets about failed connections |
| **Relay operator** (community member, hosting provider) | Easy deploy, bounded cost, abuse controls | `docker run` plus a YAML file; predictable bill |

## Core user flows

### Connect (desktop browser + phone wallet)
1. User clicks "Connect wallet". Dialog shows: detected extension (if any), "Open in desktop wallet", QR code.
2. User scans the QR with their phone wallet.
3. Wallet shows the dapp's site, the chains and methods requested and the relays. User approves.
4. Dapp shows "Connected to Sage". Time from scan to connected: target under 3 seconds.

### Connect (same machine)
1. User clicks "Open in desktop wallet". Browser asks once to open the wallet.
2. Wallet comes to the front with the approval screen. User approves.
3. Session upgrades to the direct localhost path.

### Sign
1. Dapp requests a signature. Wallet receives it (push or open app), shows details, user approves.
2. Dapp receives the result. If the wallet was asleep, the request waits (up to its expiry) and is delivered when the wallet wakes.

### Resume
User returns days later; dapp and wallet resume the saved session with no QR.

### Disconnect
Either side disconnects; the other is notified.

## Requirements

### Must (v1)
- Pairing via QR and deep link; handshake with scope grants.
- Multi-relay sessions with fan-out, de-duplication, catch-up after sleep, relay failover, bootstrap fallback.
- NIP-44 end-to-end encryption; no content visible to relays.
- Chia profile (CHIP-0002 methods and extensions), with adapters for Sage and the Chia reference wallet.
- WalletConnect v2 transport in both SDKs, enabled when a Reown project ID is configured.
- Dapp SDK (TS) with a `window.chia`-compatible provider and a connect dialog.
- Wallet SDK (Rust core; TS, Swift, Kotlin bindings).
- AspenLink node with `allowlist` and `public` access modes, limits, NIP-11 version range.
- Metrics (Prometheus) and a built-in dashboard; public status page.
- Clear errors (e.g. "update your wallet", "request expired", "wallet rejected").
- Setup docs that state plainly what each access mode allows.

### Should (v1.x)
- Direct paths: injected provider, localhost, WebRTC.
- EVM profile (`eip155`: Ethereum, Base) with an EIP-1193 provider and a wagmi connector.
- Alerts (webhook) on delivery rate and latency.
- Flutter binding.
- Gift-wrap mode.

### Could (later)
- Profiles for other chains, contributed under the [Profile Standard](../standards/profile-standard.md).
- Push wake-ups for mobile wallets via wallet vendors' push services.
- Origin attestations ([origin assurance](../technical/origin-assurance.md)).
- Hosted relay-as-a-service with multi-tenant nodes.

### Won't
- Custody, key management or signing inside the SDK.
- A server-side WalletConnect bridge (breaks E2E encryption).

## Product metrics

| Metric | Target at 1.0 |
|---|---|
| Pairing success rate (QR shown → connected) | ≥ 95% of attempts where the user scans |
| Request delivery rate (non-expired requests answered or explicitly rejected) | ≥ 99.5% |
| Median time to receipt (wallet awake) | < 1 s |
| Sessions resumed without re-pairing | ≥ 90% within 7 days |
| Wallet integration time | ≤ 3 developer-days per wallet |
| Self-host setup time | ≤ 15 minutes |

## Non-goals for v1

Social login, account abstraction, payments for relays.
