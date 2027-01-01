# Risks

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Wallet teams decline or stall integration | Low (the project writes the PRs) | High | Feature-flagged PRs, stability gates met first, public reliability data, minimal maintenance burden |
| AspenLink is less reliable than promised | Medium | High | Soak tests, staged rollout, WalletConnect fallback, dashboard catches regressions early |
| Mobile OS kills wallets in background; requests feel slow | High | Medium | Stored messages + catch-up; receipts; later push wake-ups via wallet vendors' push services |
| Public Nostr relays churn, rate-limit or vanish | High (see notes below) | Low | Own and community nodes; SDK health scoring; bootstrap list refreshed per release |
| Nostr ecosystem shrinks | Medium | Low | AspenLink depends on the protocol and open-source relay software, not on Nostr's social network; its own nodes keep working |
| Payload size limits break large spend bundles | Medium | Medium | Compression + chunking; tests with real multi-CAT swaps |
| Security flaw in core crate | Low | Critical | External review, fuzzing, disclosure policy, versions gate (`minv`, node `min_version`) |
| Abuse of public relays drives cost | Medium | Low | Kind filter, rate/size/expiry limits; worst case a few dollars |
| Few maintainers | High | High | Docs-first, conformance suite, invite wallet teams as co-maintainers and CHIP co-authors |
| Centralization on xch.nyc relays | Medium | Medium | Recruit community operators; diverse bootstrap list; zero-node mode always works |

## Nostr relay network notes

- Nostr relays answering monitors: ~787 (Jul 2024) → ~1,119–1,139 (Sep 2026). Churn is rising: about 56% of the July 2024 relays had gone quiet by Sep 2026. [nostr.co.uk](https://nostr.co.uk/news/is-the-nostr-relay-network-shrinking/)
- 2023 study: about half of relays up > 99% of the time; large relays have far fewer long outages. [arXiv 2402.05709](https://arxiv.org/html/2402.05709v2)
- Free-relay funding is weak; paid relays are a minority. [HOGE Wire](https://hoge.gg/lightning-network-nostr-relay-economics/)
