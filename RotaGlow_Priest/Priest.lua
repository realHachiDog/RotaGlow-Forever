-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow_Priest - LoadOnDemand Priest module (WoW: Forever 16001)

local RG = _G.RotaGlow
if not RG then return end

local PRIEST = {
    starvedSpell = 585, -- Smite
    specNames = {
        [1] = "Discipline",
        [2] = "Holy",
        [3] = "Shadow",
    },
    durations = {
        [589]   = 18, -- Shadow Word: Pain
        [2944]  = 24, -- Devouring Plague
        [14914] = 10, -- Holy Fire
    },
    dots = {
        [589]   = true,
        [2944]  = true,
        [14914] = true,
    },
    shortBuffs = {},
    playerScoped = {},
    specs = {},
}

local function EvaluateLight(ctx)
    local aoe = ctx.SmartAoe()
    if not ctx.IsSpellOnCooldown(14751, true) then
        ctx.GlowCooldown(14751, true) -- Inner Focus
    end
    if aoe > 2 and ctx.Near(10) and not ctx.IsSpellOnCooldown(15237, true) then return 15237 end -- Holy Nova
    if not ctx.IsSpellOnCooldown(402174, true) then return 402174 end                             -- Penance
    if not ctx.IsTrackedAuraActive(14914) and not ctx.IsSpellOnCooldown(14914, true) then return 14914 end -- Holy Fire
    if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 8) and not ctx.IsTrackedAuraActive(589) and not ctx.IsSpellOnCooldown(589, true) then
        return 589 -- Shadow Word: Pain
    end
    if not ctx.IsSpellOnCooldown(585, true) then return 585 end -- Smite
    return nil
end

PRIEST.specs[1] = EvaluateLight
PRIEST.specs[2] = EvaluateLight

-- Spec 3: Shadow
PRIEST.specs[3] = function(ctx)
    local aoe = ctx.SmartAoe()
    local hpPct = ctx.HealthPercent("target")
    if not ctx.IsSpellOnCooldown(14751, true) then
        ctx.GlowCooldown(14751, true) -- Inner Focus
    end
    -- Execute priority
    if (hpPct <= 20 or ctx.IsProcced(1309595)) and not ctx.IsSpellOnCooldown(1309595, true) then
        return 1309595 -- Shadow Word: Death
    end
    if aoe > 2 and ctx.Near(10) and not ctx.IsSpellOnCooldown(15237, true) then return 15237 end -- Holy Nova
    if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 8) and not ctx.IsTrackedAuraActive(589) and not ctx.IsSpellOnCooldown(589, true) then
        return 589 -- Shadow Word: Pain
    end
    if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 10) and not ctx.IsTrackedAuraActive(2944) and not ctx.IsSpellOnCooldown(2944, true) then
        return 2944 -- Devouring Plague
    end
    if not ctx.IsSpellOnCooldown(1309595, true) then return 1309595 end -- Shadow Word: Death
    if not ctx.IsSpellOnCooldown(8092, true) then return 8092 end       -- Mind Blast
    if not ctx.IsSpellOnCooldown(15407, true) then return 15407 end     -- Mind Flay
    return nil
end

RG:RegisterClass("PRIEST", PRIEST)
