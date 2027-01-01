# AspenLink node

An AspenLink node is a Nostr relay with a policy layer. It is built on [khatru](https://github.com/fiatjaf/khatru) (a Go relay framework with hooks), shipped as one Docker image, configured with one YAML file.

A node changes nothing in the Nostr protocol. Any Nostr relay can carry AspenLink traffic, and the SDKs work on public relays alone. A node adds: guaranteed storage until expiry, access control, cost limits, metrics and a dashboard. Nodes never talk to each other.

## Access modes

The setup docs and the config file MUST state plainly what each mode allows.

| | `access: allowlist` (default) | `access: public` |
|---|---|---|
| Browser connections | Only from sites in `allowed_origins` (checked on the WebSocket `Origin` header) | Any site |
| Wallet connections (no browser origin) | Allowed, but may only publish events p-tagged to a dapp session key that an allowlisted connection registered | Allowed |
| Event kinds | AspenLink kinds only | AspenLink kinds only |
| Limits | Always on | Always on |
| Typical use | A dapp's own node (e.g. Timberswap) | Community relays, relay-as-a-service public tier |

Notes:

- The `Origin` header is enforced by browsers, so other websites cannot use an allowlisted node. A non-browser script can forge it; limits bound the cost of that. Stronger option: `require_token: true`, where the dapp's backend issues short-lived signed tokens (NIP-42 `AUTH` or a query parameter) that the node verifies.
- "Registered" dapp keys: when an allowlisted connection subscribes for events p-tagged to a key, the node records that key for the session's lifetime (bounded by `max_expiration_seconds`).

## Configuration

```yaml
# aspenlink-node.yaml
name: "Timberswap relay"
public_url: "wss://relay.xch.nyc"

access: allowlist            # allowlist | public
allowed_origins:
  - https://timberswap.com
  - https://www.timberswap.com
require_token: false
token_issuer_pubkey: null    # hex pubkey whose signed tokens are accepted, if require_token

protocol:
  min_version: 1
  max_version: 1

limits:
  events_per_minute_per_ip: 120
  events_per_minute_per_key: 60
  connections_per_ip: 20
  max_event_bytes: 65536
  max_expiration_seconds: 900     # requests can't be stored longer than 15 minutes
  max_subscriptions_per_conn: 10

storage:
  path: /data/events.sqlite       # events are deleted at expiry
  max_bytes: 512MB

dashboard:
  enabled: true
  password_hash: "$argon2id$..."  # admin view
  public_status_page: true        # read-only uptime/latency/delivery page

metrics:
  prometheus: true                # /metrics
  client_events: true             # accept SDK funnel events at /events

alerts:
  webhook_url: null               # e.g. Discord/Slack/ntfy
  rules:
    delivery_rate_below: 0.95
    p95_response_seconds_above: 60
```

## NIP-11 information document

Served at the relay URL with `Accept: application/nostr+json`:

```json
{
  "name": "Timberswap relay",
  "software": "aspenlink-node",
  "version": "1.0.0",
  "supported_nips": [1, 11, 40, 42, 44],
  "limitation": {"max_message_length": 65536, "auth_required": false, "payment_required": false},
  "aspenlink": {"min_version": 1, "max_version": 1, "kinds": ["K_REQ","K_RES","K_EVT","K_ACK"], "access": "allowlist"}
}
```

## Metrics

Computed without decrypting anything, from event metadata (`kind`, `p`, `e`, `v`, timestamps):

| Metric | How |
|---|---|
| Live connections, by side (dapp/wallet) and origin | Connection table |
| Pairings started / completed | Link-key subscriptions vs `connect` responses |
| Requests published | `K_REQ` count |
| Requests delivered to a wallet | `K_REQ` matched to a live wallet subscription |
| Receipt latency | `K_ACK.created_at - K_REQ.created_at` via `e` tag |
| Response latency (p50/p95) | `K_RES` via `e` tag |
| Unanswered / expired requests | `K_REQ` with no `K_RES` by expiry |
| Rejections by reason | origin, rate, size, kind, version, token |
| SDK versions in use | `v` tag |
| Transport mix | SDK funnel events (relay vs direct) |

Exposed as Prometheus metrics at `/metrics`, and drawn by the built-in dashboard (see [../product/dashboard.md](../product/dashboard.md)).

## SDK funnel endpoint

`POST /events` accepts small JSON beacons from dapp SDKs (QR shown, link opened, paired, request sent, receipt, response, timeout, user rejected, transport used). Origin-checked like the WebSocket. No keys, addresses or payloads are sent.

## Multi-tenant mode (relay-as-a-service)

One process can serve many hostnames (`{name}.aspenlink.io`), each with its own config, storage namespace and metrics, routed by the `Host` header. Used by the hosted service; self-hosters run single-tenant.

Hostnames under `aspenlink.io`:

- The website is `www.aspenlink.io`; the bare `aspenlink.io` redirects there. The site sets no cookies on the parent domain, so customer subdomains can't read or set them.
- Reserved, never given to customers: `www`, `docs`, `api`, `status`, `dashboard`, `app`, `relay`, `relays`, `public`, `public-*`, `bootstrap`, `mail`, `admin`, `auth`, `login`, `help`, `support`, `blog`, `cdn`, `static`, `assets`, `dev`, `staging`, `test`, and names under 3 characters.
- Before the first customer subdomain is issued, add `aspenlink.io` to the [Public Suffix List](https://publicsuffix.org), as `github.io` is, so browsers treat each customer subdomain as a separate site.

## Operations

- Image: `ghcr.io/xch-nyc/aspenlink-node:<version>`; one volume at `/data`.
- Health: `GET /healthz` (process), `GET /readyz` (storage writable).
- Backups: not needed; data is short-lived by design.
- Upgrades: rolling; sessions survive because clients reconnect and catch up.
- Logs: structured JSON; no message content is ever logged (it is ciphertext anyway).
