-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow_Hunter - LoadOnDemand Hunter module (WoW: Forever 16001)

local RG = _G.RotaGlow
if not RG then return end

local HUNTER = {
    starvedSpell = 2973, -- Raptor Strike
    specNames = {
        [1] = "Beast Mastery",
        [2] = "Marksmanship",
        [3] = "Survival",
    },
    durations = {
        [1978]    = 15,  -- Serpent Sting
        [1130]    = 120, -- Hunter's Mark
        [1310687] = 10,  -- Sniper Shot (alt)
        [1310786] = 10,  -- Sniper Shot (Forever)
        [3045]    = 15,  -- Rapid Fire
    },
    dots = {
        [1978]    = true,
        [1310687] = true,
        [1310786] = true,
    },
    shortBuffs = {
        [3045] = 15, -- Rapid Fire
    },
    playerScoped = {
        [3045] = true,
    },
    specs = {},
}

local function EvaluateHunter(ctx, spec)
    local aoe = ctx.SmartAoe()

    if not ctx.IsSpellOnCooldown(3045, true) then
        ctx.GlowCooldown(3045, true) -- Rapid Fire
    end

    -- Melee range fallback
    if ctx.Near(8) then
        if not ctx.IsSpellOnCooldown(1495, true) then return 1495 end -- Mongoose Bite
        if not ctx.IsSpellOnCooldown(2973, true) then return 2973 end -- Raptor Strike
    end

    if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 10) and not ctx.IsTrackedAuraActive(1130) and not ctx.IsSpellOnCooldown(1130, true) then
        return 1130 -- Hunter's Mark
    end
    if spec == 1 and not ctx.IsSpellOnCooldown(1293241, true) then return 1293241 end -- Summon Hawk (BM)
    if spec == 2 then
        if ctx.HasSpell(1310786) and not ctx.IsSpellOnCooldown(1310786, true) then return 1310786 end -- Sniper Shot (Forever)
        if not ctx.IsSpellOnCooldown(1310687, true) then return 1310687 end                           -- Sniper Shot (alt)
    end
    if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 8) and not ctx.IsTrackedAuraActive(1978) and not ctx.IsSpellOnCooldown(1978, true) then
        return 1978 -- Serpent Sting
    end
    if aoe >= 2 and not ctx.IsSpellOnCooldown(2643, true) then return 2643 end -- Multi-Shot
    if not ctx.IsSpellOnCooldown(19434, true) then return 19434 end            -- Aimed Shot
    if not ctx.IsSpellOnCooldown(2643, true) then return 2643 end              -- Multi-Shot
    if not ctx.IsSpellOnCooldown(3044, true) then return 3044 end              -- Arcane Shot
    if not ctx.IsSpellOnCooldown(2973, true) then return 2973 end              -- Raptor Strike
    return nil
end

HUNTER.specs[1] = function(ctx) return EvaluateHunter(ctx, 1) end
HUNTER.specs[2] = function(ctx) return EvaluateHunter(ctx, 2) end
HUNTER.specs[3] = function(ctx) return EvaluateHunter(ctx, 3) end

RG:RegisterClass("HUNTER", HUNTER)
