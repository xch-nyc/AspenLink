# SDKs

## One source, every platform

The SDK core is one Rust crate, `aspenlink-core`, released under a single version number. Every binding is generated from it, so link parsing, encryption, retries, chunking and relay handling behave the same everywhere.

| Platform | Binding | Package | Typical users |
|---|---|---|---|
| Browsers, extensions, Electron, Node | wasm-bindgen | `@aspenlink/sdk` (npm) | Dapps, Chia reference wallet, Chia Cloud Wallet, extension wallets |
| iOS | UniFFI → Swift | `AspenLink` (Swift Package) | Native iOS wallets |
| Android | UniFFI → Kotlin | `io.aspenlink:sdk` (Maven) | Native Android wallets |
| Flutter | flutter_rust_bridge | `aspenlink` (pub.dev) | Flutter wallets |
| Rust, Tauri | the crate | `aspenlink` (crates.io) | Sage, native Rust wallets |

Nostr transport, NIP-44 and event handling reuse [rust-nostr](https://github.com/rust-nostr/nostr) crates, which already ship to these platforms the same way.

## Sans-I/O core

`aspenlink-core` holds all protocol state and does no I/O itself. It is a state machine. It takes in:

- received events;
- transport events (relay connected, relay closed, `OK`, `EOSE`);
- timer ticks;
- the results of storage writes;
- application commands (`request`, `respond`, `disconnect`).

It returns effects:

- publish this event to these relays;
- subscribe or unsubscribe;
- persist this snapshot;
- deliver this response or notification to the application;
- set this timer.

Each binding supplies the sockets, storage and clock, and owns no protocol state. This is the split Chia Gaming uses between a Rust delivery owner and a TypeScript carrier ([reliability.md](reliability.md), principle 14). It has three consequences:

- Behaviour is identical on every platform, because the same state machine runs everywhere.
- After each input the core runs to a fixed point. It then asks for one persistence write of the result, and releases outgoing events only after that write was attempted ("durable before visible").
- The whole core can run in a deterministic simulator (see [Testing](#testing)).

## Layers

```
aspenlink-core
├── link        parse / build aspenlink:// links, validation rules
├── crypto      session keys, NIP-44 v2, deflate, chunking
├── transport   relay pool (fan-out, dedupe, health scores, bootstrap list),
│               localhost client/server, WebRTC data channel
├── session     handshake, scopes and grants, outbox/inbox, seq and acks,
│               replay triggers, response cache, liveness, restore authority
│               and tombstones
└── telemetry   optional funnel events to a node's /events

profiles/<namespace>   one package per chain (chia, then eip155); built on
                       the core, never imported by it
```

## Profile layer

Chain knowledge lives in profile packages above the core ([chain-modules.md](chain-modules.md)): `@aspenlink/chia` and `@aspenlink/evm` on npm, `aspenlink-profile-<namespace>` in Rust. The Chia profile package holds:

| Part | Contents |
|---|---|
| Schemas and metadata | Every method's parameters, result and approval class, from the [draft CHIP](../chips/chip-draft-wallet-connection-profile.md) |
| High-level API | `ChiaWallet`: `createOffer`, `takeOffer`, `cancelOffer`, `listOffers`, `getBalances`, `coinSigner` and more. It exposes capabilities, not wallet names |
| Adapters | Sage and the Chia reference wallet, until each declares the profile ([walletconnect-compat.md](walletconnect-compat.md#wallets-that-predate-the-chia-profile)) |
| Wallet side | A grant that contains only implemented methods and, over WalletConnect, sets the profile's `sessionProperties`. Strict parameter parsing. Approval classes, a limit on pending prompts and expiry checks. Error encoding, events and the request-ID store |

## Dapp SDK (TypeScript)

```ts
import { AspenLink } from "@aspenlink/sdk";

const al = await AspenLink.init({
  app: { name: "Timberswap", url: "https://timberswap.com", icon: "https://timberswap.com/icon.png" },
  relays: ["wss://relay.xch.nyc", "wss://nos.lol", "wss://relay.primal.net"],
  scopes: {
    "chia:mainnet": {
      methods: ["chip0002_getAssetCoins", "chip0002_signCoinSpends", "chip0002_sendTransaction"],
      notifications: ["accountChanged", "chainChanged"],
    },
  },
  telemetry: "wss://relay.xch.nyc",          // optional
  walletConnectFallback: { projectId: "..." } // optional; no projectId = no fallback, friendly message instead
});

// Shows the connect dialog: detected extension, "Open in desktop wallet", QR for phone.
const session = await al.connect();

// Same shape as window.chia (CHIP-0002), plus the scope.
const coins = await session.request({ scope: "chia:mainnet", method: "chip0002_getAssetCoins", params: { type: null } });

session.on("accountChanged", handler);
session.on("transport", (t) => console.log(t)); // "relay" | "localhost" | "webrtc" | "injected" | "walletconnect"
```

`@aspenlink/chia` also exposes a `window.chia`-compatible provider, so existing CHIP-0002 code works unchanged.

Errors carry an outcome as well as a code. `outcome: "not_started"` means the request never left this device and is safe to send again. `"unknown"` means the request was sent and its result isn't known yet: the SDK keeps it in the outbox and resolves it later by `id` (with `al_getStatus`, or the profile's `chia_getRequestResult`). `"failed"` means the other side answered with an error. Applications should not resend a request with `outcome: "unknown"`. The SDK resolves it, and tells the application if a write may have happened without a result (orphan risk).

In a browser, one tab owns each session (Web Locks API). Other tabs of the same dapp send their requests through the owner over `BroadcastChannel`, and take over if the owner closes. The EVM profile exposes an EIP-1193 provider announced via EIP-6963 ([profiles/evm.md](profiles/evm.md)).

The connect dialog is a small, themeable web component (`<aspenlink-modal>`); dapps can build their own UI from the same API.

## Wallet SDK

```rust
use aspenlink::{Wallet, Link, Request, Decision, Reason};

let wallet = Wallet::builder()
    .name("Sage").version(env!("CARGO_PKG_VERSION"))
    .preferred_relays(["wss://relay.sagewallet.net"])
    .storage(my_session_store)
    .build()?;

// From a QR scan, paste, or deep link: aspenlink://, wc: with al=, or plain wc: (WalletConnect fallback).
let link = Link::parse(uri)?;            // validates relays, expiry, version
let proposal = wallet.inspect(&link).await?;   // reads the proposal: name, url, relays, scopes for the approval UI
let session = wallet.approve(proposal, accounts).await?;   // grant = proposed scopes ∩ registered handlers

// Requests from all sessions, de-duplicated, with receipts sent automatically.
while let Some(req) = wallet.next_request().await {
    match req.method() {
        "chip0002_signCoinSpends" => {
            let decision = ui.ask_user(&req).await;          // wallet's own approval UI
            req.respond(match decision {
                Decision::Approve => Ok(sign(req.params())?),
                Decision::Reject  => Err(Reason::UserRejected.into()),
            }).await?;
        }
        _ => req.respond(Err(Reason::UnsupportedMethod.into())).await?,
    }
}
```

The wallet SDK never touches keys or signs anything itself; it delivers requests and returns the wallet's answers. The profile maps each reason to the chain's native error code ([protocol §12](protocol.md#12-errors)).

## WalletConnect transport

Both SDKs carry WalletConnect v2 as a built-in transport ([walletconnect-compat.md](walletconnect-compat.md)). It follows reliability rules taken from Chia Gaming and Timberswap:

- One request outstanding per session. Overlapping WalletConnect requests can be garbled or lost, so this is a correctness rule. Writes go ahead of queued reads, and requests start at least 50 ms apart.
- Before a request starts, the transport checks that the session, chain, account and connection epoch still match, and waits (bounded) for the WalletConnect relay to connect.
- Requests that are safe to repeat time out after 30 s. The WalletConnect relay connection is then replaced, with its own 30 s bound, and late results from the old connection are fenced. Writes are never timed out while the user may still be approving them. They are resolved by `id` instead.
- Automatic retry only when the request provably never left (for example, "failed to publish payload").
- A lost reply to a write is followed by a check of what happened (offer listing, coin lookup), using `chia_getRequestResult` where the wallet supports it.
- The dapp's coin reservation ledger is persisted and survives reloads.
- Only the session the user explicitly accepted may be restored. A disconnect durably blocks restoration first. A late approval for a cancelled pairing is disconnected, never installed.
- Messages are kept under 60 kB, with coin and offer lists paged.
- Storage is under the app's own prefix, the client is created lazily in the browser, and disconnecting removes only this transport's keys.

## Testing

- **Deterministic simulation.** The sans-I/O core runs against simulated relays, a simulated clock and simulated storage. A seeded fault injector drops, duplicates, reorders and delays events, partitions relays, crashes and restarts either side at any step, fails storage writes and skews clocks. Every run checks these invariants:
  - every request is answered exactly once or ends with a typed error;
  - no write is processed twice;
  - no session ends from silence;
  - every outbox entry is eventually acknowledged or expires.

  A failing seed replays exactly.
- **Conformance suite.** Test vectors plus a reference relay in Docker, run by every binding and any independent implementation.
- **Profile conformance.** The Chia profile suite runs against Sage, the reference wallet and the SDK's mock wallet ([draft CHIP](../chips/chip-draft-wallet-connection-profile.md)).
- **Soak test.** See the quality bar below.

## Versioning and releases

- **SemVer** for SDK packages; all bindings release together with the same version.
- **Protocol version** (`v`) is separate and changes only on breaking wire changes. An SDK supports a range of protocol versions.
- Each minor SDK version pins its **bootstrap relay list**; changing it is a minor release.
- Changelog and migration notes per release; a compatibility table (SDK version → protocol versions) in the README.
- A **conformance suite** (test vectors + a reference relay in Docker) that every binding and any independent implementation runs in CI.

## Quality bar for "stable"

AspenLink is offered to wallets only once these hold (see [../business/rollout-and-adoption.md](../business/rollout-and-adoption.md)):

- Conformance suite passes on all bindings.
- Deterministic simulation: 1,000,000 seeded runs per release with no invariant violations.
- Soak test: 1,000 simulated sessions over 72 hours across 3 relays with random relay outages and wallet sleeps; ≥ 99.9% of non-expired requests answered.
- Fuzzing of link parsing, decryption and chunk reassembly.
- External security review of the core crate.
