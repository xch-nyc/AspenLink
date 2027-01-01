# AspenLink Profile Standard, version 1 (draft)

Status: **Draft**. Defines how a blockchain's wallet interface is described so that any AspenLink dApp and wallet can use it, and how a chain adds itself by pull request.

The [protocol](../technical/protocol.md) says how messages travel. This standard says what they mean for each chain. The design reasoning is in [chain-modules.md](../technical/chain-modules.md).

The key words MUST, SHOULD and MAY are used as in RFC 2119.

## Where it comes from

This standard combines three existing designs and invents as little as possible.

| Source | What we take | Sections |
|---|---|---|
| [ChainAgnostic (CASA)](https://github.com/ChainAgnostic) | Chain and account identifiers ([CAIP-2](https://chainagnostic.org/CAIPs/caip-2), [CAIP-10](https://chainagnostic.org/CAIPs/caip-10)); sessions as scopes with no required scopes ([CAIP-25](https://chainagnostic.org/CAIPs/caip-25), [CAIP-217](https://chainagnostic.org/CAIPs/caip-217)); scoped invocation ([CAIP-27](https://chainagnostic.org/CAIPs/caip-27)); session-changed events ([CAIP-311](https://chainagnostic.org/CAIPs/caip-311)); one folder per namespace, added by pull request from a template ([namespaces](https://github.com/ChainAgnostic/namespaces)) | §1, §3, §4, §8 |
| [Wallet Standard](https://github.com/wallet-standard/wallet-standard) | A tiny chain-neutral core, with everything else expressed as **features** named `<namespace>:<name>` that each chain defines for itself and each wallet declares | §2, §5 |
| [Nostr](https://github.com/nostr-protocol/nips) | Signed events over replaceable relays ([NIP-01](https://github.com/nostr-protocol/nips/blob/master/01.md)), encryption ([NIP-44](https://github.com/nostr-protocol/nips/blob/master/44.md)); capability discovery through a published info event and a per-connection query ([NIP-47](https://github.com/nostr-protocol/nips/blob/master/47.md)); permissions as `method:qualifier` strings ([NIP-46](https://github.com/nostr-protocol/nips/blob/master/46.md)) | §6, §7 |

Method descriptions use [OpenRPC](https://spec.open-rpc.org), which is JSON Schema for JSON-RPC methods.

---

## 1. Identifiers

- A **namespace** is a CAIP-2 namespace: `chia`, `eip155`, `solana`… One profile exists per namespace.
- A **chain** is a CAIP-2 chain id: `chia:mainnet`, `eip155:8453`.
- An **account** is a CAIP-10 id: `chia:mainnet:1234567890`, `eip155:8453:0xab…`.
- A profile MAY list **aliases**: other chain ids that mean the same chain. A profile MUST name one canonical id per chain. Implementations MUST accept aliases on input and emit the canonical id. (Chia uses `chia:mainnet` as canonical, matching every Chia wallet, and lists ChainAgnostic's genesis-prefix form as an alias.)
- A profile MUST give a way to bind a chain exactly where its human-readable id could be ambiguous, such as a genesis hash in the scope's capabilities.
- The namespace `al` is reserved for the AspenLink core.

## 2. Features

A **feature** is a named, versioned group of methods and notifications in one namespace. It is the unit of capability: wallets declare features, and dApps check features.

- A feature identifier is `<namespace>:<name>`, where `<name>` matches `[a-z][a-zA-Z0-9]*`. Examples: `chia:chip0002`, `chia:offers`, `eip155:core`, `eip155:calls`.
- A feature has an integer **major version**, starting at 1. Adding optional parameters, optional result fields, methods or notifications doesn't change the version. Anything that could break an existing caller or implementer is a new major version.
- A wallet declares a feature only if it implements **every** method in it at that version. Partial support is declared method by method, never as the feature.
- A method belongs to exactly one feature. Method names are unique within a namespace. They need not be unique across namespaces, because every call is scoped (§4).
- Core features, defined by the protocol and always present: `al:session` (`al_ping`, `al_getSession`, `al_getStatus`, `al_disconnect`, `al_switchRelays`).

In Wallet Standard each feature is usually one method. Here a feature groups the methods that only make sense together (making, taking and cancelling offers), so dApps check one name and wallets can't half-implement it.

## 3. Scopes

Sessions follow CAIP-25 and CAIP-217.

**Proposal** (dApp → wallet, inside the encrypted proposal of [protocol §3.2](../technical/protocol.md#32-proposal)):

```json
"scopes": {
  "chia:mainnet": {
    "features": ["chia:chip0002", "chia:offers"],
    "methods": ["chip0002_signCoinSpends", "chia_createOffer", "chia_takeOffer"],
    "notifications": ["accountChanged", "chainChanged"]
  },
  "eip155": {
    "chains": ["eip155:1", "eip155:8453"],
    "features": ["eip155:core", "eip155:calls"]
  }
}
```

- A scope key is a chain id, or a namespace with a `chains` list.
- A dApp asks with `features`, `methods`, or both. Asking for a feature means asking for all its methods and notifications.
- Every scope is optional. There is no way to require a scope. A wallet grants what it can, and the dApp adapts or tells the user what's missing.

**Grant** (wallet → dApp, in the handshake's `connect` result):

```json
"scopes": {
  "chia:mainnet": {
    "methods": ["chip0002_signCoinSpends", "chia_createOffer", "chia_takeOffer"],
    "notifications": ["accountChanged", "chainChanged"],
    "accounts": ["chia:mainnet:1234567890"],
    "capabilities": {
      "features": {"chia:chip0002": 1, "chia:offers": 1},
      "genesis": "ccd5bb71183532bff220ba46c268991a…"
    }
  }
},
"profiles": {"chia": 1}
```

- `methods` and `notifications` are what the dApp may use. A dApp MUST NOT call anything else.
- `capabilities.features` lists the features the wallet fully implements in this scope, with versions. Other `capabilities` keys are defined by the profile (limits, the genesis challenge).
- `profiles` gives the profile version per namespace.
- A wallet MUST NOT grant a method it doesn't implement, and MUST NOT list a feature it only partly implements.
- A grant MAY change during the session (account switch, chain added or removed). The wallet then sends `sessionChanged` with the new `scopes` (CAIP-311). `al_getSession` returns the current grant.

## 4. Invocation

Every request and notification names its chain, as in CAIP-27:

```json
{"id": "b6e1…", "scope": "eip155:8453", "method": "wallet_sendCalls", "params": [{…}]}
{"scope": "chia:mainnet", "event": "accountChanged", "data": {"account": "chia:mainnet:1234567890"}}
```

- `scope` MUST be a chain id the session granted, and `method` MUST be granted for that chain. Otherwise the answer is reason `unauthorized`.
- `al_*` methods and the core notifications (`disconnect`, `sessionChanged`) have no `scope`.

## 5. Method descriptors

Each method is an OpenRPC method object with one extension, `x-al`. It carries the only facts the core needs to apply its delivery and safety rules without understanding the chain:

```json
{
  "name": "chia_createOffer",
  "params": [ … JSON Schema … ],
  "result": { … JSON Schema … },
  "examples": [ … ],
  "x-al": {
    "feature": "chia:offers",
    "class": "spend",
    "idempotent": false,
    "largePayload": false,
    "requestId": "/params/requestId",
    "route": "wallet",
    "txHash": "/result/transactionId"
  }
}
```

| Field | Values | Meaning | Default if missing or no profile loaded |
|---|---|---|---|
| `feature` | feature id | Which feature the method belongs to | n/a (required) |
| `class` | `read`, `identity`, `sign`, `spend`, `destructive` | Risk. Drives prompting, pending-prompt limits, metrics | `spend` |
| `idempotent` | boolean | Safe to time out early and retry after a lost reply | `false` |
| `largePayload` | boolean | Compress and chunk eagerly; page over WalletConnect | `false` |
| `requestId` | JSON pointer | Where the profile's own request ID is, for lost-reply checks | none |
| `route` | `wallet`, `node` | `node` methods are chain reads that the dApp SDK sends to its own RPC endpoint, never to the wallet | `wallet` |
| `txHash` | JSON pointer | Where to find a transaction id in the result, for metrics | none |

Defaults are the most cautious choice, so a method nobody described is never auto-approved, timed out or retried.

Notifications are described the same way, as OpenRPC-style objects with a `data` schema and `x-al.feature`.

## 6. Errors and permissions

**Errors.** The core defines reasons; profiles map them to their chain's codes ([protocol §12](../technical/protocol.md#12-errors)). Every profile MUST map every core reason in its `errors.json`. Profile-specific codes MUST also name the closest core reason:

```json
{
  "reasons": {"user_rejected": 4002, "unauthorized": 4001, "unsupported_method": 4004, "…": 0},
  "codes": {"4003": {"name": "SpendableBalanceExceeded", "reason": "wallet_error"}}
}
```

**Permission qualifiers** (reserved for version 1, optional). Following NIP-46's `sign_event:4`, a grant entry MAY be written `method:qualifier` to grant a method only for some arguments, such as `eth_sendTransaction:0xTokenContract` or `chia_createOffer:<asset id>`. A profile that allows qualifiers MUST say what the qualifier matches. Implementations that don't understand a qualified grant MUST treat it as not granted.

## 7. Discovery

A dApp learns what a wallet can do in three ways, in order of authority:

1. **The grant** (§3): authoritative for the session.
2. **`al_getSession`**: the current grant, after a change. Like NIP-47's `get_info`.
3. **The wallet info event**: a display hint, never an authorization. Like NIP-47's info event.

A wallet MAY publish a replaceable `K_INFO` event (NIP-01 replaceable range) signed by a long-lived **wallet identity key**, which is never a session key and never derived from chain keys:

```json
{
  "name": "Sage", "version": "0.15.0", "icon": "https://…", "url": "https://sagewallet.net",
  "profiles": {"chia": 1, "eip155": 1},
  "features": ["chia:chip0002", "chia:offers", "eip155:core"],
  "transports": ["relay", "localhost", "walletconnect"],
  "relays": ["wss://relay.sagewallet.net"],
  "schemes": ["aspenlink", "sage-al"]
}
```

Connect dialogs MAY use it to show "Sage supports Chia offers and Base" before pairing. dApps MUST NOT rely on it for anything else.

## 8. Profile packages

A profile is a folder, `profiles/<namespace>/`, in the AspenLink repository. Nothing outside it lists chains: registries, package features and docs indexes are generated from the folders.

| File | Required | Contents |
|---|---|---|
| `profile.toml` | yes | Namespace, profile version, status (§9), chains and aliases, owned method prefixes, the upstream standard it binds, maintainers |
| `openrpc.json` | yes | Every method and notification, with `x-al` (§5) |
| `features.toml` | yes | Each feature: id, version, methods, notifications |
| `errors.json` | yes | Reason-to-code map (§6) |
| `capabilities.json` | if used | JSON Schema for the scope's `capabilities` keys |
| `walletconnect.toml` | yes | WalletConnect v2 namespace name, method renames, `sessionProperties` keys. Usually the identity mapping |
| `vectors/` | yes | Request, result and error examples every implementation must pass |
| `SPEC.md` | yes | Human-readable spec, or a pointer to the upstream standard, which wins if they disagree |
| `facade-*/`, `adapters/`, `wallet-*/` | no | Hand-written code: the chain library facade, adapters for wallets that predate the profile, wallet helpers |

`profile.toml`:

```toml
namespace = "chia"
version = 1
status = "draft"
upstream = "https://github.com/Chia-Network/chips/…"   # CHIP, EIP, SIP, SIMD…
casa = "https://github.com/ChainAgnostic/namespaces/tree/main/chia"
prefixes = ["chip0002_", "chia_"]
maintainers = ["github-handle", "github-handle"]

[[chains]]
id = "chia:mainnet"
aliases = ["chia:ccd5bb71183532bff220ba46c268991a"]

[[chains]]
id = "chia:testnet11"
```

Rules:

- A profile MUST bind an upstream standard, or have status `draft` with the definition in `SPEC.md` until one exists. AspenLink doesn't define chain semantics.
- A profile MUST link its namespace's ChainAgnostic folder, or the pull request that adds it.
- A profile's pull requests change only its own folder and its CODEOWNERS line. A profile that needs a core change proposes it in a separate pull request, and the change must make sense for at least one other chain.

## 9. Status and support

Each profile has a **status**, which describes the spec, like a CAIP:

| Status | Meaning |
|---|---|
| `draft` | Changing. No compatibility promise |
| `review` | Feature-complete; at least one wallet passes the vectors |
| `stable` | Two independent wallets pass. Breaking changes only through a new feature version |
| `deprecated` | Kept for one SDK release with warnings, then removed |

and a **support tier**, which describes what the AspenLink project promises:

| Tier | Requirements | Promise |
|---|---|---|
| 1: Supported | `stable`, a facade for the chain's main dApp library, maintained with AspenLink maintainers | Ships in every release; regressions block a release |
| 2: Community | `review` or better, two named maintainers from the chain's community | Built and tested in CI; excluded from a release if broken and unfixed for one release cycle |
| 3: Experimental | Any status | Behind a build flag; no promise |

Chia and EVM are Tier 1.

## 10. Conformance

- **Wallets** claiming a feature MUST pass its vectors, answer every ungranted method with reason `unauthorized`, and emit the feature's notifications.
- **dApp SDKs** MUST validate params against the schema before sending, apply `x-al` defaults to undescribed methods, and branch on reasons, not messages.
- The `cargo xtask profile check <namespace>` command lints a profile folder: schemas valid, every method in exactly one feature, prefixes owned, all reasons mapped, vectors pass, generated code builds in every binding. It is the merge gate for profile pull requests.

## 11. Adding a chain

1. Copy `profiles/_template/` to `profiles/<namespace>/`.
2. Fill in `profile.toml`, linking your chain's own wallet standard and its ChainAgnostic namespace.
3. Describe methods in `openrpc.json`, group them in `features.toml`, map errors, add vectors.
4. Add your maintainers to CODEOWNERS for the folder.
5. Run `cargo xtask profile check <namespace>` and open a pull request. It starts at Tier 3, `draft`.

A chain that has a WalletConnect RPC reference already has most of this: its methods become `openrpc.json` and its namespace becomes `walletconnect.toml`.
