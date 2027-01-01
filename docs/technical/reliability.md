# Reliability principles

Chia Gaming's player app had to keep real-money sessions alive across WalletConnect, a relay hub and a peer, through reloads, sleeping laptops and lost replies. What it learned is written down in its `CONNECTIVITY.md`, `PEER_PROTOCOL.md`, `FRONTEND_ARCHITECTURE.md` and `OVERVIEW.md`, and in code (`front-end/src/lib/wallet/`, `src/peer_session/`). This page distils the lessons into principles and says where each one applies in AspenLink. They are design rules for the [protocol](protocol.md), the [SDKs](sdk.md) and the [transports](transports.md).

## Principles

| # | Principle | What Chia Gaming does | Where it applies here |
|---|---|---|---|
| 1 | **A session is an obligation, not a connection.** Losing a carrier never ends or replaces a session. | Session state lives in one owner. Hub, peer and wallet connections come and go, and a replacement carrier keeps the same owner and counters. | Sessions survive relay loss, relay-set changes, direct-path changes and app reloads. Only `al_disconnect`, expiry or a new pairing ends one ([protocol §9.6](protocol.md#96-liveness)). |
| 2 | **Durable before visible.** Persist an outgoing message before sending it, and persist what was received before acknowledging it. | The peer layer stores each frame and its number before sending, and stores the advanced receive counter before acking. A storage failure degrades with a warning but doesn't stop play. | Both SDKs keep a durable outbox and inbox. `K_ACK` means "durably recorded" ([§6](protocol.md#6-requests-and-responses)). |
| 3 | **Every message is acknowledged, in both directions.** Keep it until it is acknowledged. | Cumulative acks for every data frame. The sender keeps a replay log until acked. | Responses and notifications are acked too, not only requests. Per-sender `seq` numbers expose gaps. |
| 4 | **A duplicate gets the original answer again.** | A duplicate frame is re-acknowledged, never delivered twice and never ignored. | A wallet that sees a request it already answered re-sends the stored response. Without this, a lost response leaves the dApp waiting until expiry. |
| 5 | **Replay on events, not timer storms.** | Unacknowledged frames are replayed after re-registration or a "peer available" hint, at most once a second. Duplicates and keepalives don't trigger replay. | Re-publish after a relay reconnects, the relay set changes, catch-up finds a gap, or the app wakes. Only a slow safety timer otherwise ([§9.2](protocol.md#92-publishing-and-replay)). |
| 6 | **Tag everything with an epoch.** Drop late results from a replaced connection. | A random session ID is on every frame. Each WalletConnect request carries the connection epoch, which is checked before start and after completion. A relay replacement fences queued work. | Session keys scope events. The SDK numbers its transport generations, and late results from a replaced direct path or relay set are dropped. `al_switchRelays` carries a version number ([§9.4](protocol.md#94-relay-set-changes)). |
| 7 | **Outcomes are typed: not started, unknown, failed.** Retry only what provably never left, or what is safe to repeat. | `RequestNotStarted`, transport (outcome unknown) and response errors. Only read and idempotent methods get a timeout and retry. | SDK error model. Retries use the same event (same `id`), so they are always safe at the protocol level. Profile request IDs make retries safe at the wallet level too. |
| 8 | **Give the slow, human part an ID first.** | The Cloud Wallet returns a signature-request ID at once, and the app polls it. A reservation is recorded with that ID before the wallet acts. | `K_ACK` arrives before the approval prompt. `al_getStatus` answers "where is request X?" after a reload or a lost response ([§6](protocol.md#6-requests-and-responses)). |
| 9 | **External effects are owned, scoped and reconciled.** | Every wallet reservation is recorded with its exact provider/account/session owner before the wallet is called. After a restart it is reconciled, cancelled or kept. "Pre-ID response lost" is a typed orphan risk. | The dApp SDK's outbox records each write request (and its profile `requestId`) before sending. After a restart it asks `al_getStatus` or `chia_getRequestResult`, and surfaces orphan risk rather than hiding it. |
| 10 | **Silence degrades; only explicit signals kill.** | 30 s of silence turns a peer "yellow"; inbound traffic restores it. Only an explicit go-on-chain or FOAD marks it dead. | Liveness states: connected, degraded, wallet not responding, ended. Silence never ends a session ([§9.6](protocol.md#96-liveness)). |
| 11 | **Hints from intermediaries are advisory.** | Hub `delivery_failure` and `peer_unavailable` are untrusted routing facts. | A relay's `OK true` means stored, not delivered. Delivery is proven only by an end-to-end `K_ACK`. Relay metrics are diagnostics, never protocol truth. |
| 12 | **Identity changes are definitive.** Never silently rebind. | A new session ID from the same peer means the old session is gone. A changed routing ID can't be rebound without authentication. | A session's two keys are fixed at the handshake. Events from any other key are ignored. A wallet with a new key makes a new session. Account and chain changes are announced as events. |
| 13 | **Bind the network at the door.** | A proposal for the wrong network is rejected before the consent prompt. The network toggle is locked while a session is bound to a genesis challenge. | Wallets reject links for chains they can't serve before showing approval. The Chia profile carries the genesis challenge. |
| 14 | **One owner per piece of state, one scheduler, crash transactionality.** | One Rust owner per session handles numbering, acks, replay and the channel. The host only reports events and performs I/O. A checkpoint is taken after each stimulus has been fully processed. | `aspenlink-core` is a sans-I/O state machine. Bindings supply sockets, storage and timers, and own no protocol state ([sdk.md](sdk.md#sans-io-core)). |
| 15 | **Restoration needs explicit authority.** A disconnect is recorded before anything else changes. | Only the explicitly accepted WalletConnect topic may restore. Disconnect durably blocks restore first, and late approvals are removed rather than installed. | Both SDKs store a restore-authority record per session. `al_disconnect` writes a tombstone first. A late `connect` reply after cancellation gets `al_disconnect` back. |
| 16 | **Capabilities are proven per epoch.** | A capability probed on the reference wallet (batched coin queries) is scoped to session, account, chain and relay epoch, and re-proven after replacement. | Direct-path support, granted methods and adapter quirks are re-checked after a reconnect, an account change or a transport change. |
| 17 | **Serialize where the carrier demands it, and prioritize writes.** | WalletConnect can garble overlapping requests, so serialization is a correctness rule. There are separate mutation and read lanes, mutations first, and reads are abandoned on disconnect. | The WalletConnect transport keeps one request outstanding. The wallet SDK shows one approval prompt at a time per session, while reads run concurrently. |
| 18 | **Every wait is bounded, and so is every recovery.** | 30 s read timeout leads to a relay replacement. Replacement has its own 30 s deadline, and if it fails the wallet is shown as unavailable, not crashed. | Relay connect and subscribe watchdogs, transport restart with fencing, and a bounded bootstrap fallback ([§9.5](protocol.md#95-bounded-waits-and-recovery)). |
| 19 | **Local resource limits are policy, not protocol.** Reliable and lossy traffic are kept apart. | Max reorder gap, queued messages, bytes and body size. Ephemeral frames are rate-limited, unnumbered, never saved and can't affect state. | Receive limits per session: pending prompts, incomplete chunk groups, seen IDs, bytes ([§9.7](protocol.md#97-local-receive-policy)). |
| 20 | **Unknown is ignored, malformed is a violation.** | Unknown frame tags are ignored, which allows new frame types without a version bump. Malformed or oversized frames are protocol violations with a defined escalation. | Unknown fields and notification types are ignored. Malformed content is dropped and doesn't count as activity. Repeated violations end the session with an error. |
| 21 | **Concurrency across tabs needs one owner.** | Storage authority: another tab taking over fences the old owner. | One browser tab owns a dApp session (Web Locks). Other tabs reach it through `BroadcastChannel`. |
| 22 | **Test the failure modes deterministically.** | A simulator, a fake blockchain, real-WASM tests and scripted end-to-end automation. | Deterministic simulation of the sans-I/O core with injected drops, duplicates, reordering, delays, partitions, crashes and clock skew, run in CI ([sdk.md](sdk.md#testing)). |

## Session state model

Like Chia Gaming's connectivity model, these axes are independent, and the rules say exactly how a change on one affects the others.

| Axis | States | Notes |
|---|---|---|
| Session | `pairing`, `active`, `ended` | The obligation. Ended only by `al_disconnect`, expiry, a handshake failure, or repeated protocol violations |
| Relay set | `healthy`, `degraded` (some relays failing), `down` (none reachable) | Never ends a session. `down` for 60 s triggers bootstrap relays |
| Direct path | `none`, `trying`, `up` | Advisory. Requests fall back to relays without user action |
| Peer liveness | `connected`, `degraded`, `not responding` | `degraded`: no traffic for 30 s with work pending. `not responding`: a request has no `K_ACK` after 60 s. Both clear on any valid inbound event |
| Wallet account and chain | the session's, or `changed` | A change is announced by event. The profile says whether the session follows the change or answers 4033/4034 |

Cascades:

- Relay set `down` → peer liveness `degraded`. The session stays `active`.
- Direct path drops → unacknowledged messages are re-sent over relays, with the same ids. Nothing else changes.
- The wallet's account or chain changes → an event is sent. No transport change happens.
- `al_disconnect` from either side, or expiry → session `ended`. A tombstone is written, then the subscriptions close.

No transport state ever moves a session to `ended`.

## Durable state per side

| Side | Persisted | Not persisted |
|---|---|---|
| dApp SDK | Session keys, relay set and its version, `last_seen`, the next `seq`, the outbox (signed events not yet acknowledged), pending requests with their profile `requestId`, restore authority, tombstones | Reassembly buffers, relay health scores, direct-path state |
| Wallet SDK | Session keys, relay set and its version, `last_seen`, the next `seq`, the inbox (requests acknowledged but not yet answered), the response cache (until request expiry plus 10 minutes, and 24 hours for profile request IDs), restore authority, tombstones | Reassembly buffers, prompts in progress (re-created from the inbox) |

Storage failures degrade with one warning per episode and never stop a live session. A lost storage authority (another tab or process took over) fences the old owner, which stops sending.
