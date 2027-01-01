# Security model

## What is protected

| Asset | Protection |
|---|---|
| Request and response content (addresses, coin spends, signatures) | NIP-44 v2 end-to-end encryption between session keys. Relays see ciphertext only. |
| Message integrity and origin | Every event is Schnorr-signed by its sender's session key. |
| Chain keys | Never leave the wallet. The SDK never signs chain transactions; the wallet does. Session keys are unrelated to chain keys or any Nostr identity. |
| Transport to relays | TLS (`wss://` only). |
| Direct paths | WebRTC: DTLS plus NIP-44. Localhost: NIP-44 plus Origin and one-time token checks. |

## What relays can see

- Both session public keys, kinds, timestamps, sizes, `expiration`, `v` tag, and which response answers which request (`e` tag).
- Client IP addresses; for browser connections, the dapp's site (`Origin`).
- Not: content, chain addresses, amounts, keys.

Session keys are fresh per pairing, so a relay cannot link sessions to a person unless it correlates timing with what later appears on-chain. Gift-wrap mode ([protocol.md](protocol.md) section 10) hides sender keys and timing at the cost of relay-side metrics.

## Threats and mitigations

| Threat | Mitigation |
|---|---|
| Malicious relay reads traffic | Impossible without session keys (E2E). |
| Malicious relay drops or delays messages | Multi-relay fan-out; health scoring; `al_switchRelays`; bootstrap fallback. |
| Replay of an old request | Seen-id set per session, `expiration` on every event, requests answered once. |
| Pairing hijack (someone else scans the QR first) | Secret is single-use; dapp accepts only the first valid reply; links expire in minutes; the real user sees the pairing fail and retries. Don't screen-share QR codes. |
| Phishing dapp impersonating another | Wallet shows the dapp's `url` as claimed, and "verified by your browser" only on the injected and localhost paths. Clear signing is required for `chip0002_signCoinSpends`. Stronger options are in [origin-assurance.md](origin-assurance.md). |
| Malicious link with hostile relay URLs | Wallet SDK rejects non-`wss://`, loopback, private-range and >6 relays. |
| Link spam / approval-prompt spam via deep links | Wallets rate-limit and collapse repeated proposals. |
| Website fingerprinting wallet users | No localhost probing; localhost server only starts after a user-approved pairing and requires the session token. |
| Cost abuse of a node | Allowlist mode, kind filter, per-IP/per-key rate limits, size and expiry caps, optional signed tokens. |
| Session key compromise | No forward secrecy: recorded traffic of that session could be decrypted. Mitigated by short session lifetimes, key storage in the OS keychain/secure storage, and never reusing keys. |
| Oversized or malformed messages (DoS, parser bugs) | Size limits before decryption; fuzzed parsers; chunk groups dropped at expiry. |
| Downgrade to old, vulnerable SDK | `minv` in links and node `min_version`. |

## Requirements before 1.0

- External review of `aspenlink-core` (crypto use, link parsing, chunking, session storage).
- Fuzzing in CI.
- Threat model reviewed with at least one wallet team.
- Responsible disclosure policy (`SECURITY.md`).
