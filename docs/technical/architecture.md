# Architecture

AspenLink has four parts. Only the SDKs are required; relays are interchangeable.

```
 ┌──────────────┐   window.chia-style API   ┌──────────────────────┐
 │  Dapp code   │ ────────────────────────► │  Dapp SDK (TS/WASM)  │
 └──────────────┘                           └──────────┬───────────┘
                                                       │ encrypted Nostr events (NIP-44)
                       ┌───────────────────────────────┼───────────────────────────────┐
                       ▼                               ▼                               ▼
             ┌───────────────────┐         ┌───────────────────┐           ┌───────────────────┐
             │ AspenLink         │         │ AspenLink         │           │ Public Nostr      │
             │ node (allowlist)  │         │ node (public)     │           │ relays (backup)   │
             │ relay.xch.nyc     │         │ public-us.xch.nyc │           │ nos.lol, ...      │
             └─────────┬─────────┘         └─────────┬─────────┘           └─────────┬─────────┘
                       └───────────────────────────────┼───────────────────────────────┘
                                                       ▼
                                            ┌──────────────────────┐   CHIP-0002 handlers   ┌─────────────┐
                                            │ Wallet SDK (Rust +   │ ─────────────────────► │ Wallet code │
                                            │ bindings)            │                        └─────────────┘
                                            └──────────────────────┘

 Direct paths, tried automatically after pairing:  window.chia (same browser) → localhost (same machine) → WebRTC (cross-device)
```

## Components

| Component | What it is | Doc |
|---|---|---|
| Protocol | Pairing link, event kinds, handshake, delivery rules | [protocol.md](protocol.md) |
| Chain modules | Core/profile/adapter/facade split, scopes, how chains are added | [chain-modules.md](chain-modules.md) |
| Chain profiles | Per-chain methods, events, errors (Chia first) | [profiles/](profiles/) |
| AspenLink node | A Nostr relay (khatru-based) with an access policy, limits, metrics and a dashboard | [relay-node.md](relay-node.md) |
| SDKs | One Rust core; bindings for web, iOS, Android, Flutter, Rust | [sdk.md](sdk.md) |
| Direct transports | Injected provider, localhost bridge, WebRTC, deep links | [transports.md](transports.md) |
| WalletConnect fallback | WalletConnect v2 built into both SDKs, so either side upgrades independently | [walletconnect-compat.md](walletconnect-compat.md) |
| Security model | Threats and mitigations | [security.md](security.md) |

## Design principles

1. **Relays are dumb and replaceable.** An AspenLink node is an ordinary Nostr relay plus configuration. Any Nostr relay can carry the traffic. No node is special; nodes never talk to each other.
2. **No single point of failure.** Every message goes to every relay in the session's set. The SDK works with zero AspenLink nodes (public relays only), and with zero public relays (own nodes only).
3. **End-to-end encrypted.** Relays see metadata, never content.
4. **Sleeping wallets catch up.** Messages are stored until they expire; wallets re-subscribe on wake.
5. **Fastest path wins, relay always works.** The SDK upgrades to direct connections when it can and falls back silently.
6. **One SDK source.** Every platform binding is generated from one versioned Rust core, so behaviour is identical everywhere.
7. **Chain-neutral core, chain-specific profiles.** Chia is the first profile; nothing in the core assumes Chia.
8. **Observable.** Nodes and SDKs report what happened, so failures can be attributed to relay, network or wallet.
9. **A session is an obligation, not a connection.** Durable before visible, acknowledged both ways, replayed on events, and never ended by silence ([reliability.md](reliability.md)).

## Why Nostr

AspenLink is an application protocol over Nostr. It makes no changes to Nostr itself.

| Nostr gives | AspenLink uses it for |
|---|---|
| Signed events over interchangeable relays (NIP-01) | Multi-relay fan-out with no special node. Any Nostr relay can carry the traffic |
| NIP-44 v2 encryption | End-to-end encrypted requests and responses |
| `e` tags linking a response to its request | Delivery and latency metrics on a relay, without decrypting anything |
| Off-the-shelf relay software (khatru, strfry) | Cheap self-hosting |
| Mature libraries (nostr-tools in TypeScript, rust-nostr in Rust) | The SDK's relay and event handling |
| NIP-46 and NIP-47 | Pairing and capability-discovery patterns |

What Nostr doesn't give, AspenLink supplies:

- Its own SDK, connect dialog and specification.
- Compression and chunking, because NIP-44 limits a plaintext to 64 KB ([protocol.md](protocol.md) section 8).
- Stored event kinds with a required NIP-40 expiry, in place of the ephemeral kinds NIP-46 and NIP-47 use, so a sleeping wallet catches up.

## End-to-end flow (wallet's view)

1. **Scan or click** the `aspenlink://` link. It carries the dapp's session key, a one-time secret, a relay list and the chains wanted.
2. **Validate** the link (expiry, `wss://` relays only, at most 6, version supported, chains it can serve).
3. **Connect** to every listed relay, plus the wallet's preferred relays, and read the dapp's encrypted proposal: its name and URL, and the scopes (chains, methods, notifications) it wants.
4. **Approve** on one screen: the user sees the dapp's site, the requested chains and methods, and the relay hosts.
5. **Reply** with a `connect` response: echoed secret, granted scopes and accounts, the merged relay set, and optional direct-path details.
6. **Listen** on every relay for requests addressed to the wallet's session key. De-duplicate by id. Persist the request, send a receipt, then persist and send the result after the user approves. Answer a duplicate with the cached result.
7. **Sleep and wake**: on reconnect, ask each relay for everything since the last seen time minus a margin; skip expired requests.
8. **Upgrade**: if the dapp is on the same machine (localhost) or reachable via WebRTC, move traffic there; fall back to relays on any failure.

## Failure handling

| Failure | Behaviour |
|---|---|
| One relay down | Nothing visible; other relays carry traffic. SDK marks it unhealthy and keeps retrying in the background. |
| Several relays down | Either side sends `al_switchRelays` with healthy replacements while one shared relay still works. |
| All session relays down | Both SDKs add the built-in bootstrap relays after 60 s and meet there. |
| Wallet asleep | Requests wait on relays until expiry; the wallet catches up on wake. |
| Direct path drops | Unacknowledged requests, responses and notifications are re-sent over relays as the same events. |
| A response is lost | The requester re-publishes its request. The other side recognizes the duplicate and re-sends the cached response. |
| App reloads or crashes mid-request | The outbox is restored and re-published unchanged. Pending results are resolved by `id` with `al_getStatus`. A possible write with no known result is reported as orphan risk, never hidden. |
| Silence from the other side | Liveness shows "degraded" or "not responding". The session is never ended for silence. |
| Two tabs of the same dapp | One tab owns the session. The others go through it. |
| Phone clock is wrong | Expiry checks allow 10 minutes of future timestamps and 2 minutes of grace. |
| Message too big | Compressed, then chunked (protocol section 8). |
| Old wallet SDK | Node rejects with a clear "update your wallet" error; dapp SDK shows it. |

## Reference deployment (Timberswap)

| Node | Access | Host |
|---|---|---|
| `relay.xch.nyc` | allowlist: Timberswap only | Fly.io, US East |
| `public-us.xch.nyc` | public | Fly.io, US East |
| `public-eu.xch.nyc` | public | Fly.io EU, or a second provider |

Plus 2 or 3 public Nostr relays in Timberswap's pairing links as backups. See [../business/hosting-and-costs.md](../business/hosting-and-costs.md).
