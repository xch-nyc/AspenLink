# Origin assurance (optional extension)

Status: **Design note**. Not part of protocol v1.

## The question

When a wallet shows "timberswap.com wants to sign", is the page the user is looking at really served from timberswap.com?

WalletConnect Verify answers it by checking the domain against the list registered on the dApp's own Reown project. AspenLink has no central registry, so it needs a different answer. This note describes what one takes.

## Why it's hard

Only the user's browser knows the true origin of the page. Every check that relies on the dApp's servers or a relay can be defeated by a proxy. An attacker can load the real site as an ordinary visitor, obtain whatever it issues (a session key, a certificate, a node attestation), and drive the session from a phishing page through their own server. The wallet then sees a perfectly valid "timberswap.com" session that the attacker controls.

So assurance comes in levels, and the wallet must show which one it has.

## Levels

| Level | Established by | Proves | Defeats |
|---|---|---|---|
| 0: Claimed | The dApp's `name`, `url` and `icon` in the pairing link | Nothing | Nothing |
| 1: Domain-linked | The domain publishes its identity keys. The session key is signed by one of them. | The session key was issued by that domain's infrastructure | Copying a dApp's name and icon. Sessions from a domain that hasn't published keys |
| 2: Browser-attested | The browser reports the origin to the wallet | The page is served from that origin | Proxy phishing as well |

### Level 1: domain-linked

1. The domain serves `https://<domain>/.well-known/aspenlink.json`:

   ```json
   {
     "keys": [{ "pubkey": "<hex>", "alg": "schnorr-secp256k1", "notAfter": 1798761600 }],
     "name": "Timberswap",
     "icon": "https://timberswap.com/icon.png"
   }
   ```

2. When pairing, the dApp asks its own backend, or its own allowlist-mode AspenLink node, to sign `{domain, sessionPubkey, linkSecretHash, exp}`. The node is a natural signer, because the operator runs it and it sees the browser's `Origin` header. The signature goes in the pairing link.
3. The wallet fetches the well-known file itself, over HTTPS (never through the dApp), and checks the signature and the expiry.
4. The wallet remembers the key per domain (trust on first use). If a later pairing for the same domain is signed by an unknown key, the wallet warns.

Limits: an attacker using the real site as a client can still obtain a signed key. Level 1 must therefore be shown as "domain-linked", never as "verified". It is still useful: it stops cheap impersonation, and a compromised key can be revoked by removing it from the file.

### Level 2: browser-attested

The browser sets the origin, and pages can't forge it, so these paths give real assurance:

| Path | How the wallet learns the origin | Availability |
|---|---|---|
| Injected provider / extension | The browser tells the extension which page called it | Direct path 0 ([transports.md](transports.md)) |
| Localhost direct path | The browser sets the `Origin` header on the WebSocket to `127.0.0.1` | Direct path 1, desktop wallets |
| Passkey hybrid (WebAuthn) | The browser enforces the WebAuthn relying-party ID. The phone wallet acts as the authenticator over the hybrid (QR + Bluetooth) flow and receives that ID. | Possible on recent iOS and Android, which allow third-party passkey providers. Heavy to build |

The first two come free with AspenLink's direct paths: when a session runs over them, the wallet can show "verified by your browser". Phone-to-desktop QR sessions are the hard case. Passkey hybrid is the only known browser-enforced option.

## What matters more than origin

A correct origin doesn't help when the real site's frontend is compromised (DNS hijack, a poisoned dependency), and that is how most wallet drains happen. The strongest defence is **clear signing**: the wallet decodes what is being signed and shows the user's net asset changes. The [draft CHIP](../chips/chip-draft-wallet-connection-profile.md) makes this a wallet requirement for `chip0002_signCoinSpends`.

## Path

1. **v1:** wallets show level 0 as "claims to be <url>", and show level 2 whenever the injected or localhost path is in use. No protocol change is needed, only wallet SDK behaviour.
2. **Extension:** an optional `attestation` field in the handshake. It carries level 1 (signed by the operator's allowlist node, or the dApp's backend), with the well-known file format above.
3. **Research:** a passkey hybrid prototype with Sage mobile.
