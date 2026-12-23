# RotaGlow

A lightweight, **zero-library**, modular rotation helper and GPU-accelerated action bar glow engine built exclusively for **World of Warcraft: Forever (`16001`)**.

Instead of shipping multi-expansion frameworks, heavy external libraries, or massive 30,000-spell tables, **RotaGlow** loads only what your character actually needs via tiny `LoadOnDemand` class modules.

---

## Planned Highlights

- **Zero External Libraries** — Pure Lua 5.1 & native WoW: Forever (`16001`) APIs only. No Ace3, no StdUi, no LibRangeCheck.
- **True `LoadOnDemand` Class Modules** — Only your active character's class module is loaded, containing just that class's Forever spell IDs, durations, and clean priority logic.
- **Built-in GPU Glow Engine** — 10 customizable glow styles (`circling`, `clean`, `breathing`, `classic`, `brackets`, `pixel`, `ring`, `solid`, `starburst`, `shimmer`), mixable Shimmer Sweep overlay, and 7 customizable Smart & Out-of-Range colors with live preview.
- **Missing Self-Buff & Weapon Buff Reminders** — Class buffs across all 9 classes, plus Spellstone / Firestone, Shaman imbues, and Rogue MH/OH poisons.
- **Custom Rotation Sandbox & Import/Export** — Write, override, or share rotations (compatible with common MaxDps-style helper conventions) safely right inside the addon.
- **Secret-Safe for WoW: Forever (`16001`)** — Built from day one around Forever's `secret` value rules, `C_CooldownViewer`, and duration objects.

---

## Status

**Early Development (`v0.1.0` scaffold)** — Core engine and `LoadOnDemand` class modules are in active development.

## Community & Support

Have ideas, feedback, or want to join beta testing?
**[Join our Discord](https://discord.gg/VtCWJR33hV)**

## License

GNU General Public License v3.0 — see [LICENSE](LICENSE).
