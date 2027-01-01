# Hosting and costs

Prices are approximate (late 2026) and change. Re-check before buying.

## Reference deployment: Fly.io, about $12 / month for three nodes

| Node | Access | Region | Size | Approx. monthly |
|---|---|---|---|---|
| `relay.xch.nyc` | allowlist (Timberswap) | Ashburn (`iad`) | shared-cpu-1x, 512 MB, 1 GB volume | ~$3.85 |
| `public-us.xch.nyc` | public | Secaucus (`ewr`) | same | ~$3.85 |
| `public-eu.xch.nyc` | public | Amsterdam / Frankfurt | same | ~$3.85 |
| Bandwidth | | | a few GB / month at $0.02/GB | < $1 |

Fly.io: shared-cpu-1x $2.19 (256 MB) / $3.69 (512 MB) per month; shared IPv4 free, dedicated IPv4 $2/month; outbound $0.02/GB in North America and Europe ([temps.sh](https://temps.sh/blog/fly-io-pricing-2026)).

Why Fly.io: one Docker image deployed to any region with one command; automatic TLS for `*.xch.nyc`; restarts on crash; WebSockets work out of the box.

**Provider independence:** with all nodes on Fly.io, a Fly-wide outage takes them all down. Option: run `public-eu` on a second provider (a small Vultr or DigitalOcean plan, typically ~$5–6). Public Nostr backups in the SDK cover outages either way.

## Other providers

| Provider | Smallest relevant plan (US) | Notes |
|---|---|---|
| Hetzner | CPX11 2 vCPU / 2 GB: $20.49 | ([RemarkableCloud](https://remarkablecloud.com/blog/hetzner-alternatives/)) |
| DigitalOcean | 2 vCPU / 4 GB: $24 | Oversized for a relay |
| Vultr | 2 vCPU / 4 GB: $20 | Oversized for a relay |
| Akamai (Linode) | 2 vCPU / 4 GB: $24 | Oversized for a relay |
| Cloudflare Workers + Durable Objects | ~$5 base + usage | Near-zero ops, but needs a separate node implementation |

## Capacity

Wallet messages are a few KB. A single small machine handles thousands of concurrent WebSockets; Chia dapp traffic is far below that. Scale by adding nodes in more regions, not bigger machines.

## Ongoing cost summary

| Item | Monthly |
|---|---|
| Three nodes | ~$12 |
| Monitoring (built-in dashboard) | $0 |
| Total | **~$12** |
