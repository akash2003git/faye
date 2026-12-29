# FAYE

> *"See you, space cowboy."* — Custom GTA VI PC Native port built exclusively for **i7-11800H + RTX 3060 Laptop (6 GB VRAM, ReBAR ON) + 16 GB RAM**, targeting **locked 30 FPS with Xbox Series S visual parity** at `1080p SDR`.

## Architecture
- **Base:** Tequila `v0.8.2` (`dc9231d5`) — **PC Native (`native/`) + CLI (`apps/larp`) only**.
- **Stripped:** Tauri v2 / WebView2 / Node.js GUI launcher, Linux packaging, Discord RPC.
- **Planned Cherry-Picks:**
  - **6 GB VRAM Survival:** Prosecco-Gated (`Wave D2.7.4` 5-tier WDDM residency, closed-loop `SpillGuard`, `gone` heap recycling, async COM drops, `16 MiB` over-budget file heaps, `1,904 MiB` low-VA `SECOND`), AMER (`SetVideoMemoryReservation`), Darner (`stale.rs` leaked RT demotion, `8 MiB` texture heap option), J-BOX (`steady_areas.rs`, `trim.rs`).
  - **Zero-Loss GPU/CPU & Pacing:** J-BOX (`meshtrim.rs`, `hand_over.rs`, CPU scheduler suite), AMER (`hiwait.rs` 400 µs pacer, `corepolicy.rs` D3D EcoQoS isolation, `menucap.rs`), Darner (`tile_balance.rs`).
  - **Series S+ Visuals:** Tequila `v0.8.2` (`16x` static+dynamic AF, `csm_tuning.rs`, `steady_reflections.rs`, `tree_fade.rs`, `288` shaders) + Prosecco-Gated (`BEER + REBLUR` NRD v4.18.0) + Darner (`hair_shadow.rs`, `strands.rs`).

See [SPEC.md](SPEC.md) for the full phased engineering specification, visual parity contract, and verification criteria, and [PROGRESS.md](PROGRESS.md) for the live phase-by-phase proof-of-work & benchmark ledger.

## License & Attribution
Licensed under **GPL-3.0-or-later**. Full upstream credits to Tequila, Prosecco-Gated, J-BOX, Darner, AMER, LMB, Hustler, and upstream LARP are preserved in [ATTRIBUTION.md](ATTRIBUTION.md).
