-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow_Rogue - LoadOnDemand Rogue module (WoW: Forever 16001)

local RG = _G.RotaGlow
if not RG then return end

local ROGUE = {
    starvedSpell = 1752, -- Sinister Strike
    specNames = {
        [1] = "Assassination",
        [2] = "Combat / Outlaw",
        [3] = "Subtlety",
    },
    durations = {
        [5171]    = 21, -- Slice and Dice
        [1310703] = 6,  -- Venom (Forever)
        [1943]    = 16, -- Rupture
        [703]     = 18, -- Garrote
        [13750]   = 15, -- Adrenaline Rush
        [1325758] = 10, -- Death Mark (Forever)
    },
    dots = {
        [1310703] = true,
        [1943]    = true,
        [703]     = true,
    },
    shortBuffs = {
        [5171]    = 21,
        [13750]   = 15,
        [1325758] = 10,
    },
    playerScoped = {
        [5171]    = true,
        [13750]   = true,
        [1325758] = true,
    },
    specs = {},
}

local function EvaluateRogue(ctx, spec)
    local cp = ctx.Power("combo_points")

    if ctx.IsStealthed() then
        if spec == 3 and not ctx.IsSpellOnCooldown(14183, true) then
            ctx.GlowCooldown(14183, true) -- Premeditation
        end
        if spec == 3 and not ctx.IsSpellOnCooldown(8676, true) then return 8676 end -- Ambush
        if not ctx.IsSpellOnCooldown(1833, true) then return 1833 end               -- Cheap Shot
        if not ctx.IsSpellOnCooldown(703, true) then return 703 end                 -- Garrote
    end

    if spec == 1 and not ctx.IsSpellOnCooldown(14177, true) then
        ctx.GlowCooldown(14177, true) -- Cold Blood
    elseif spec == 2 and not ctx.IsSpellOnCooldown(13750, true) then
        ctx.GlowCooldown(13750, true) -- Adrenaline Rush
    end
    if ctx.HasSpell(1325758) and not ctx.IsSpellOnCooldown(1325758, true) then
        ctx.GlowCooldown(1325758, true) -- Death Mark (Forever)
    end

    if cp >= 1 and not ctx.IsTrackedAuraActive(5171) and not ctx.IsSpellOnCooldown(5171, true) then
        return 5171 -- Slice and Dice
    end
    if not ctx.IsTrackedAuraActive(1310703) and (spec ~= 3 or cp <= 3) then
        if ctx.HasSpell(1329283) and not ctx.IsSpellOnCooldown(1329283, true) then return 1329283 end -- Shank (Forever)
        if not ctx.IsSpellOnCooldown(1329549, true) then return 1329549 end                           -- Shank (alt)
    end
    if cp >= 4 then
        if spec == 3 and (ctx.IsBossOrElite() or ctx.TimeToDie() >= 10) and not ctx.IsTrackedAuraActive(1943) and not ctx.IsSpellOnCooldown(1943, true) then
            return 1943 -- Rupture
        end
        if not ctx.IsSpellOnCooldown(2098, true) then return 2098 end -- Eviscerate
    end

    if spec == 1 and not ctx.IsSpellOnCooldown(399956, true) then return 399956 end -- Mutilate
    if spec == 3 and not ctx.IsSpellOnCooldown(16511, true) then return 16511 end   -- Hemorrhage
    if not ctx.IsSpellOnCooldown(1752, true) then return 1752 end                   -- Sinister Strike
    return nil
end

ROGUE.specs[1] = function(ctx) return EvaluateRogue(ctx, 1) end
ROGUE.specs[2] = function(ctx) return EvaluateRogue(ctx, 2) end
ROGUE.specs[3] = function(ctx) return EvaluateRogue(ctx, 3) end

RG:RegisterClass("ROGUE", ROGUE)
