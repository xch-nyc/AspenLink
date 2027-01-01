# AspenLink Protocol, version 1 (draft)

Status: **Draft**. Kind numbers and some field names are placeholders until the spec is frozen and the kinds are registered.

AspenLink is an application protocol that connects a **dapp** (usually a web page) to a **wallet** (desktop, mobile, extension) so the dapp can ask the wallet to read data and sign things. It runs over [Nostr](https://github.com/nostr-protocol/nips): messages are Nostr events, encrypted end to end with NIP-44, and carried by any number of ordinary Nostr relays.

The protocol is chain-neutral. What a session can do on a given chain is defined by a **profile** (see [profiles/](profiles/)). The first profile is Chia ([profiles/chia.md](profiles/chia.md)), which maps onto CHIP-0002.

The key words MUST, SHOULD and MAY are used as in RFC 2119.

---

## 1. Terms

| Term | Meaning |
|---|---|
| Dapp | The application asking for wallet actions. Usually a browser page using the dapp SDK. |
| Wallet | The application holding keys and approving requests. Uses the wallet SDK. |
| Session key | A fresh secp256k1 keypair made by each side for one session. Never derived from chain keys or a Nostr identity. |
| Relay | Any Nostr relay. An *AspenLink node* is a relay run with AspenLink's policy configuration (see [relay-node.md](relay-node.md)). |
| Relay set | The relays a session uses. Both sides publish to and subscribe on every relay in the set. |
| Profile | The method, event and error definitions for one CAIP-2 namespace (chain family). See [chain-modules.md](chain-modules.md). |
| Scope | A chain, or a namespace with a list of chains, together with the methods and notifications granted on it (CAIP-25 / CAIP-217). |
| Proposal | The dapp's encrypted request for scopes, read by the wallet before its approval screen (§3.2). |

## 2. Nostr building blocks used

| NIP | Used for |
|---|---|
| NIP-01 | Event format, signatures, `EVENT` / `REQ` / `CLOSE` / `OK` / `EOSE` messages |
| NIP-11 | Relay information document (limits, auth, AspenLink version range) |
| NIP-13 | Proof of work, only when a relay requires it |
| NIP-40 | `expiration` tag |
| NIP-42 | Optional relay authentication |
| NIP-44 v2 | Payload encryption |
| NIP-59 | Optional gift-wrap encoding (section 10) |

Patterns are borrowed from NIP-46 (Nostr Remote Signing) and NIP-47 (Nostr Wallet Connect), but this protocol is not wire-compatible with either. The main difference from NIP-47: requests and responses use **regular (stored) kinds** with an expiry, not ephemeral kinds, so a wallet that is asleep can catch up.

## 3. Pairing

Pairing has two parts. The **link** is shown as a QR code or "Open in wallet" button and carries only what the wallet needs to reach the dApp. The **proposal** says what the dApp wants. It is published to the relays as an encrypted event, and the wallet reads it before showing its single approval screen. This keeps QR codes small however many chains and methods a dApp asks for. WalletConnect v2 works the same way: its `wc:` URI carries a topic, a key and a relay, and the session proposal is fetched from the relay.

### 3.1 Link

The dApp creates a session key and a one-time secret, publishes the proposal (§3.2), then shows the link.

```
aspenlink://<dapp-session-pubkey-hex>
  ?v=1
  &minv=1
  &relay=wss%3A%2F%2Frelay.xch.nyc
  &relay=wss%3A%2F%2Fnos.lol
  &secret=<32-byte random hex>
  &chain=chia%3Amainnet
  &chain=eip155%3A8453
  &exp=<unix seconds>
```

| Parameter | Required | Meaning |
|---|---|---|
| path | yes | Dapp session public key, 64 hex chars |
| `v` | yes | Protocol version the dapp speaks |
| `minv` | no | Minimum protocol version the dapp accepts (default = `v`) |
| `relay` | yes, 1 to 6 | Relay URLs, `wss://` only, in preference order |
| `secret` | yes | 32 random bytes, hex. Single use. Also the key to the proposal (§3.2) |
| `chain` | yes, 1 or more | CAIP-2 chain ids the proposal asks for, e.g. `chia:mainnet`, `eip155:8453`. Lets a wallet refuse before connecting |
| `exp` | yes | Link expiry; wallets MUST refuse expired links. SHOULD be 5 to 15 minutes ahead |

Wallets MUST reject a link whose relays are not `wss://`, resolve to loopback or private addresses, or number more than 6. A wallet that can serve none of the link's chains MUST say so without connecting. Unknown parameters are ignored.

A WalletConnect fallback link MAY carry this link inside a `al=` parameter of a `wc:` URI (see [walletconnect-compat.md](walletconnect-compat.md)).

### 3.2 Proposal

The proposal is a `K_PROP` event, signed by the dapp session key and encrypted with NIP-44 v2 to a **pairing key**: a secp256k1 key derived from the link secret with HKDF-SHA256 (salt `"aspenlink-pairing-v1"`, no info). Only someone holding the link can derive the pairing key and read the proposal. The event is p-tagged to the pairing public key and expires at the link's `exp`.

```json
{
  "app": {"name": "warp.green", "url": "https://warp.green", "icon": "https://warp.green/icon.png"},
  "scopes": {
    "chia:mainnet": {
      "methods": ["chip0002_getAssetCoins", "chip0002_signCoinSpends", "chia_createOffer"],
      "notifications": ["accountChanged", "chainChanged"]
    },
    "eip155": {
      "chains": ["eip155:1", "eip155:8453"],
      "methods": ["eth_sendTransaction", "personal_sign", "eth_signTypedData_v4", "wallet_sendCalls"],
      "notifications": ["accountsChanged", "chainChanged"]
    }
  },
  "properties": {}
}
```

- `scopes` follows CAIP-25 / CAIP-217. A key is a CAIP-2 chain id, or a namespace with a `chains` list. Methods and notifications come from each namespace's profile ([chain-modules.md](chain-modules.md)).
- Every scope is optional. There are no required scopes: the wallet grants what it can and the dapp adapts.
- The chains in `scopes` MUST match the link's `chain` list. A wallet MUST reject a proposal that doesn't match.

The wallet:

1. Validates the link, connects to its relays, and subscribes for `K_PROP` from the dapp key p-tagged to the pairing key.
2. Waits up to 15 s for the proposal. If none arrives, it tells the user the dapp couldn't be reached. It MUST NOT show an approval screen without a proposal.
3. Shows **one** approval screen: the dapp's `url` and `name`, the requested scopes and methods, and the relay hosts. It MUST NOT present `url` as verified unless the transport established it (see [origin-assurance.md](origin-assurance.md)).

The dapp re-publishes the proposal under the normal retry rules (§9.2) until the link expires or a handshake completes.

## 4. Event kinds

Kind numbers are placeholders (`K_*`). Before v1 is frozen, pick unused numbers in the **regular** range (1000 to 9999), check them against the NIP kind registry, and register them with a short NIP.

| Kind | Name | From | Content (NIP-44 v2 ciphertext of JSON) | Required tags |
|---|---|---|---|---|
| `K_PROP` | Proposal | dapp | Proposal JSON (§3.2), encrypted to the pairing key | `p`, `expiration`, `v` |
| `K_INFO` | Wallet info (optional, replaceable) | wallet identity key | Public JSON: name, profiles, features, transports ([Profile Standard §7](../standards/profile-standard.md#7-discovery)) | none |
| `K_REQ` | Request | dapp or wallet | `{"id","scope","method","params"}` | `p`, `expiration`, `v` |
| `K_RES` | Response | the other side | `{"id","result"}` or `{"id","error"}` | `p`, `e`, `expiration`, `v` |
| `K_EVT` | Notification | either | `{"scope","event","data"}` | `p`, `expiration`, `v` |
| `K_ACK` | Receipt | receiver of a request, response or notification | `{"ack","ids"}` | `p`, `e`, `expiration`, `v` |

Tags:

- `["p", <recipient session pubkey>]`: addressee. Relays and SDKs filter on it.
- `["e", <request event id>]`: on responses and receipts, the event being answered.
- `["expiration", <unix seconds>]`: NIP-40. Required on every event.
- `["v", "1", "<sdk name>/<sdk version>"]`: protocol version, and the SDK build for metrics.
- `["encryption", "nip44_v2"]`: optional; nip44_v2 is the only scheme in v1.
- `["compression", "deflate"]`: present when the plaintext was deflate-compressed before encryption.
- `["chunk", <group id>, <index>, <total>]`: present on chunked messages (section 8).

Content JSON:

```json
{"id": "b6e1...", "scope": "chia:mainnet", "method": "chip0002_signCoinSpends", "params": {"coinSpends": [...], "partialSign": false}}
{"id": "b6e1...", "result": {"signature": "0x..."}}
{"id": "b6e1...", "error": {"code": 4002, "message": "User rejected the request", "data": {"al": "user_rejected"}}}
{"scope": "chia:mainnet", "event": "accountChanged", "data": {...}}
```

`id` is a random 16-byte hex string chosen by the requester, unique per session.

`scope` is a CAIP-2 chain id that the session granted. A request MUST name a granted chain, and its method MUST be granted on that chain's scope; otherwise the receiver answers with reason `unauthorized`. As in CAIP-27, the same method name can therefore mean different things on different chains without colliding. `al_*` methods and the core `disconnect` and `sessionChanged` notifications carry no `scope`.

Every `K_REQ`, `K_RES` and `K_EVT` content also carries `"seq"`: a per-sender integer that starts at 1 after the handshake and goes up by one for each of these messages the sender creates. Re-publishing a message reuses its event, and therefore its `seq`. `K_ACK` content is `{"ack": <highest seq received with no gaps>, "ids": [<event ids acknowledged>]}`. Its `e` tag names the newest event it acknowledges. See [section 9](#9-delivery-and-reliability-rules) and [reliability.md](reliability.md).

## 5. Handshake

1. The dapp subscribes on its relays for `K_RES`, `K_EVT` and `K_ACK` events p-tagged to its session key.
2. The wallet reads the link and the proposal as in §3 and shows the approval screen.
3. On approval, the wallet makes its session key and publishes a `K_RES` to the dapp key answering the virtual request id `"connect"`:

```json
{
  "id": "connect",
  "result": {
    "secret": "<echo of the link secret>",
    "v": 1,
    "wallet": {"name": "Sage", "version": "0.14.0", "icon": "https://..."},
    "scopes": {
      "chia:mainnet": {
        "methods": ["chip0002_getAssetCoins", "chip0002_signCoinSpends", "chia_createOffer"],
        "notifications": ["accountChanged", "chainChanged"],
        "accounts": ["chia:mainnet:1234567890"],
        "capabilities": {"features": {"chia:chip0002": 1, "chia:offers": 1}, "genesis": "ccd5bb71183532bff220ba46c268991a…"}
      }
    },
    "profiles": {"chia": 1},
    "relays": ["wss://relay.xch.nyc", "wss://nos.lol", "wss://relay.sagewallet.net"],
    "direct": {"localhost": {"port": 52811, "token": "<one-time hex>"}},
    "expires": 1767225600
  }
}
```

4. The dapp checks `secret`, accepts **only the first** valid reply, stores the wallet key, and treats `relays` as the session's relay set (capped at 6, dapp's relays first).
5. A wrong or reused secret, or a second reply, is ignored. The wallet treats no request from the dapp until the handshake completes.

The shapes of `scopes`, features and capabilities are defined by the [Profile Standard](../standards/profile-standard.md#3-scopes). `scopes` MAY grant fewer scopes, chains, methods or notifications than were proposed, and MAY be empty for a scope the wallet can't serve, which is simply left out. A wallet MUST NOT grant a method it doesn't implement; the wallet SDK computes the grant from the handlers the wallet registered. `accounts` are CAIP-10. `capabilities` are defined by each profile. `profiles` gives the profile version per namespace. `direct` is optional (see [transports.md](transports.md)).

6. The two session keys are fixed from here on. Events signed by any other key are ignored, and a wallet that changes its key starts a new session. If a valid `connect` reply arrives after the dapp cancelled that pairing, or after it accepted a different reply, the dapp sends `al_disconnect` to that wallet key instead of ignoring it, so the wallet doesn't keep a session the user never meant to have.
7. Both sides durably record that they accepted the session (restore authority) before treating it as active. They do this again for a `al_disconnect` (as a tombstone) before closing subscriptions. Only a session with restore authority and no tombstone is restored after a restart.
8. The grant can change later (account switch, chain added): the wallet sends the `sessionChanged` notification with the new `scopes`, and `al_getSession` returns the current grant.

## 6. Requests and responses

- The requester **persists** the signed `K_REQ` in its outbox, then publishes it to **every** relay in the relay set.
- The receiver de-duplicates by event id and by `id`. For a new request, it **persists** the request in its inbox, then publishes `K_ACK`. `K_ACK` means "durably recorded", not "approved". Approval prompts can take minutes; the ack tells the requester the request arrived, and lets the requester's SDK stop re-publishing it.
- When the request is done, the receiver persists the response in its response cache, then publishes `K_RES`. The requester persists the response, delivers it once, and acknowledges it with `K_ACK`. The receiver keeps re-publishing an unacknowledged `K_RES` under the same rules as requests ([§9.2](#92-publishing-and-replay)).
- **A duplicate gets the original answer.** If a request arrives that the receiver has already answered, it re-publishes the cached `K_RES` (the same signed event). If the request is still pending, it re-publishes `K_ACK`. It never ignores the duplicate and never processes it twice.
- Each request is answered exactly once. The response cache and the seen-id set are kept at least until the request's expiry plus 10 minutes.
- `expiration` on a request SHOULD be the approval timeout (default 10 minutes). A response expires at the later of 10 minutes after it is sent and the request's expiry plus 10 minutes. An ack expires 10 minutes after it is sent.
- A receiver MUST NOT start the approval prompt for a request whose expiry has passed. It MUST check expiry again when the user approves, answering 4030 if it has passed, using the clock-skew allowance in [§9.8](#98-clocks).
- Requests from the wallet to the dapp are allowed but unused in v1.

### Reserved methods (all profiles)

| Method | Direction | Purpose |
|---|---|---|
| `al_ping` | either | Liveness; result `"pong"` |
| `al_switchRelays` | either | Propose a new relay set; result is the accepted set |
| `al_disconnect` | either | End the session; no result needed |
| `al_getSession` | dapp to wallet | The current grant (`scopes`, `profiles`) and wallet info, as in the `connect` result |
| `al_getStatus` | either | `{"ids": [...]}` → for each id: `unknown`, `received` (acknowledged, waiting for approval), or `answered` together with the cached `K_RES`. Used after a reload or a lost response. Never prompts the user |

## 7. Notifications

`K_EVT` events carry profile-defined events scoped to a chain (for Chia: `accountChanged`, `chainChanged`; for EVM: `accountsChanged`, `chainChanged`), and the reserved, unscoped `disconnect` and `sessionChanged`. `sessionChanged` carries the new `scopes` after the wallet changes the grant (CAIP-311). Notifications are acknowledged and re-published like responses. They are delivered to the application in `seq` order, so a late `accountChanged` can't overtake a newer one. Requests and responses are delivered as they arrive, because each one is independent.

## 8. Size limits, compression and chunking

NIP-44 v2 encrypts at most 65,535 bytes of plaintext, and relays have their own event size limits (published in NIP-11).

1. If the JSON is over 1 KB, the sender SHOULD deflate it and add `["compression","deflate"]`.
2. If the result is still larger than the smallest `max_message_length` in the relay set (minus overhead), or than 60,000 bytes, the sender splits the compressed bytes into chunks, encrypts **each chunk separately**, and publishes one event per chunk with `["chunk", <group id>, <index>, <total>]`.
3. The receiver collects all chunks of a group, decrypts each, joins them, inflates, and parses. An incomplete group is dropped at its expiry.

## 9. Delivery and reliability rules

The principles behind these rules, and where they come from, are in [reliability.md](reliability.md).

### 9.1 Outbox and inbox

Each side keeps a durable **outbox**: every signed `K_REQ`, `K_RES` and `K_EVT` it has created and that hasn't been acknowledged or expired. A message is persisted before its first publish. After a restart, the outbox is re-published unchanged, as the same signed events. If storage fails, the SDK warns once and carries on in memory. A live session is never stopped for a storage failure.

The receiver tracks the highest `seq` it has received from the other side with no gaps. A `seq` beyond the next expected one reveals a gap. The receiver keeps the message, acknowledges what it has, and the sender's outbox fills the gap.

### 9.2 Publishing and replay

- **Fan-out:** publish each event to every relay in the set. A relay's `OK true` means that relay stored it, not that it was delivered. Only an end-to-end `K_ACK` proves delivery.
- **Per-relay retry:** keep publishing an outbox event to each relay that hasn't returned `OK true`, with backoff (1, 2, 4… up to 60 seconds), until it is acknowledged or expires.
- **Event-driven replay:** re-publish every unacknowledged outbox event:
  - when a relay reconnects;
  - when the relay set changes, to the new relays;
  - when catch-up or a `K_ACK` reveals a gap;
  - when the app wakes or reloads;
  - and after 3 seconds without an ack on a direct path, over relays.
- **Safety timer:** besides these triggers, re-publish an unacknowledged event at most once every 60 seconds. Replay bursts are limited to one per second per session.
- Re-publishing always reuses the same signed event (same event id, same `id`, same `seq`), so it can never create a duplicate request.

### 9.3 Catch-up

On every (re)connect, a side subscribes with `since = last_seen - 120 seconds` and processes anything it hasn't seen. Events that turn out to be duplicates are handled as in [section 6](#6-requests-and-responses). They are re-acknowledged, never re-processed.

### 9.4 Relay-set changes

- `al_switchRelays` carries `{"version": <n + 1>, "relays": [...]}`, where `n` is the current relay-set version (1 after the handshake). The result is the accepted set and its version.
- If both sides propose the same version at the same time, the dapp's proposal wins, and the wallet answers its own pending proposal's response with the dapp's set.
- Both sides keep publishing on the old set until the new version is acknowledged, then on the union for 2 minutes, then on the new set only. The relay-set version is persisted with the session.
- A transport generation number (in the SDK, not on the wire) is incremented on every relay-set change and every direct-path change. Results that arrive on a replaced generation are processed by `id` as usual, but they can't change the transport state.

### 9.5 Bounded waits and recovery

| Wait | Bound | On timeout |
|---|---|---|
| Relay WebSocket connect | 10 s | Mark the relay unhealthy; retry with backoff |
| Relay `OK` for a publish | 10 s | Treat as not stored; retry per [§9.2](#92-publishing-and-replay) |
| Subscription `EOSE` after (re)subscribe | 15 s | Reconnect that relay |
| No relay in the set reachable | 60 s | Add the bootstrap relays from the SDK's built-in list (same list for the same minor SDK version). Both sides know each other's keys, so they meet there |
| Recovery itself (reconnect or switch) | 30 s | Report the transport as down. Keep the session and keep retrying in the background |

Every wait ends in a defined state. No failure leaves a request waiting forever without telling the application.

### 9.6 Liveness

- A session's **liveness** is `connected`, `degraded` (no valid inbound event for 30 seconds while the side has unacknowledged messages, or the relay set is down) or `not responding` (a request has had no `K_ACK` for 60 seconds). Any valid inbound event from the other session key returns it to `connected`.
- Silence never ends a session. A session ends only by `al_disconnect`, by its `expires` time (wallet's choice, default 30 days of inactivity), by a failed handshake, or after repeated protocol violations ([§9.7](#97-local-receive-policy)).
- Relay hints (connection loss, `OK false`, NIP-11 data) are diagnostics, never proof about the other side.
- `al_ping` is sent only when the application asks for liveness or a request is overdue. Sessions don't send background keepalives, so sleeping phones aren't woken.

### 9.7 Local receive policy

These are local denial-of-service limits, not negotiated constants. Deployments MAY set them tighter or looser.

| Limit | Default |
|---|---|
| Requests awaiting approval per session | 3. Further requests get 4029 without a prompt |
| Incomplete chunk groups per session | 4, at most 2 MiB in total |
| Bytes of one message after reassembly and inflation | 4 MiB |
| `seq` gap kept ahead of the next expected message | 256 |
| Seen-id and response-cache entries per session | 10,000 |

Malformed content (fails decryption, invalid JSON, a missing `id` or `seq`, or a field of the wrong type) is dropped and doesn't count as activity. Unknown fields and unknown notification names are ignored, so new ones can be added without a version change. A side that receives 20 malformed events from the session's other key within 10 minutes ends the session with `al_disconnect` and error 4100.

### 9.8 Clocks

Expiry and `since` use each side's own clock. Phones can be minutes off. A receiver accepts events with `created_at` up to 10 minutes in the future, and adds 2 minutes of grace to expiry checks. Senders set `expiration` from their own clock and never from the other side's timestamps.

### 9.9 Session persistence

Both sides persist the session (keys, relay set and its version, `last_seen`, the next `seq`, outbox, inbox, response cache, restore authority) as described in [reliability.md](reliability.md#durable-state-per-side). In a browser, one tab owns a dapp session at a time (Web Locks). Other tabs use it through the owner.

## 10. Optional gift-wrap mode

For relays that reject unknown kinds, or when hiding metadata matters more than relay-side metrics, an SDK MAY wrap each event as a NIP-59 gift wrap (kind 1059) addressed to the other side's session key. Both sides MUST then accept both encodings. Relay-side request/response timing is not measurable in this mode.

## 11. Versioning

- `v` is the protocol version (an integer). It changes only on breaking changes.
- Each AspenLink node publishes the range it accepts in its NIP-11 document:

```json
{"aspenlink": {"min_version": 1, "max_version": 1, "kinds": [K_REQ, K_RES, K_EVT, K_ACK], "access": "allowlist"}}
```

- A node rejects events whose `v` is below `min_version` with `OK false` and the message `blocked: aspenlink version too old, update your wallet`.
- The link's `minv` covers relays that don't enforce versions (public relays).
- SDK build versions are reported in the `v` tag for metrics only, never for gating, so independent implementations aren't locked out.

## 12. Errors

Different chains give the same error codes different meanings: CHIP-0002 uses 4001 for *unauthorized*, EIP-1193 uses 4001 for *user rejected*. So the protocol defines **reasons**, and each profile maps them to its chain's codes.

Every error object carries the reason in `data.al` and the profile's code in `code`:

```json
{"code": 4001, "message": "User rejected the request", "data": {"al": "user_rejected"}}
```

| Reason | Meaning | Chia (CHIP-0002) | EVM (EIP-1193) |
|---|---|---|---|
| `invalid_params` | Parameters don't match the method's schema | 4000 | -32602 |
| `unauthorized` | Method or chain not granted in this session | 4001 | 4100 |
| `user_rejected` | The user declined | 4002 | 4001 |
| `unsupported_method` | The wallet doesn't implement the method | 4004 | 4200 |
| `rate_limited` | Too many pending requests | 4029 | 5029 |
| `expired` | The request expired before approval | 4030 | 5030 |
| `too_large` | Payload too large for the transport | 4031 | 5031 |
| `unsupported_version` | Protocol version not supported | 4032 | 5032 |
| `session_ended` | Session not found or ended | 4100 | 4900 |
| `wallet_error` | Any other failure; profile `data` says more | 4500 | -32603 |

- Each profile's mapping lives in its `errors.json` ([chain-modules.md](chain-modules.md)). Profiles MAY add codes of their own, which carry `data.al` = `wallet_error` or a more specific core reason.
- SDKs branch on `data.al`. Chain facades (`window.chia`, EIP-1193) expose `code`, so existing dapp code sees the numbers it already handles.
- Errors in `al_*` methods, and in scopes with no loaded profile, use the Chia column's codes, which AspenLink also uses as its own.
- Receivers MUST NOT branch on `message`.

## 13. Open items before v1 freeze

- Confirm the pairing-key derivation (§3.2) with the security review, and decide whether the proposal should also be allowed inline in the link for offline cases.
- Assign and register kind numbers.
- Decide whether `K_ACK` is a separate kind or a `K_RES` with `"status":"received"`.
- Confirm the `seq`/cumulative-ack design and the receive-policy defaults with the deterministic simulation results ([sdk.md](sdk.md#testing)).
- Test which popular public relays store custom regular kinds, and their size limits.
- Decide the default session lifetime with wallet teams.
- Conformance test vectors for link parsing, encryption, chunking, the handshake, duplicate handling, replay and relay-set changes.
