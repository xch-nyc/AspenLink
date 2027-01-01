# Transports and direct-path upgrades

Nostr relays are the transport that always works. After pairing, the SDK tries faster paths and falls back silently, like Tailscale starting on its relays and then switching to a direct link.

## Order of preference

| # | Path | When | How |
|---|---|---|---|
| 0 | Injected provider | Extension wallet in the same browser (e.g. Loroco) | Use `window.chia` (CHIP-0002) directly. No pairing, no relay. |
| 1 | Localhost | Wallet app on the same machine (Sage desktop, reference wallet) | Wallet's `connect` reply includes `direct.localhost.port` and a one-time `token`. Dapp opens `ws://127.0.0.1:<port>`; wallet checks `Origin` against the session's dapp `url` and the token. |
| 2 | WebRTC | Different devices, NAT permits | Offer/answer and ICE candidates sent as encrypted `K_REQ`/`K_RES` (`al_webrtcOffer`, `al_webrtcAnswer`) over the existing session. STUN only. |
| 3 | Relays | Always | Default. |

There is **no TURN server**: if a direct connection fails, the relays are the fallback.

## Rules

- Every path carries the **same encrypted events** with the same ids, `seq` numbers and keys. A direct path is just another "relay", and the outbox, acknowledgement and replay rules in [protocol section 9](protocol.md#9-delivery-and-reliability-rules) apply unchanged.
- Any outbox event (request, response or notification) sent on a direct path with no `K_ACK` within 3 seconds is re-published over relays. De-duplication makes this safe. In particular, a wallet's response is not delivered just because it went out on a direct path: if the path drops before the dapp's `K_ACK`, the response goes out on the relays.
- Each switch to or from a direct path starts a new transport generation in the SDK. Late results on an old generation are still matched by `id`, but they can't change transport state.
- Direct-path support is proven per session and generation. After a reconnect, a wake or an account change, the SDK tries again rather than assuming the path still works.
- The localhost and injected paths give the wallet a browser-enforced origin; relays and WebRTC don't ([origin-assurance.md](origin-assurance.md)).
- When a phone sleeps, direct paths die; stored relay events carry on.
- The SDK reports the path used per request (funnel event `transport`), so the dashboard shows the direct share.
- Browsers: recent Chrome versions show a local-network permission prompt when a public site connects to localhost. The dialog should explain it once.

## "Open in wallet" deep links

- Wallets register the `aspenlink:` URL scheme (Tauri: deep-link plugin; iOS: `CFBundleURLTypes`; Android: `VIEW`/`BROWSABLE` intent filter).
- The connect dialog shows the QR **and** an "Open in desktop wallet" button with the same link. On a phone browser, the same button opens the phone wallet.
- Browsers cannot reliably detect whether a scheme handler is installed, so the QR always stays visible.
- **No silent detection** by probing localhost ports: it triggers a permission prompt and would let any site fingerprint wallet users.
- Wallets MAY also register a wallet-specific alias (e.g. `sage-al:`) so a dapp can target one wallet when several are installed.

## Connect dialog layout

1. Extension detected → "Use <extension name>" (path 0).
2. "Open in desktop wallet" (deep link → path 1 after pairing).
3. QR code for a phone (relays → path 2 when possible).
4. "Other wallet" → WalletConnect fallback, if enabled.
