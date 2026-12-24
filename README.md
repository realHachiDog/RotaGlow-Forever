# RotaGlow

A lightweight, **zero-library**, modular rotation helper and GPU-accelerated action bar glow engine built exclusively for **World of Warcraft: Forever (`16001`)**.

Instead of shipping multi-expansion frameworks, heavy external libraries, or massive 30,000-spell tables, **RotaGlow** loads only what your character actually needs via tiny `LoadOnDemand` class modules.

---

## Highlights

- **Zero External Libraries** — Pure Lua 5.1 & native WoW: Forever (`16001`) APIs only. No Ace3, no StdUi, no LibRangeCheck.
- **True `LoadOnDemand` Class Modules** — Only your active character's class module is loaded, containing just that class's Forever spell IDs, durations, and clean priority logic.
- **Built-in GPU Glow Engine** — 10 customizable glow styles (`circling`, `clean`, `breathing`, `classic`, `brackets`, `pixel`, `ring`, `solid`, `starburst`, `shimmer`), mixable Shimmer Sweep overlay, and 7 customizable Smart & Out-of-Range colors with live preview.
- **Missing Self-Buff & Weapon Buff Reminders** — Class buffs across all 9 classes, plus Spellstone / Firestone, Shaman imbues, and Rogue MH/OH poisons.
- **Secret-Safe for WoW: Forever (`16001`)** — Built from day one around Forever's `secret` value rules, `C_CooldownViewer`, duration objects, and automatic target-death/switch cleanup.
- **MaxDps-Compatible Formula Context** — Spec functions receive a clean `ctx` supporting familiar helpers (`IsTrackedAuraActive`, `IsSpellOnCooldown`, `Power`, `Stacks`, `SmartAoe`, `Near`, `Starved`, `IsTotemActive`, `Spells[id]`).
- **Public API (`_G.RotaGlowAPI`)** — Other addons and WeakAuras can reuse all glow styles, shimmer mix, smart colors, and out-of-range detection.

## Supported Action Bars (Zero Bundled Libraries)

- **Blizzard UI** (including Override Action Bar)
- **ElvUI**, **Bartender4**, **Dominos**, **ButtonForge**
- **SuperVillain UI (`SVUI_ActionBars`)**, **SyncUI**, **LUI**, **DiabolicUI**, **AzeriteUI**, **Neuron**
- **KkthnxUI** and **any `LibActionButton-1.0*` addon** via passive runtime auto-discovery
- Custom bars via `RotaGlowAPI:RegisterActionButton(button)`

---

## Status

**Alpha (`v0.1.0`)** — Core engine, Blizzard Options panel, sandboxed Custom Rotation Editor (`RG1:` Import/Export), and all **9 `LoadOnDemand` class modules** (`Druid`, `Hunter`, `Mage`, `Paladin`, `Priest`, `Rogue`, `Shaman`, `Warlock`, `Warrior`) are implemented and ready for live testing.

## Slash Commands

| Command | Description |
| --- | --- |
| `/rg` or `/rg status` | Show active class/spec, module, and settings summary |
| `/rg options` | Open **ESC → Options → AddOns → RotaGlow** |
| `/rg on` \| `off` | Enable or disable rotation highlights |
| `/rg style <name>` | Switch glow style (`circling`, `clean`, `breathing`, `classic`, `brackets`, `pixel`, `ring`, `solid`, `starburst`, `shimmer`) |
| `/rg color smart\|class` | Switch color mode |
| `/rg scale <0.8-2.0>` | Adjust glow scale (default `1.45`) |
| `/rg interval <0.05-0.50>` | Adjust rotation tick interval (default `0.15s`) |
| `/rg flash on\|off` | Toggle start flash for `circling` |
| `/rg shimmer on\|off` | Toggle mixable Shimmer Sweep Overlay |
| `/rg buffs on\|off` | Toggle Missing Self-Buff Reminders |
| `/rg weapon on\|off` | Toggle Missing Weapon Buff Reminders |
| `/rg range on\|off` | Toggle Out-of-Range Indicator |
| `/rg target on\|off` | Toggle Only Show With Enemy Target |
| `/rg secondary on\|off` | Toggle Cooldown / Defensive / Interrupt highlights |
| `/rg custom` | Open the sandboxed Custom Rotation Editor (`RG1:` Import/Export) |
| `/rg preview` | Preview current style on up to 5 visible bar buttons for 5s |
| `/rg debug` | Print module, spellbook, bar cache, aura, and weapon imbue diagnostics |

## Community & Support

Have ideas, feedback, or want to join beta testing?
**[Join our Discord](https://discord.gg/VtCWJR33hV)**

## License

Copyright (c) 2026 Hachi (realHachiDog) — All Rights Reserved (see [LICENSE](LICENSE)).
