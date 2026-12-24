# Changelog

## Unreleased

- **Feature Parity Update (6 Clean-Room Additions, Zero External Libraries):**
  - **Floating Single-Icon Spell HUD (`Core\HudFrame.lua`):** Optional movable, click-through-when-locked HUD displaying the next recommended spell (using your chosen glow style, color, shimmer mix, and OOR pulsing), cooldown spiral, hotkey text, active mode badge (`ST` / `x3` / `CD-ONLY`), and up to 3 prioritized secondary side icons (`INT` → `DEF` → `CD` → `TRK` → `USE`), plus `Disable Bar Glows (HUD Only)`.
  - **Force Single-Target & Target Count Override:** Toggle single-target mode (`/rg st`) or fix target count `1–10` (`/rg targets <auto|1-10>`) directly from Options or via native WoW Key Bindings (`Bindings.xml`: `ESC → Key Bindings → RotaGlow`).
  - **Automatic Interrupt Detection:** Secret-safe `UnitCastingInfo` / `UnitChannelInfo` target castbar watcher with instant event-driven evaluation across all interrupt classes, customizable Electric Cyan `Interrupt` smart color, and `ctx.CanInterrupt()`.
  - **On-Use Trinkets & Combat Consumables:** Ready on-use trinket highlighting (slots `13`/`14`, including `/use 13` and `/use 14` macros) and curated combat consumables (`hp < 35%`, `mana < 35%`, Rogue Thistle Tea, Warrior Mighty Rage, offensive potions) checked O(bar items) only, plus `ctx.GlowItem(itemId, enable)`.
  - **Granular Controls & Modes:** Split `Offensive Cooldown Glows`, `Defensive Glows`, `Auto-Interrupt Highlights`, `On-Use Trinkets`, `Combat Consumables`, plus `CD-Only Mode` (`/rg cdonly`) and `Combat-Only Mode` (`/rg combat`).
  - **Built-in Spell, Aura & Item ID Tooltips (`Core\TooltipID.lua`):** Secret-safe, deduplicated `TooltipDataProcessor` post-call ID display (with legacy fallback) toggleable in Options or `/rg tooltip on|off`.
  - **2-Tab Blizzard Options UI (`Core\Options.lua`):** Reorganized into `Visuals & Glow` (with symmetrical 4×2 8-color swatch grid) and `Combat, HUD & Tools` tabs with zero vertical overflow.
  - Added `Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.` headers across all modified and new core modules.
- **Phase 5 — Deep Self-Audit & Polish:**
  - Pre-built O(1) rank-agnostic class lookup tables (`durationByName`, `dotByName`, `shortBuffByName`, `playerScopedByName`) on module load so every Classic/Forever spell rank resolves durations, DoT colors, and stacks accurately without scanning tables.
  - Added cached macro body token matching (`GetButtonsMatchingTokens`) in `Core\ActionBars.lua` so `/use Spellstone` / `/use Instant Poison` macros receive orange Weapon Buff reminders.
  - Updated `IsOverlayOutOfRange` to resolve highest known spell rank before calling `C_Spell.IsSpellInRange`, and replaced nested ternary expression in `UpdateMissingBuffGlows` with explicit branching.
  - Added live `aura.applications` stack reading out of combat, cast-fallback stack tracking for `shortBuffs` (e.g. Arcane Blast / Hot Streak / Maelstrom Weapon), immediate dead-target timer cleanup, and post-combat stale timer pruning (`> 60s`) in `Core\CombatEngine.lua`.
- **Phase 3 — Sandboxed Custom Rotation Editor & Import/Export (`Core\CustomSandbox.lua`):**
  - Added strict whitelist Lua 5.1 sandbox (no `_G`, no unsafe WoW APIs) supporting both `ctx.Method()` and MaxDps-style `MaxDps.Method()` rotation formulas.
  - Added `/rg custom` (and `Custom Rotation Editor...` button in Options) with scrollable multiline editor, `Save & Apply`, `Template`, `Use Built-In`, live compile validation, and pure-Lua `RG1:...` checksummed Import/Export modal.
  - Added `ctx.GetShapeshiftForm()`, `ctx.IsStealthed()`, and `ctx.HealthPercent(unit)` helpers to `Core\CombatEngine.lua`.
- **Phase 4 — All 9 `LoadOnDemand` WoW: Forever Class Modules:**
  - Added `RotaGlow_Druid`, `RotaGlow_Hunter`, `RotaGlow_Mage`, `RotaGlow_Paladin`, `RotaGlow_Priest`, `RotaGlow_Rogue`, and `RotaGlow_Shaman` (joining `RotaGlow_Warlock` and `RotaGlow_Warrior`), each carrying only its own Forever spell durations and clean 3-spec priorities.
  - Updated `.pkgmeta` `move-folders:` for all 9 `LoadOnDemand` modules.
- Switched license to **Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.**
- Implemented **Core Engine** (`Core\Init.lua`, `Core\ActionBars.lua`, `Core\GlowEngine.lua`, `Core\CombatEngine.lua`, `Core\Options.lua`) — pure Lua 5.1, zero external libraries:
  - Universal cached Action Bar & SpellBook scanner supporting Blizzard UI, ElvUI, Bartender4, Dominos, ButtonForge, SVUI_ActionBars, SyncUI, LUI, DiabolicUI, AzeriteUI, Neuron, KkthnxUI, and any `LibActionButton-1.0*` addon via passive runtime discovery (no bundled libraries), plus `RotaGlowAPI:RegisterActionButton(btn)`.
  - GPU Glow Engine with 10 styles (`circling`, `clean`, `breathing`, `classic`, `brackets`, `pixel`, `ring`, `solid`, `starburst` with 3 independent `AnimationGroup`s, `shimmer`), mixable Shimmer Sweep Overlay, 7 customizable Smart & OOR colors, 1-frame FlipBook OOR guard, Missing Self-Buff & Weapon Buff reminders (all 9 classes), and public `_G.RotaGlowAPI`.
  - Secret-safe Forever `16001` `CombatEngine` using ONLY the active class module's durations (`C_CooldownViewer` + cast timers with automatic target-switch/death cleanup, duration-object CD checks, `Power`, `Stacks`, `SmartAoe`, `Near`, `Starved`, `IsTotemActive`, MaxDps-compatible formula context `ctx`).
  - Native Blizzard Options panel (`ESC → Options → AddOns → RotaGlow`) with live preview (including OOR pulse), `Preview on Bars (5s)`, 7 color swatches, Glow Scale, and Update Interval sliders.
- Added first two `LoadOnDemand` class modules:
  - `RotaGlow_Warlock` (Affliction, Demonology, Destruction + Warlock-only Forever durations)
  - `RotaGlow_Warrior` (Arms, Fury, Protection + Warrior-only Forever durations)
- Updated `.pkgmeta` `move-folders:` for `RotaGlow_Warlock` and `RotaGlow_Warrior`.
- Initial repository scaffold for **RotaGlow** (WoW: Forever `16001`).
