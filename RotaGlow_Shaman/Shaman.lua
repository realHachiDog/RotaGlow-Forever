-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow_Shaman - LoadOnDemand Shaman module (WoW: Forever 16001)

local RG = _G.RotaGlow
if not RG then return end

local SHAMAN = {
    starvedSpell = 403, -- Lightning Bolt
    specNames = {
        [1] = "Elemental",
        [2] = "Enhancement",
        [3] = "Restoration",
    },
    durations = {
        [8050]   = 12, -- Flame Shock
        [408505] = 30, -- Maelstrom Weapon
        [425336] = 15, -- Rage of the Farseer (Forever)
    },
    dots = {
        [8050] = true,
    },
    shortBuffs = {
        [408505] = 30,
        [425336] = 15,
    },
    playerScoped = {
        [408505] = true,
        [425336] = true,
    },
    specs = {},
}

-- Spec 1: Elemental
SHAMAN.specs[1] = function(ctx)
    local aoe = ctx.SmartAoe()
    if ctx.HasSpell(425336) and not ctx.IsSpellOnCooldown(425336, true) then
        ctx.GlowCooldown(425336, true) -- Rage of the Farseer (Forever)
    end
    if aoe >= 2 and not ctx.IsTotemActive(8190) and not ctx.IsSpellOnCooldown(8190, true) then
        return 8190 -- Magma Totem
    end
    if not ctx.IsTotemActive(3599) and not ctx.IsTotemActive(8190) and not ctx.IsSpellOnCooldown(3599, true) then
        return 3599 -- Searing Totem
    end
    if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 8) and not ctx.IsTrackedAuraActive(8050) and not ctx.IsSpellOnCooldown(8050, true) then
        return 8050 -- Flame Shock
    end
    if not ctx.IsSpellOnCooldown(408490, true) then return 408490 end -- Lava Burst
    if aoe >= 2 and not ctx.IsSpellOnCooldown(421, true) then return 421 end -- Chain Lightning
    if not ctx.IsSpellOnCooldown(403, true) then return 403 end       -- Lightning Bolt
    return nil
end

-- Spec 2: Enhancement
SHAMAN.specs[2] = function(ctx)
    local aoe = ctx.SmartAoe()
    if not ctx.IsTotemActive(8075) and not ctx.IsSpellOnCooldown(8075, true) then
        ctx.GlowCooldown(8075, true) -- Strength of Earth Totem
    end
    if not ctx.IsTotemActive(8512) and not ctx.IsSpellOnCooldown(8512, true) then
        ctx.GlowCooldown(8512, true) -- Windfury Totem
    end
    if not ctx.IsTotemActive(3599) and not ctx.IsSpellOnCooldown(3599, true) then
        return 3599 -- Searing Totem
    end
    if (ctx.IsProcced(403) or ctx.Stacks("player", 408505) >= 5) and not ctx.IsSpellOnCooldown(403, true) then
        return 403 -- Lightning Bolt (5x Maelstrom Weapon)
    end
    if not ctx.IsSpellOnCooldown(17364, true) then return 17364 end       -- Stormstrike
    if aoe >= 2 and not ctx.IsSpellOnCooldown(408341, true) then return 408341 end -- Fire Nova
    if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 8) and not ctx.IsTrackedAuraActive(8050) and not ctx.IsSpellOnCooldown(8050, true) then
        return 8050 -- Flame Shock
    end
    if not ctx.IsSpellOnCooldown(8042, true) then return 8042 end         -- Earth Shock
    return nil
end

-- Spec 3: Restoration
SHAMAN.specs[3] = function(ctx)
    local aoe = ctx.SmartAoe()
    if aoe >= 2 and not ctx.IsSpellOnCooldown(408341, true) then return 408341 end -- Fire Nova
    if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 8) and not ctx.IsTrackedAuraActive(8050) and not ctx.IsSpellOnCooldown(8050, true) then
        return 8050 -- Flame Shock
    end
    if not ctx.IsSpellOnCooldown(403, true) then return 403 end           -- Lightning Bolt
    return nil
end

RG:RegisterClass("SHAMAN", SHAMAN)
