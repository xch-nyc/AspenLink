# Background research (December 2026)

Facts the design rests on, as of the date above. Projects change, so re-verify before relying on a detail.

## WalletConnect today
- Reown (formerly WalletConnect Inc.) says relay self-hosting is not available; the network opens to permissioned partners first. [Reown FAQ](https://docs.reown.com/advanced/faq)
- `WalletConnect/relay` (minimal v2 relay, TypeScript, Apache-2.0) was archived in May 2024. [repo](https://github.com/WalletConnect/relay)
- RabbyHub `derelay` supports WalletConnect v1 only and was archived in Nov 2026. [repo](https://www.github.com/RabbyHub/derelay)
- The v2 pairing URI carries `relay-protocol`, not a relay URL, so both sides must already agree on the relay. [spec](https://docs.walletconnect.com/2.0/specs/clients/core/pairing/pairing-uri)
- v2 relay RPC: `irn_publish`, `irn_subscribe`, `irn_fetchMessages`, `irn_batchReceive`, webhooks. [spec](https://specs.walletconnect.com/2.0/specs/servers/relay/relay-server-rpc)

## Chia wallets
- **Sage:** WalletConnect v2 with `chip0002_*` and `chia_*` commands; `SignClient.init` hardcodes `relayUrl: 'wss://relay.walletconnect.org'` (`src/contexts/WalletConnectContext.tsx`). Registers no URL scheme (no deep-link plugin; Android only has an NFC intent filter).
- **Sage apps** (shipped 0.13.0, Aug 2026; desktop only; marked work in progress): static builds with `sage-manifest.json`, installed by URL, sandboxed with user-approved network hosts; wallet access via `sage-app-sdk` (`wallet.signCoinSpends`, `wallet.sendTransaction`, `wallet.createOffer`, `wallet.signMessage`, ...). No take-offer call.
- **Chia reference wallet:** WalletConnect v2; defaults `relayUrl` to `wss://relay.walletconnect.com`; its CSP only allows WalletConnect relays in `connect-src`.
- **Goby** and **Loroco:** browser extensions injecting a CHIP-0002 provider (`window.chia`). [CHIP-0002](https://github.com/Chia-Network/chips/blob/main/CHIPs/chip-0002.md), [Loroco docs](https://marvinquevedo.github.io/loroco/developers.html)
- Existing Sage issue for offer deep links: xch-dev/sage#727.

## Nostr
- NIP-47 (Nostr Wallet Connect): `nostr+walletconnect://` URI with relays and secret; ephemeral kinds 23194/23195; NIP-44 preferred. [NIP-47](https://github.com/nostr-protocol/nips/blob/master/47.md)
- NIP-46 (Remote Signing): `nostrconnect://` client-initiated pairing, kind 24133, `switch_relays`. [NIP-46](https://github.com/nostr-protocol/nips/blob/master/46.md)
- Kind ranges and storage: regular stored; ephemeral (20000–29999) not stored. [NIP-01](https://github.com/nostr-protocol/nips/blob/master/01.md)
- Relay network: ~1,119–1,139 relays answering monitors (Sep 2026), up from ~787 (Jul 2024), with rising churn. [nostr.co.uk](https://nostr.co.uk/news/is-the-nostr-relay-network-shrinking/)
- Reliability study (2023 data): about half of relays up > 99%; large relays far fewer long outages. [arXiv](https://arxiv.org/html/2402.05709v2)
- Relay economics are weak for free relays. [HOGE Wire](https://hoge.gg/lightning-network-nostr-relay-economics/)

## Relay-free precedents
- Cardano CIP-45: WebRTC between dapp and wallet, signaling via public WebTorrent trackers; needs both online, no TURN guidance. [CIP-45](https://cips.cardano.org/cip/CIP-45)

## Why some server is unavoidable
Same device: injected providers or localhost work without relays. Phone wallet ↔ desktop browser: the answer to a QR-carried offer has to get back to the desktop, phones on carrier NAT often can't connect directly, and sleeping phones need store-and-forward. Hence relays, made cheap, replaceable and observable.
