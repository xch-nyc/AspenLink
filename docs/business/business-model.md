# Business model

## Positioning

AspenLink is open source first. Self-hosting is always free and fully featured. Revenue, if any, comes from **hosting convenience**, the Ghost / Plausible model: people pay so they don't have to run it.

## Plan

1. Run Timberswap's own node and public community relays on xch.nyc.
2. Build adoption (see [rollout-and-adoption.md](rollout-and-adoption.md)).
3. Launch relay-as-a-service only if other dapps ask for a hosted relay.

## Relay-as-a-service (future)

Customers get `{name}.aspenlink.io`, choose `allowlist` or `public`, and get the hosted dashboard. The node's multi-tenant mode is described in [relay-node.md](../technical/relay-node.md#multi-tenant-mode-relay-as-a-service).

### Value to the customer
- Live in a minute: no servers, TLS or upgrades.
- Hosted dashboard, alerts, public status page.
- Multi-region with failover; uptime guarantee on higher tiers.
- Custom domains, longer metrics retention.

### Tiers

Prices are not set.

| Tier | Includes |
|---|---|
| Free | Subdomain, either access mode, low rate limits, 7-day metrics |
| Pro | Higher limits, alerts, 90-day metrics, 2 regions |
| Business | Custom domain, uptime guarantee, priority support, long retention |

Payment in XCH or Chia stablecoins is an option.

### Costs
- One multi-tenant cluster; tenants are config entries routed by hostname. Infrastructure cost per tenant is cents.
- The real costs are support, on-call, billing and abuse handling for public tenants.

### Scale
Chia has dozens of dapps. A hosted service on Chia alone can fund public relays and maintenance, not more. Larger revenue depends on other chains adopting the protocol.

## Rules
- Never hold back features from the open-source node. Trust in the hosted service depends on it.
- Keep recommending a public backup relay, so a hosted outage never takes down a customer's users.
- Never store message content or keys.

## Funding the commons
- Public relays cost about $12 a month ([hosting and costs](hosting-and-costs.md)). The project's maintainers fund them at first.
- Later options: hosted-service revenue, grants (e.g. Chia ecosystem programs), sponsorship from wallet teams or dapps.
