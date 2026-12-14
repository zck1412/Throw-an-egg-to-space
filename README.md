# Zck Hub — Throw An Egg Into Space

Automated hub script for **Throw An Egg Into Space** (`PlaceId: 128516664027669`), built with the **Zck Hub macOS Translucent Glass** UI (`ZckHubUI`).

## Quick Start

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/zck1412/Throw-an-egg-to-space/refs/heads/main/ThrowAnEggIntoSpace.luau"))()
```

## Features
- **Auto Toss (`🥚`):** Configurable meter power (`t`), Lucky Throw support, interval, and safe `Tossing` guard.
- **Cycle (`⏱️`):** Automatic `Toss -> Train -> Upgrade Pause -> Repeat` loop when both Auto Toss and Auto Train are enabled.
- **Train & Upgrades (`💪`):** 2-step Curl bench entry with anti-ragdoll, `Auto Click ×2 Bubble`, `Auto Upgrade Bench`, `Auto Upgrade Pen Slots` (Cash-only), and `Auto Buy Newest Trail`.
- **Pets & Rewards (`🐾`):** `Auto Equip Best Pets`, `Auto Sell Weak Pets` (Keep Top N + Protect Mutated/Favs), `Auto Claim Index`, `Auto Claim Daily Quests`, `Auto Claim Playtime Gifts`, `Auto Claim Advent`.
- **Settings (`⚙️`):** `Anti-AFK`, `Block Promo Popups`, `WalkSpeed`, `Glass Transparency`.

## Structure
- `ThrowAnEggIntoSpace.luau` — Standalone bundled script
- `src/main.luau` — Modular hub source
- `scripts/build.ps1` — Bundles `ZckHubUI` + `src/main.luau`
