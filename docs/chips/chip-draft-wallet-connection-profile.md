CHIP Number   | < Creator must leave this blank. Editor will assign a number.>
:-------------|:----
Title         | dApp–wallet connection profile
Description   | One method set, encoding, error model, event set and capability discovery for Chia dApps and wallets, over WalletConnect v2 and other transports
Author        | Jude Allred
Editor        | < Editor will assign. >
Comments-URI  | < Editor will assign. >
Status        | Draft
Category      | Standards Track
Sub-Category  | Interface
Created       | 2026-12-14
Requires      | [0002](https://github.com/Chia-Network/chips/blob/main/CHIPs/chip-0002.md)
Replaces      | None
Superseded-By | None

> Draft kept in the AspenLink repo until it is submitted to [Chia-Network/chips](https://github.com/Chia-Network/chips). Background: [WalletConnect survey](../research/walletconnect-survey.md).

## Abstract

CHIP-0002 defines how a dApp talks to a browser-extension wallet through `window.chia`. Over WalletConnect, Chia has no equivalent standard. The Chia reference wallet and Sage expose different method sets, different parameter names for the same method, different error codes and no events. Every dApp writes its own glue for each wallet.

This CHIP defines a transport-neutral **connection profile**:

1. The CHIP-0002 methods, carried over any transport as `chip0002_*`.
2. A small set of `chia_*` extension methods with one canonical shape each (offers, balances, sending, message signing, request results).
3. One encoding for amounts and asset IDs.
4. One error model, based on CHIP-0002's codes.
5. The CHIP-0002 events (`accountChanged`, `chainChanged`), required on every transport.
6. Capability discovery, so a dApp knows what a wallet supports without guessing.
7. Request IDs, so a dApp can find out what happened to a request whose reply was lost.

It specifies bindings for WalletConnect v2 and for AspenLink. Other transports can add their own.

## Definitions

- **dApp**: the application that sends requests.
- **Wallet**: the application that holds keys and answers requests.
- **Session**: an approved connection between one dApp and one wallet account on one chain.
- **Transport**: how requests and replies travel: WalletConnect v2, AspenLink, an injected provider, or another.
- **Profile version**: the version of this CHIP a wallet implements. This CHIP defines version `1`.
- **Mojo**: the smallest unit of XCH. For a CAT, the smallest unit of that CAT.
- The words MUST, MUST NOT, SHOULD, SHOULD NOT and MAY are used as in RFC 2119.

## Motivation

A survey of the WalletConnect code in the Chia reference wallet, Sage, Timberswap, Chia Gaming, warp.green and TibetSwap (December 2026) found:

- **No shared method set.** The reference wallet exposes 93 `chia_*` methods that wrap its RPC and implements none of CHIP-0002. Sage exposes 28 methods: the CHIP-0002 set plus asset-level `chia_*` helpers. Only 6 method names appear in both, and 4 of those take different parameters (`chia_cancelOffer` takes `tradeId` in one and `id` in the other).
- **No events.** Both wallets approve sessions with no events. A dApp is never told that the user switched account or network.
- **Incompatible errors.** The reference wallet uses JSON-RPC and WalletConnect SDK codes (5000 for user rejection). Sage answers every failure with 4001, which CHIP-0002 defines as *unauthorized*. One dApp identifies Sage by matching the text "Unsupported method".
- **Lost replies are ambiguous.** No method carries a request ID. When a relay drops a reply, the dApp can't tell whether the wallet acted. One reported case: the reference wallet created an offer and reserved a coin, but the dApp never received the reply.
- **Amount precision.** Two dApps send amounts as JSON numbers, which lose precision above 2^53 − 1 mojos.
- **No capability discovery.** dApps either ask the user which wallet they use or infer it from errors.

Each dApp works around these differently. A single profile lets dApps write one integration and lets wallets know exactly what to implement.

## Backwards Compatibility

This CHIP adds methods, fields and rules. It changes no on-chain behaviour.

- A wallet declares the profile version it implements (see [Capability discovery](#capability-discovery)). A dApp MUST NOT send profile-only fields (such as `requestId`) to a wallet that hasn't declared version `1` or later, because existing wallets may reject unknown parameters. The reference wallet rejects any parameter not in its schema.
- Existing method names stay valid as aliases (see [Legacy aliases](#legacy-aliases)). Wallets MAY keep serving them indefinitely.
- The canonical `chia_*` shapes follow Sage's current methods. Sage needs only the changes listed in [Changes for existing wallets](#changes-for-existing-wallets) to conform.
- The reference wallet needs the CHIP-0002 methods and the canonical `chia_*` methods added alongside its existing ones.
- CHIP-0002 injected providers (`window.chia`) are unaffected. This CHIP reuses their method semantics.

## Rationale

- **Build on CHIP-0002 rather than the reference wallet's RPC.** CHIP-0002 is already final and works at the coin level, so any dApp can build any spend. The reference wallet's RPC surface (93 methods, many tied to its internal wallet IDs) is too large and too tied to one implementation to standardize.
- **A few asset-level helpers on top.** Most dApps only need offers, balances and sends. Making each of them build coin spends would add risk and code. The helpers use asset IDs, not wallet-internal IDs, so they mean the same thing in every wallet.
- **Sage's shapes as the canonical ones.** They are asset-ID based, support offer expiry and partial offers, and are already used in production by Sage dApps.
- **Amounts as decimal strings.** JSON numbers can't carry values above 2^53 − 1 exactly. Strings are unambiguous in every language.
- **CHIP-0002 error codes.** They already exist for this exact interface. Reusing them avoids a third convention.
- **Request IDs instead of exactly-once transports.** Transports differ in delivery guarantees. A request ID the wallet remembers works on all of them, and lets a dApp ask about the outcome after a lost reply.
- **Transport-neutral.** WalletConnect's relay is one transport among several. The same profile works over AspenLink, injected providers and local connections.

## Specification

### Transport bindings

#### WalletConnect v2

- **Namespace:** `chia`.
- **Chains:** CAIP-2 IDs, `chia:mainnet` and `chia:testnet11`. A wallet MUST reject a proposal whose chains it can't serve.
- **Accounts:** `chia:<network>:<fingerprint>`, where `<fingerprint>` is the decimal key fingerprint. A session is bound to one account.
- **Methods:** a dApp SHOULD propose every method in `optionalNamespaces` and leave `requiredNamespaces` empty. A wallet MUST approve only the proposed optional methods it implements. If an older dApp lists methods as required, the wallet MAY approve them even if it doesn't implement them, since WalletConnect refuses an approval that leaves one out. It MUST then answer 4004 when they are called.
- **Events:** a wallet MUST approve `accountChanged` and `chainChanged` when they are proposed, and MUST emit them as described in [Events](#events).
- **Session properties:** a wallet implementing this CHIP MUST set these WalletConnect `sessionProperties` when it approves:

  | Key | Value |
  |---|---|
  | `chia_profile` | Profile version, as a decimal string: `"1"` |
  | `chia_wallet` | JSON string: `{"name": "Sage", "version": "0.15.0"}` |
  | `chia_genesis` | Genesis challenge of the session's chain, 64 hex characters |

- **Fingerprint parameter:** under this profile, the wallet routes each request to the session's account. A dApp MUST NOT send a `fingerprint` parameter to a wallet that declares the profile.

#### AspenLink

- The handshake's `connect` result carries `"profiles": {"chia": 1}` alongside `wallet` and the granted `scopes`. Each Chia scope lists its methods, notifications and account, and its `capabilities` carry the features and the genesis challenge, as defined by the [AspenLink Profile Standard](../standards/profile-standard.md).
- Requests and events name their chain in a `scope` field (`chia:mainnet`).
- Errors carry this CHIP's codes in `code` and AspenLink's chain-neutral reason in `data.al`.
- Events travel as AspenLink notifications.
- Everything else in this CHIP applies unchanged.

#### Injected providers

An injected provider (`window.chia`) that implements this profile SHOULD expose the extension methods through `request({ method, params })` and set `chia.profile = 1`.

### Capability discovery

A dApp learns what a wallet supports from:

1. The methods granted in the session. A dApp MUST NOT call a method the session didn't grant. It SHOULD turn features on or off to match, and SHOULD tell the user which features are missing.
2. The profile version and wallet identity (WalletConnect `sessionProperties`, or the AspenLink handshake).
3. `chia_getCapabilities`, for limits the session can't express.

A dApp MUST NOT infer the wallet from error messages.

### Encoding

- **Amounts** (mojos, fees, counts of a CAT's smallest unit) are decimal strings in requests and results: `"1000000000000"`. A wallet MUST also accept a JSON integer up to 2^53 − 1 in requests. A wallet MUST return strings.
- **Asset IDs:**

  | Asset | Encoding |
  |---|---|
  | XCH | `null` |
  | CAT | 64 lowercase hex characters, no `0x` |
  | NFT | bech32m launcher ID, `nft1…` |
  | DID | `did:chia:1…` |
  | Option | bech32m, `option1…` |

  A wallet MUST accept `""` for XCH in requests, for compatibility, and MUST return `null`.
- **Timestamps** are Unix seconds, as JSON integers.
- **Keys:** `chia_*` parameters and results use camelCase. CHIP-0002 objects (coins, coin spends, spend bundles) keep CHIP-0002's snake_case field names.
- **Hex** values are lowercase without `0x`. Wallets MUST accept an optional `0x` prefix in requests.

### Errors

Errors are JSON-RPC error objects: `{ "code": <integer>, "message": <string>, "data"?: <object> }`. `message` is for people and MAY change between versions. dApps MUST branch on `code` and `data.reason`, never on `message`.

| Code | Name | When |
|---|---|---|
| 4000 | InvalidParams | Parameters don't match the method's schema |
| 4001 | Unauthorized | The method wasn't granted in this session |
| 4002 | UserRejected | The user declined |
| 4003 | SpendableBalanceExceeded | Not enough spendable balance |
| 4004 | MethodNotFound | The wallet doesn't implement the method |
| 4005 | NoSecretKey | The wallet can't sign (watch-only or cold wallet) |
| 4029 | LimitExceeded | Too many pending requests, or a rate limit |
| 4030 | RequestExpired | The request, or the offer it would create, expired before approval |
| 4031 | PayloadTooLarge | The request or its result is too large for the transport |
| 4033 | AccountUnavailable | The session's account is no longer the wallet's active account |
| 4034 | ChainUnavailable | The session's chain is not the wallet's active chain |
| 4100 | SessionEnded | The session no longer exists |
| 4500 | WalletError | Any other failure. `data.reason` says more |

Codes 4000 to 4005 and 4029 are CHIP-0002's. `data.reason` is a short machine-readable string such as `not_found`, `already_cancelled` or `insufficient_fee`. Wallets MAY add reasons. dApps MUST treat unknown reasons as 4500.

### Events

| Event | Data | When |
|---|---|---|
| `accountChanged` | `{ "account": "chia:mainnet:<fingerprint>" }`, or `{}` when no account is active | The user switches, logs out of or locks the wallet |
| `chainChanged` | `{ "chainId": "chia:testnet11" }` | The wallet's active network changes |

After either event, a wallet MUST do one of two things. It can update the session to the new account or chain (WalletConnect `session_update`), or it can answer the session's requests with 4033 or 4034 until the user switches back. The wallet chooses, but it MUST emit the event either way.

Over WalletConnect, events are sent with `emitSessionEvent` on the session's chain. Injected providers use CHIP-0002's event names and pass CHIP-0002's chain ID form (`mainnet`) to `chainChanged` listeners.

### Request IDs

Any method whose approval class is `sign`, `spend` or `destructive` (see [Methods](#methods)) accepts an optional `requestId`: a string of 16 to 64 characters from `[A-Za-z0-9_-]`, unique per session.

- A wallet MUST remember the outcome of each request that carried a `requestId` for at least 24 hours.
- If the same `requestId` arrives again in the same session, the wallet MUST NOT prompt again. It MUST answer with the stored result or error. If the first request is still awaiting approval, it MUST answer with the first request's outcome once that is known.
- `chia_getRequestResult` returns the outcome without repeating the request.

A dApp SHOULD set `requestId` on every such request and SHOULD call `chia_getRequestResult` before retrying a request whose reply was lost.

### Limits and paging

- A wallet MUST answer a request it can't hold in memory or send back with 4031. It MUST NOT drop the request silently.
- Over WalletConnect, a dApp SHOULD keep each request under 60,000 bytes of serialized JSON. A wallet SHOULD keep each result under that size. Paged methods exist for this.
- Paged methods take `offset` (default 0) and `limit` (default and maximum given per method, never above 100) and return `total` when it is cheap to compute.
- A wallet MUST limit how many requests that need approval can wait at once per session (3 is recommended). Requests over the limit get 4029 without a prompt.

### Methods

Each method has an **approval class**. It tells the wallet when to ask the user, and tells the dApp what it may do on a retry.

| Class | Meaning | Prompt |
|---|---|---|
| `read` | Reads public or wallet-local state | No |
| `identity` | Reveals keys, addresses or contacts | Wallet policy |
| `sign` | Produces a signature | Yes |
| `spend` | Moves funds or locks coins | Yes |
| `destructive` | Cancels or deletes | Yes |

#### Core methods (CHIP-0002)

Parameters and results are as in CHIP-0002. Amount fields follow [Encoding](#encoding).

| Method | Class | Required |
|---|---|---|
| `chip0002_connect` | `read` | MUST |
| `chip0002_chainId` | `read` | MUST |
| `chip0002_getPublicKeys` | `identity` | MUST |
| `chip0002_filterUnlockedCoins` | `read` | MUST |
| `chip0002_getAssetCoins` | `read` | MUST |
| `chip0002_getAssetBalance` | `read` | MUST |
| `chip0002_signCoinSpends` | `sign` | MUST |
| `chip0002_signMessage` | `sign` | MUST |
| `chip0002_sendTransaction` | `spend` | MUST |
| `chip0002_walletSwitchChain` | `identity` | MAY |

`chip0002_getAssetBalance` MUST sum every coin of the asset, not one page of coins.

#### Extension methods

| Method | Class | Required |
|---|---|---|
| `chia_getCapabilities` | `read` | MUST |
| `chia_getAddress` | `identity` | MUST |
| `chia_getWalletBalances` | `read` | MUST |
| `chia_send` | `spend` | SHOULD |
| `chia_createOffer` | `spend` | SHOULD |
| `chia_takeOffer` | `spend` | SHOULD |
| `chia_cancelOffer` | `destructive` | SHOULD |
| `chia_getAllOffers` | `read`, or `identity` with `includeOfferData` | SHOULD |
| `chia_getOfferRecord` | `read`, or `identity` with `includeOfferData` | SHOULD |
| `chia_importOffer` | `spend` | MAY |
| `chia_createPartialOffer` | `spend` | MAY (CHIP-0052 wallets) |
| `chia_signMessageByAddress` | `sign` | SHOULD |
| `chia_getRequestResult` | `read` | MUST |

##### `chia_getCapabilities`

Params: none.

```json
{
  "profile": 1,
  "wallet": { "name": "Sage", "version": "0.15.0" },
  "chainId": "chia:mainnet",
  "methods": ["chip0002_getAssetCoins", "chia_createOffer"],
  "limits": { "maxRequestBytes": 60000, "maxPendingRequests": 3, "maxPageSize": 100 }
}
```

`methods` lists what the wallet implements, which can be more than the session was granted.

##### `chia_getAddress`

Params: none. Result: `{ "address": "xch1…" }`, a receive address of the session's account.

##### `chia_getWalletBalances`

| Param | Type | Notes |
|---|---|---|
| `assetIds` | `(string \| null)[]`, optional, at most 100 | Omitted: every asset the wallet holds |

Result: `{ "balances": [{ "assetId": null, "confirmed": "…", "spendable": "…" }] }`. Each balance sums every coin of the asset. Assets the wallet doesn't hold are returned with `"0"` balances.

##### `chia_send`

| Param | Type | Notes |
|---|---|---|
| `assetId` | string or `null`, optional | Omitted or `null`: XCH |
| `amount` | amount | |
| `address` | string | Recipient, `xch1…` |
| `fee` | amount, optional | |
| `memos` | `string[]`, optional | Hex |
| `requestId` | string, optional | |

Result: `{ "transactionId": "<64 hex>" }`.

##### `chia_createOffer`

| Param | Type | Notes |
|---|---|---|
| `offerAssets` | `AssetAmount[]` | What the wallet gives |
| `requestAssets` | `AssetAmount[]` | What the wallet receives |
| `fee` | amount, optional | |
| `expiresAt` | integer, optional | Unix seconds. The offer can't be taken after this time |
| `requestId` | string, optional | |

`AssetAmount` is `{ "assetId": string | null, "amount": amount, "hiddenPuzzleHash"?: string }`. `hiddenPuzzleHash` applies to revocable CATs.

Result: `{ "id": "<64 hex>", "offer": "offer1…" }`. `id` identifies the offer in later calls.

A wallet MUST check `expiresAt` when the user approves, not only when the request arrives, and answer 4030 if it has passed. A wallet MUST reject an unknown parameter with 4000, so that a misspelled `expiresAt` doesn't produce an offer that never expires.

##### `chia_takeOffer`

| Param | Type | Notes |
|---|---|---|
| `offer` | string | `offer1…` |
| `fee` | amount, optional | |
| `amount` | amount, optional | For a partial offer: how much of the requested asset to pay |
| `requestId` | string, optional | |

Result: `{ "id": "<64 hex>" }`, the ID of the transaction that takes the offer.

##### `chia_cancelOffer`

| Param | Type | Notes |
|---|---|---|
| `id` | string | From `chia_createOffer` or `chia_getAllOffers` |
| `fee` | amount, optional | |
| `offChain` | boolean, optional | `true`: forget the offer without spending its coins. Only safe for an offer never shared |
| `requestId` | string, optional | |

Result: `{}`. For a CHIP-0052 partial offer, an on-chain cancel claws back the coin. `offChain: true` MUST fail with 4000 and `data.reason` `partial_offer_locked`.

##### `chia_getAllOffers`

| Param | Type | Notes |
|---|---|---|
| `offset`, `limit` | integers, optional | Default limit 10, maximum 100 |
| `status` | `pending`, `active`, `completed`, `cancelled` or `expired`, optional | |
| `kind` | `normal` or `partial`, optional | |
| `sortMode` | `created` or `expiration`, optional | |
| `ascending` | boolean, optional | |
| `includeOfferData` | boolean, optional | `true` returns each signed offer string and requires approval |

Result: `{ "offers": OfferRecord[], "total": integer }`, newest first by default.

`OfferRecord`:

| Field | Type |
|---|---|
| `id` | string |
| `kind` | `normal` or `partial` |
| `status` | as above |
| `creationTimestamp` | integer |
| `expirationTimestamp`, `expirationHeight` | integer or `null` |
| `fee` | amount |
| `offered`, `requested` | `{ assetId, kind, name, ticker, precision, amount, royalty, royaltyBasisPoints, revocationAddress }[]` |
| `partial` | CHIP-0052 progress, or `null` |
| `offer` | string, only with `includeOfferData` |

##### `chia_getOfferRecord`

Params: `id` (string), `includeOfferData` (boolean, optional). Result: `OfferRecord`. An unknown `id` gets 4500 with `data.reason` `not_found`.

##### `chia_importOffer`

Params: `offer` (string). Result: `{ "id": "<64 hex>" }`. Saves the offer in the wallet. For a CHIP-0052 offer, this supplies its terms.

##### `chia_createPartialOffer`

| Param | Type | Notes |
|---|---|---|
| `offerAsset`, `requestAsset` | `AssetAmount` | |
| `minRequestAmount` | amount, optional | Smallest fill |
| `requiredFee` | amount, optional | Fee each taker must pay |
| `expiresAt` | integer, optional | |
| `fee` | amount, optional | For the transaction that locks the coin |
| `requestId` | string, optional | |

Result: `{ "id": "<64 hex>", "offer": "…", "transactionId": "<64 hex>" }`.

##### `chia_signMessageByAddress`

Params: `message` (string), `address` (string). Result: `{ "publicKey": "<hex>", "signature": "<hex>", "signingMode": "<string>" }`. The message is signed as in CHIP-0002 (`"Chia Signed Message"` prefix).

##### `chia_getRequestResult`

Params: `requestId` (string).

```json
{ "status": "completed", "result": { "id": "…", "offer": "offer1…" } }
```

`status` is one of `unknown` (never seen, or forgotten), `pending` (waiting for approval), `rejected`, `failed` (with `error`) or `completed` (with `result`).

### Legacy aliases

Wallets MAY serve these older names. They MUST NOT be used by new dApps against a wallet that declares the profile.

| Legacy method (reference wallet) | Canonical method | Notes |
|---|---|---|
| `chia_getCurrentAddress`, `chia_getNextAddress` | `chia_getAddress` | |
| `chia_getWalletBalance`, `chia_getWalletBalances` with `walletIds` | `chia_getWalletBalances` with `assetIds` | |
| `chia_sendTransaction`, `chia_spendCAT` | `chia_send` | Wallet ID becomes asset ID |
| `chia_createOfferForIds` | `chia_createOffer` | Wallet-ID map becomes `AssetAmount` lists |
| `chia_cancelOffer` with `tradeId` | `chia_cancelOffer` with `id` | |
| `chia_getOfferRecord` with `offerId` | `chia_getOfferRecord` with `id` | |
| `chia_pushTransactions`, `chia_pushTx` | `chip0002_sendTransaction` | |
| `chia_getNFTs` | none in version 1 | |

### Wallet requirements

- **Clear signing.** For `chip0002_signCoinSpends`, a wallet MUST show the user the net change to each of their assets that the spends would cause. It MUST say clearly when it can't decode a spend. For offers, it MUST show both sides and the fee.
- **Expiry.** A wallet MUST reject a request whose WalletConnect expiry, or whose `expiresAt`, has passed by the time the user approves.
- **Read-only wallets** MUST answer `sign` and `spend` methods with 4005 and SHOULD NOT prompt.
- **Origin.** A wallet MUST show the dApp's claimed URL on the approval screen. It MUST NOT call the URL verified unless the transport or an origin-assurance mechanism established it. The AspenLink injected and localhost paths do this, because the browser reports the origin. Verifying origin is out of scope for this CHIP.

### Changes for existing wallets

| Wallet | Changes to conform |
|---|---|
| Sage | Set `sessionProperties`. Use the codes in [Errors](#errors) instead of 4001 for every failure. Emit `accountChanged` and `chainChanged`. Return `null` for XCH everywhere. Return `transactionId` from `chia_send` and `signingMode` from `chia_signMessageByAddress`. Make `chip0002_getAssetBalance` sum every coin. Add `chia_getCapabilities`, `requestId` and `chia_getRequestResult` |
| Chia reference wallet | Add the CHIP-0002 methods and the extension methods (keeping the legacy names). Set `sessionProperties`. Emit events. Map its errors to this table (it uses 5000 for rejection today). Accept requests without `fingerprint` |

## Test Cases

A conformance suite, with JSON vectors and a scripted test dApp, will cover:

- Session approval: optional-only proposals, required methods the wallet lacks, `sessionProperties` present and well formed.
- Encoding: amounts above 2^53 − 1 round-trip exactly, `""` and `null` for XCH, `0x` prefixes.
- Errors: each code is produced by a scripted case (rejection, an unknown method, a method not granted, a watch-only wallet, too many pending requests, an expired offer, an oversized request).
- Events: switching account and network produces the event and the specified follow-up behaviour.
- Request IDs: a repeated `requestId` doesn't prompt twice. `chia_getRequestResult` reports each status.
- Paging: `chia_getAllOffers` and `chip0002_getAssetCoins` respect `limit` and report `total`.

The suite will live in the AspenLink repository (`conformance/`) and run against Sage, the reference wallet and the AspenLink SDK's mock wallet.

## Reference Implementation

- **Wallet:** Sage implements most of this profile today (`src/walletconnect/`). The changes are listed above.
- **dApp and wallet SDK:** the AspenLink SDK (planned) implements the profile on both sides, over WalletConnect v2 and AspenLink. It includes adapters for wallets that predate the profile.
- **dApp:** Timberswap uses the Sage subset in production.

## Security

- **Phishing.** A dApp's name, icon and URL are claims. Wallets must not present them as verified (see [Wallet requirements](#wallet-requirements)). The strongest defence against a malicious or compromised dApp is clear signing, because it doesn't depend on who sent the request.
- **Prompt flooding.** Limiting pending prompts per session stops a dApp from queuing many prompts in the hope that one is approved by mistake.
- **Offer data.** A signed offer string can be taken by anyone who has it. `includeOfferData` therefore requires approval.
- **Request IDs** are scoped to one session, so one dApp can't read another's results.
- **Account binding.** A session is bound to one account, so a dApp can't act on an account the user switches to unless the wallet deliberately updates the session.

## Additional Assets

- [WalletConnect survey](../research/walletconnect-survey.md): the implementations reviewed and the gaps found.
- [Origin assurance](../technical/origin-assurance.md): a possible extension for verifying where a dApp is served from.

## Copyright

Copyright and related rights waived via [CC0](https://creativecommons.org/publicdomain/zero/1.0/).
