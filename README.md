# AspenLink

An open, self-hostable way for dapps to talk to wallets. It is WalletConnect-compatible, anyone can run it for a few dollars a month, and it reports real metrics. Website: [www.aspenlink.io](https://www.aspenlink.io).

- **Built on Nostr.** Messages are end-to-end encrypted Nostr events carried by any number of ordinary Nostr relays. No single relay, company or server is required.
- **Reliable for phones.** Requests are stored until they expire, so a sleeping wallet catches up when it wakes.
- **Observable.** Every AspenLink node ships a dashboard and Prometheus metrics: pairing success, delivery rate, latency, and why things failed.
- **Cost-controlled.** Nodes run in `allowlist` mode (only your dapp) or `public` mode, with rate, size and expiry limits.
- **Fast when it can be.** Sessions upgrade automatically to direct paths (browser extension, localhost, WebRTC) and fall back to relays.
- **One SDK, every platform.** A single Rust core with bindings for web, iOS, Android, Flutter and Rust/Tauri.
- **WalletConnect-compatible.** Both SDKs carry WalletConnect v2 as a built-in transport, so dapps and wallets switch in any order.
- **Chia first, chain-neutral.** The Chia profile is CHIP-0002 plus a few standard extensions, specified in a [draft CHIP](docs/chips/chip-draft-wallet-connection-profile.md). Ethereum and Base come next. Other chains add themselves through the [Profile Standard](docs/standards/profile-standard.md).

The first wallets targeted are Sage, the Chia reference wallet and Chia Cloud Wallet.

Status: **design phase**. Nothing here is production-ready yet.

## Documents

### Technical
- [Architecture](docs/technical/architecture.md)
- [Chain modules: core, profiles, facades, adapters](docs/technical/chain-modules.md)
- [Protocol v1 (draft)](docs/technical/protocol.md)
- [AspenLink node](docs/technical/relay-node.md)
- [SDKs](docs/technical/sdk.md)
- [Transports and direct paths](docs/technical/transports.md)
- [Security model](docs/technical/security.md)
- [Reliability principles](docs/technical/reliability.md)
- [WalletConnect compatibility](docs/technical/walletconnect-compat.md)
- [Origin assurance (optional extension)](docs/technical/origin-assurance.md)
- Profiles: [Chia](docs/technical/profiles/chia.md), [EVM: Ethereum and Base (planned)](docs/technical/profiles/evm.md)

### Standards
- [AspenLink Profile Standard (draft)](docs/standards/profile-standard.md): how a chain describes its wallet interface and adds itself by pull request
- [Draft CHIP: dApp–wallet connection profile](docs/chips/chip-draft-wallet-connection-profile.md)

### Product
- [Product specification](docs/product/product-spec.md)
- [Dashboard and status page](docs/product/dashboard.md)

### Business
- [Rollout and adoption](docs/business/rollout-and-adoption.md)
- [Business model](docs/business/business-model.md)
- [Hosting and costs](docs/business/hosting-and-costs.md)
- [Risks](docs/business/risks.md)

### Research
- [Background research](docs/research/background.md)
- [Chia WalletConnect survey](docs/research/walletconnect-survey.md)

## Architectural inspirations

AspenLink builds on three open designs rather than inventing its own:

- **[ChainAgnostic (CASA)](https://github.com/ChainAgnostic).** Chain and account identifiers ([CAIP-2](https://chainagnostic.org/CAIPs/caip-2), [CAIP-10](https://chainagnostic.org/CAIPs/caip-10)), multichain sessions made of optional scopes ([CAIP-25](https://chainagnostic.org/CAIPs/caip-25), [CAIP-217](https://chainagnostic.org/CAIPs/caip-217)), chain-scoped requests ([CAIP-27](https://chainagnostic.org/CAIPs/caip-27)), and the [namespaces](https://github.com/ChainAgnostic/namespaces) model where each chain adds its own folder by pull request.
- **[Wallet Standard](https://github.com/wallet-standard/wallet-standard).** A small chain-neutral core, with everything chain-specific expressed as namespaced **features** that each chain defines and each wallet declares.
- **[Nostr](https://github.com/nostr-protocol/nips).** Signed events carried by interchangeable relays ([NIP-01](https://github.com/nostr-protocol/nips/blob/master/01.md)), end-to-end encryption ([NIP-44](https://github.com/nostr-protocol/nips/blob/master/44.md)), and the remote-signer and wallet-connect patterns of [NIP-46](https://github.com/nostr-protocol/nips/blob/master/46.md) and [NIP-47](https://github.com/nostr-protocol/nips/blob/master/47.md), including capability discovery through a published info event.

How they fit together is in the [Profile Standard](docs/standards/profile-standard.md) and [chain modules](docs/technical/chain-modules.md). Each chain profile binds its chain's own wallet standard (CHIP-0002 for Chia, EIP-1193 and EIP-5792 for EVM), and AspenLink stays wire-compatible with WalletConnect v2 as a fallback. Delivery and reliability rules come from Chia Gaming ([reliability principles](docs/technical/reliability.md)).

## Planned repository layout

```
crates/aspenlink-core    Rust core (link, crypto, transport, session); no chain code
crates/aspenlink         Rust public API (wallet + dapp)
bindings/wasm            @aspenlink/sdk (npm)
bindings/uniffi          Swift + Kotlin
bindings/flutter         Flutter
profiles/<namespace>/    Chain profiles: schemas, vectors, facades, adapters (chia, eip155, ...)
node/                    AspenLink node (Go, khatru) + dashboard
conformance/             Test vectors and reference relay
examples/                Minimal dapp and wallet
docs/                    Specifications
```

## Names

| Use | Name |
|---|---|
| Website | `www.aspenlink.io` |
| Hosted customer relays | `{name}.aspenlink.io` |
| Link scheme | `aspenlink://` |
| npm packages | `@aspenlink/sdk`, `@aspenlink/chia`, `@aspenlink/evm` |
| Rust crates | `aspenlink`, `aspenlink-core` |
| Core methods and notifications | `al_*` |
| Method metadata in profile schemas | `x-al` |
| Core error reason field | `data.al` |
| Features | `<namespace>:<name>`, for example `chia:offers` |

## Open questions

- Final kind numbers for protocol v1, and the other items in [protocol §13](docs/technical/protocol.md#13-open-items-before-v1-freeze).
- Runtime-loaded profiles and upstream Chia chain IDs ([chain modules](docs/technical/chain-modules.md#open-questions)).

## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE))
- MIT license ([LICENSE-MIT](LICENSE-MIT))

at your option.

Unless you explicitly state otherwise, any contribution intentionally submitted for inclusion in this project by you, as defined in the Apache-2.0 license, shall be dual licensed as above, without any additional terms or conditions.
