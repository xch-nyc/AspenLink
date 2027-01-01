# Chain modules: core, profiles, facades and adapters

The normative rules are in the [Profile Standard](../standards/profile-standard.md). This page explains the reasoning. It sets out how chain support is split from the core, so that Chia is first-class, Ethereum and Base follow, and other chains add themselves with a pull request.

## The problem in one paragraph

The core (pairing, relays, encryption, delivery, sessions) is the same for every chain. What differs is the **vocabulary**: which methods exist, what their parameters mean, how accounts and amounts are written, which errors and events there are. A second, separate axis is the **wallet**: which part of that vocabulary a given wallet implements, and how far its real behaviour drifts from the spec. WalletConnect models the first axis (namespaces) but not the second: a session doesn't say what a wallet actually supports, so dApps infer it. AspenLink models both axes explicitly, and keeps both out of the core.

## Four layers

```
┌─────────────────────────────────────────────────────────────────────────────────────┐
│ 4. Facades           what the dApp's chain library already expects                  │
│    chia:   window.chia (CHIP-0002) provider, ChiaWallet high-level API              │
│    eip155: EIP-1193 provider + EIP-6963 announcement + wagmi connector              │
│    (later) solana: Wallet Standard registration                                     │
├─────────────────────────────────────────────────────────────────────────────────────┤
│ 3. Adapters          per-wallet shims for wallets that predate a profile (temporary)│
│    chia/sage, chia/reference-wallet                                                 │
├─────────────────────────────────────────────────────────────────────────────────────┤
│ 2. Profiles          one per CAIP-2 namespace; mostly data                          │
│    chia, eip155, …   methods (JSON Schema), events, errors, account and amount      │
│                      encoding, method metadata, WalletConnect binding, test vectors │
├─────────────────────────────────────────────────────────────────────────────────────┤
│ 1. Core              chain-neutral; never imports a profile                         │
│    link, crypto, transports (relays, localhost, WebRTC, WalletConnect), session,    │
│    scopes and grants, delivery, telemetry                                           │
└─────────────────────────────────────────────────────────────────────────────────────┘
```

| Layer | Knows about chains? | Who writes it | Required for a chain to work? |
|---|---|---|---|
| Core | Only as opaque CAIP-2 strings | AspenLink maintainers | Yes |
| Profile | Yes, one namespace | Chain team, reviewed by maintainers | No. Without one, requests pass through untyped |
| Adapter | Yes, one wallet in one namespace | Whoever needs it | No |
| Facade | Yes, one chain library's conventions | Chain team | No, but it is what makes adoption painless |

The rule that keeps this healthy: **each layer depends only on the layers below it, and the core never depends on a profile.** A wallet or dApp can use a namespace that has no profile at all; it just gets untyped JSON and conservative defaults.

## Layer 1: what the core needs from a chain, and no more

The core doesn't need to understand a method. It needs a handful of facts about it to apply its reliability and safety rules ([reliability.md](reliability.md)):

| Metadata (`x-al`) | Why the core needs it | Default when no profile is loaded |
|---|---|---|
| `class`: `read` / `identity` / `sign` / `spend` / `destructive` | Prompt policy, pending-prompt limits, metrics by class | `spend` |
| `idempotent` | Whether a lost reply may be retried and timed out early (principle 7) | `false` |
| `largePayload` | Compress and chunk eagerly; page over WalletConnect | `false` |
| `requestId` | Where the profile carries its own request ID, for lost-reply checks | none |
| `route`: `wallet` / `node` | `node` methods (e.g. `eth_call`, `eth_getBalance`) are never sent to the wallet; the dApp SDK routes them to a chain RPC endpoint | `wallet` |
| `txHash` | Where a result carries a transaction id, for dashboard metrics | none |

Plus `feature`, which says which feature the method belongs to. These fields are the **whole contract** between the core and a chain ([Profile Standard §5](../standards/profile-standard.md#5-method-descriptors)). They are chain-neutral, so the dashboard can show "sign requests answered in under 30 s" across every chain, and the wallet SDK can enforce "3 pending prompts per session" without knowing what a coin spend is. Defaults are the most cautious choice, so an unknown method is never retried, timed out or auto-approved.

### Scopes, not a flat method list

A session is described by scopes, and every request names the chain it is for. One flat method list can't express the first multichain case: a warp.green session that covers `chia:mainnet` and `eip155:8453` at once. It also makes method names collide (`signMessage` means different things on different chains).

AspenLink uses the CAIP-25 / CAIP-217 shape. WalletConnect v2's "namespaces" are an earlier form of the same thing. CAIP-25 has no required scopes. It uses one `scopes` map with per-scope `capabilities` and a session-wide `properties` object:

```json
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
"properties": {"expiry": "…"}
```

- A **proposal** has no required scopes: the wallet grants what it can, and the dApp adapts. Required scopes make a pairing fail all-or-nothing. WalletConnect's sign-client treats required namespaces as optional, as does MetaMask's Multichain API, and CAIP-25 has none.
- The wallet's **grant** returns the same shape, plus `accounts` (CAIP-10) and `capabilities` per scope (features, limits, the Chia genesis challenge), and `profiles`: `{"chia": 1, "eip155": 1}`.
- The wallet SDK computes the grant from the handlers the wallet actually registered. A wallet can't grant a method it doesn't implement, so no method is approved and then fails when called.
- Every request names its scope, as in CAIP-27:

```json
{"id": "b6e1…", "seq": 7, "scope": "eip155:8453", "method": "eth_sendTransaction", "params": [{…}]}
```

- Notifications name their scope too. `al_*` methods have no scope.

Because the shape maps one-to-one onto WalletConnect's namespaces, the WalletConnect fallback is a near-mechanical translation for every chain, not something each profile has to build.

### Errors: core reasons, profile codes

CHIP-0002 uses 4001 for *unauthorized* and 4002 for *user rejected*. EIP-1193 uses 4001 for *user rejected* and 4100 for *unauthorized*, and wagmi and viem branch on those codes. One global code table can't serve both chains.

So:

- The core defines **reasons**, not codes: `user_rejected`, `unauthorized`, `unsupported_method`, `invalid_params`, `rate_limited`, `expired`, `too_large`, `unsupported_version`, `session_ended`, `wallet_error`.
- Every error on the wire carries the reason in `error.data.al` and the **profile's native code** in `error.code`. Each profile ships a reason-to-code table (`errors.json`).
- dApp SDK code branches on the reason; facades expose the native code, so `window.chia` and EIP-1193 callers see the numbers they already handle.
- With no profile loaded, the code is a fixed AspenLink code from a reserved range.

### Capability discovery

The grant says what the session may call. Two more sources fill in the rest, both modelled on NIP-47:

- `al_getSession` returns the current grant, including per-scope capabilities. Used after an account or chain change (capabilities are proven per epoch, reliability principle 16).
- A wallet MAY publish a signed, replaceable **info event** under a stable wallet key: name, version, profiles and features, supported transports ([Profile Standard §7](../standards/profile-standard.md#7-discovery)). The connect dialog can then show "Sage supports Chia offers and Base" before pairing. It is a display hint, never an authorization.

### Chain IDs

CAIP-2 IDs are used everywhere, with one known conflict. ChainAgnostic's `chia` namespace (Draft, 2023) defines the reference as the first 32 hex characters of the genesis challenge (`chia:ccd5bb71183532bff220ba46c268991a`). Every Chia wallet and dApp actually uses `chia:mainnet` and `chia:testnet11`, and Wallet Standard prefers names like these too. AspenLink uses the names wallets use, and carries the genesis challenge in the scope's capabilities so the network is still bound exactly (principle 13). Each profile's `profile.toml` lists its accepted aliases. Whether to propose the names upstream to ChainAgnostic is an [open question](#open-questions).

### Reserved names

- `al_*` methods and notifications belong to the core.
- A profile declares the method prefixes it owns (`chip0002_`, `chia_` for Chia; `eth_`, `personal_`, `wallet_` for EVM). Because requests are scoped, two namespaces may use the same prefix without conflict, but one namespace's profile may not claim another namespace's scope.

### Small pairing links

Scopes don't go in the `aspenlink://` link, which would make QR codes dense. The link carries the session key, secret, relays, expiry, protocol version and the list of chains (so a wallet can refuse what it can't serve before connecting). The full proposal (scopes, methods, app metadata) is an encrypted event the wallet reads from the relays before its one approval screen ([protocol §3](protocol.md#3-pairing)). The user still sees one prompt. The cost is one relay round trip before it appears. WalletConnect v2 pairs the same way.

## Layer 2: profiles are data first

A profile is mainly a set of files that code is generated from, so that a chain team writing a profile doesn't have to write Rust, TypeScript, Swift and Kotlin by hand, and reviewers review a spec, not four implementations.

```
profiles/
  _template/                    copy this to start a new chain
  chia/
    profile.toml                namespace, chains and aliases, owned prefixes, status, maintainers, upstream standard
    openrpc.json                every method and notification: JSON Schema params/results, plus x-al metadata
    features.toml               features (chia:chip0002, chia:offers, …) and their versions
    errors.json                 core reason → native code, plus profile-specific codes
    capabilities.json           schema for the scope's capabilities (genesis challenge, limits)
    walletconnect.toml          WC namespace name, sessionProperties keys, method renames, if any
    vectors/                    request/response/error examples every implementation must pass
    SPEC.md                     human-readable spec (for Chia: points at the CHIP; the CHIP wins)
    facade-ts/                  window.chia provider, ChiaWallet API     (optional code)
    wallet-rs/                  typed request helpers beyond what codegen gives (optional code)
    adapters/sage/, adapters/reference-wallet/                           (optional code)
  eip155/
    …
```

The file list and its rules are in [Profile Standard §8](../standards/profile-standard.md#8-profile-packages).

There is **no central list of chains** in the code. The registry, the npm and Cargo feature lists, and the docs index are generated from the folders under `profiles/`. With a central enum, every chain pull request would touch shared code.

Schemas are JSON Schema, packaged per profile as one OpenRPC document. Sage's generated OpenAPI document for its WalletConnect methods seeds the Chia files.

From the schemas, the build generates:

- Rust request and result types, and a typed router, so a wallet writes `req.parse::<chia::SignCoinSpends>()?` instead of picking apart JSON.
- TypeScript types for the dApp SDK, so `session.request({scope, method, params})` is type-checked per method.
- The method reference docs, which can't drift from the schemas.
- A mock wallet that answers from the vectors, for dApp tests.
- Swift and Kotlin types through UniFFI, as for the rest of the core.

Analytics that need chain knowledge (such as pulling a transaction hash out of a result for the dashboard) are declared in the method file as a JSON pointer, not coded in the core. Per-chain extraction tables in the protocol layer would put chain code in the core.

Hand-written code is limited to facades, adapters and anything genuinely chain-specific (for example, building a Chia coin spend preview for clear signing). Most new chains should need only files.

### Features inside a profile

A namespace is too coarse to version as one unit. Chia already has CHIP-0002's coin-level methods, offer helpers, NFT methods and more. So methods are grouped into **features**, named `<namespace>:<name>` as in Wallet Standard, each versioned on its own ([Profile Standard §2](../standards/profile-standard.md#2-features)):

| Profile | Features |
|---|---|
| `chia` | `chia:chip0002` (CHIP-0002 core), `chia:offers`, `chia:send`, `chia:messages`, `chia:requests` (request IDs), later `chia:nft`, `chia:did`, `chia:datalayer` |
| `eip155` | `eip155:core` (EIP-1193 wallet methods), `eip155:typedData` (EIP-712), `eip155:calls` (EIP-5792), later `eip155:permissions` (ERC-7715) |

The grant lists features and their versions (`{"chia:chip0002": 1, "chia:offers": 1}`) as well as methods. A wallet lists a feature only if it implements all of it. A dApp turns functionality on or off by feature, instead of checking method names one by one. A chain team can add a feature in a pull request without bumping the profile's version. The model is Wallet Standard's; the difference here is that a feature groups methods that only make sense together.

### What a profile must cite

AspenLink does not invent chain semantics. Every profile names the chain's own standard that defines its methods: a CHIP for Chia, EIPs for EVM, a SIP or SIMD for others. Where no standard exists, the profile stays at status `draft` and the spec lives in `SPEC.md` until the chain's process adopts one. The Chia profile works this way: the CHIP is the authority, and AspenLink is one transport binding of it.

## Layer 3: adapters are per wallet and temporary

Most real-world differences are between wallets, not chains. The [survey](../research/walletconnect-survey.md) found two Chia wallets with six overlapping method names, four of them with different parameters. That can't be resolved in the profile, because the profile is the target both wallets should converge on.

Adapters map the profile's high-level calls onto what one specific wallet grants today ([WalletConnect compatibility](walletconnect-compat.md#wallets-that-predate-the-chia-profile)). Rules:

- An adapter is chosen from the **granted methods and declared profile version**, never from the wallet's name or from error text.
- An adapter lives under its profile, has a named owner, and is listed on the dashboard with the share of sessions that need it.
- An adapter is deleted once its wallet declares the profile and adapter-routed sessions fall under 2%.
- EVM has no adapters. EIP-1193 is already uniform enough; differences are handled by capability discovery (`wallet_getCapabilities`).

## Layer 4: facades keep existing dApp code working

A chain's dApps already use a library: `window.chia` code, wagmi and viem, Solana's wallet adapter. Those libraries must work unchanged. Every Tier 1 profile ships a facade:

| Profile | dApp facade | Wallet-side shape |
|---|---|---|
| `chia` | `window.chia`-compatible provider (CHIP-0002, `profile = 1`); high-level `ChiaWallet` (offers, balances, coin signer) | Typed router over CHIP methods |
| `eip155` | EIP-1193 provider, announced via EIP-6963; a wagmi connector; `node`-routed methods go to the dApp's own RPC transport | Typed router over EIP-1193 methods |
| `solana` (future) | Registers as a Wallet Standard wallet | Typed router |

Facades also absorb model differences. EIP-1193 has one "current chain" and `wallet_switchEthereumChain`. An AspenLink session can hold several EVM chains at once. The EVM facade keeps a current chain per provider, scopes each request to it, and turns `wallet_switchEthereumChain` into a local switch when the chain is already granted (no wallet prompt) or a request to the wallet when it isn't.

## WalletConnect fallback per chain

Each profile has a `walletconnect.toml` binding: the WalletConnect namespace name, any method renames, and the `sessionProperties` keys that carry the profile version and wallet identity. For EVM it is the identity mapping. For Chia it is what the CHIP's WalletConnect section specifies. Because scopes and WalletConnect namespaces have the same shape, the fallback transport in the core translates sessions generically and reads only this file. A chain that has a WalletConnect RPC reference already has most of its profile written.

## Multichain sessions and multiple wallets

Two different situations, both needed by warp.green:

1. **One wallet, several chains.** A wallet that holds Chia and EVM keys grants both scopes in one session. One QR, one approval, one relay set.
2. **Different wallets per chain**, the usual case: Sage for Chia, MetaMask or Coinbase Wallet for Base. The dApp SDK holds several sessions at once, one per wallet, and the connect dialog asks for each chain the dApp needs that isn't yet covered. A `Connections` object routes a request to the session that granted its scope.

The core supports many sessions at once. The dApp SDK adds routing by scope and a connect dialog that understands "Chia covered, EVM still needed".

## Packaging

| Package | Contents |
|---|---|
| `aspenlink-core` (Rust) | Core only. No profile code |
| `aspenlink-profile-<ns>` (Rust) | Generated types and router, adapters. Cargo feature per profile in the `aspenlink` crate |
| `@aspenlink/sdk` (npm) | Core, connect dialog, untyped scopes |
| `@aspenlink/chia`, `@aspenlink/evm` (npm) | Facade, types, adapters. A Base dApp doesn't download Chia code, and vice versa |
| Swift, Kotlin, Flutter | One package each, with profiles compiled in by feature flag |

The WASM core stays small because profiles are separate modules.

## Status, tiers and governance for external chains

Each profile has a spec **status** (`draft`, `review`, `stable`, `deprecated`, like a CAIP) and a **support tier** (1 Supported, 2 Community, 3 Experimental) that says what the AspenLink project promises. The definitions, requirements and the step-by-step for adding a chain are in [Profile Standard §9 to §11](../standards/profile-standard.md#9-status-and-support).

Chia and EVM (Ethereum, Base) are Tier 1. Community profiles are owned by the chain's team through CODEOWNERS on their folder. Any profile can be deprecated: it stays one release with a warning, then is removed. A profile needs an orderly way out as well as in.

Profile PRs never touch the core. If a chain needs something the core can't express, that is a separate core PR, and it must make sense for at least one other chain.

## Prior art

| System | What's in the core | What's per chain | Adopted | Not adopted |
|---|---|---|---|---|
| WalletConnect / Reown | Relay, pairing, CAIP-25-style namespaces | RPC reference pages (19 chains, Reown-curated; none for Chia); AppKit adapters per namespace | Namespaces as the session shape | Chain code in the protocol layer; required namespaces; a curated chain list |
| ChainAgnostic (CASA) | CAIP-2, 10, 25, 27, 217 | One folder per namespace, added by PR from a template | Folder-per-chain contribution model; CAIP IDs and session shape | n/a (specs only; AspenLink adds code and tests) |
| Wallet Standard | `standard:connect`, `disconnect`, `events` | Features named `<chain>:<feature>`, defined in the chain's own repo (Solana, Sui, Aptos, Bitcoin) | Feature sets as the unit of capability | Its chain ID format (AspenLink uses CAIP-2) |
| MetaMask Snaps + Multichain API | CAIP-25 sessions, router, keyring | Account and protocol snaps per chain | Third-party chain modules | Modules that hold keys. AspenLink modules never hold keys |
| Ledger Wallet API | Transport, serializer | ~30 "families" | Typed per-chain schemas | A central chain enum and serializer |
| NIP-46 / NIP-47 | Fixed method tables over Nostr | n/a | Info event and `get_info` for discovery; permissions as `method[:param]` | Ephemeral kinds (no catch-up) |

## Testing

- **Per-profile conformance:** the vectors run against the generated types in every binding, against the mock wallet, and against real wallets through a harness the wallet team can run locally.
- **Core simulation** covers delivery. Profiles add nothing to it except their metadata, which is why the metadata defaults are conservative.
- **Facade tests:** the EVM facade runs wagmi's and viem's own connector test suites; the Chia facade runs the CHIP-0002 provider tests used for injected wallets.

## The first two profiles

### Chia (Tier 1, first)

The [draft CHIP](../chips/chip-draft-wallet-connection-profile.md) is the authority behind `profiles/chia/`. Its method tables are the JSON Schema files, its approval classes are the method metadata, and the Sage and reference-wallet adapters live under `profiles/chia/adapters/`. See [profiles/chia.md](profiles/chia.md).

### EVM: Ethereum and Base (Tier 1, next)

One profile, `eip155`, covers both: Base is just `eip155:8453`. See [profiles/evm.md](profiles/evm.md) for the method list and the warp.green plan.

The first user is warp.green. It uses Reown AppKit with wagmi for EVM, so the EVM facade is a wagmi connector it adds to its existing setup, not a replacement for it. Its Chia side is a hand-written manager with separate Sage and WalletConnect modules; `@aspenlink/chia` replaces that first. Over time, all of warp.green's wallet connections move to AspenLink: Chia first, then EVM through the wagmi connector, then one connect dialog for both.

One constraint: no mainstream EVM wallet speaks AspenLink. At first, EVM traffic for most users goes over the injected EIP-6963 wallet or the WalletConnect fallback. AspenLink's value for warp.green on the EVM side is therefore:

- one connect flow and one SDK for both sides of a bridge transfer;
- the same reliability rules (outcome-typed errors, lost-reply checks with `wallet_getCallsStatus`, durable outbox) on both chains;
- the dashboard's metrics on both chains;
- a native AspenLink path the day a wallet with both Chia and EVM keys adopts it.

## Open questions

1. **Runtime profiles:** should a wallet be able to load a profile at runtime (a chain ships schemas without an SDK release)? Useful for experiments, but it bypasses review. The design is build-time only, with untyped passthrough covering experiments.
2. **Chia chain IDs upstream:** propose `chia:mainnet` / `chia:testnet11` (or aliases for them) to ChainAgnostic alongside `caip10.md` and `caip25.md`, or switch to the genesis-prefix form and translate at the facades?
