# Dashboard and status page

Served by every AspenLink node. Admin view is password-protected; the status page is public and read-only (optional).

## Admin dashboard

### Top row (last 24 h, with comparison to the previous 24 h)
- Live connections (dapps / wallets)
- Pairing success rate
- Request delivery rate
- p50 / p95 response time
- Rejections (count, by reason)

### Charts
- **Pairing funnel:** QR shown → link opened → wallet approved → connected (from SDK events + node).
- **Requests over time:** published, delivered, answered, expired, by method.
- **Response latency:** p50/p95 over time; split by transport (relay, localhost, WebRTC, WalletConnect).
- **Failure attribution:** relay unreachable vs network vs wallet asleep vs user rejected vs expired.
- **Rejections by reason:** origin, rate limit, size, kind, version, token.
- **Versions in use:** wallet SDK and protocol versions, to decide when to raise `min_version`.
- **Wallets in use:** by wallet name from handshakes.

### Tables
- Recent errors (time, origin, error, transport). No content, keys or addresses.
- Origins (allowlisted and refused) with counts.

### Alerts
Webhook (Discord, Slack, ntfy) when delivery rate, latency or error rate crosses configured thresholds, and on node restarts.

## Public status page

- Uptime (90 days), current status.
- Median latency and delivery rate (7 days).
- Protocol versions accepted, access mode.
- Incident notes (manual).

Purpose: lets other dapps judge a relay before choosing it.

## Data and privacy

- Metrics are aggregates; raw per-event logs are kept at most 7 days (configurable).
- Never stored: message content (ciphertext only, deleted at expiry), chain addresses, IP addresses beyond rate-limit windows.
