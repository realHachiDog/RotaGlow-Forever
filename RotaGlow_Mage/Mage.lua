-- RotaGlow_Mage - LoadOnDemand Mage module (WoW: Forever 16001)

local RG = _G.RotaGlow
if not RG then return end

local MAGE = {
    starvedSpell = 116, -- Frostbolt
    specNames = {
        [1] = "Arcane",
        [2] = "Fire",
        [3] = "Frost",
    },
    durations = {
        [400573] = 8,  -- Arcane Blast stacks
        [400588] = 15, -- Missile Barrage
        [400625] = 10, -- Hot Streak
        [22959]  = 30, -- Improved Scorch
        [400669] = 15, -- Fingers of Frost
        [11129]  = 15, -- Combustion
    },
    dots = {
        [22959] = true,
    },
    shortBuffs = {
        [400573] = 8,
        [400588] = 15,
        [400625] = 10,
        [400669] = 15,
        [11129]  = 15,
    },
    playerScoped = {
        [400573] = true,
        [400588] = true,
        [400625] = true,
        [400669] = true,
        [11129]  = true,
    },
    specs = {},
}

-- Spec 1: Arcane
MAGE.specs[1] = function(ctx)
    local aoe = ctx.SmartAoe()
    if ctx.Power("mana", true) < 20 and not ctx.IsSpellOnCooldown(12051, true) then
        ctx.GlowDefensive(12051, true) -- Evocation
    end
    if aoe > 2 and ctx.Near(10) and not ctx.IsSpellOnCooldown(1449, true) then return 1449 end -- Arcane Explosion
    if ctx.Stacks("player", 400573) >= 2 and not ctx.IsSpellOnCooldown(2136, true) then return 2136 end -- Fire Blast
    if ctx.IsTrackedAuraActive(400588) and not ctx.IsSpellOnCooldown(5143, true) then return 5143 end   -- Arcane Missiles
    if (ctx.Stacks("player", 400573) >= 3 or ctx.Power("mana", true) < 40) and not ctx.IsSpellOnCooldown(116, true) then
        return 116 -- Frostbolt
    end
    if not ctx.IsSpellOnCooldown(400574, true) then return 400574 end -- Arcane Blast
    if not ctx.IsSpellOnCooldown(116, true) then return 116 end       -- Frostbolt
    return nil
end

-- Spec 2: Fire
MAGE.specs[2] = function(ctx)
    local aoe = ctx.SmartAoe()
    if ctx.Power("mana", true) < 20 and not ctx.IsSpellOnCooldown(12051, true) then
        ctx.GlowDefensive(12051, true) -- Evocation
    end
    if not ctx.IsSpellOnCooldown(11129, true) then
        ctx.GlowCooldown(11129, true) -- Combustion
    end
    if ctx.Stacks("player", 400625) >= 2 and not ctx.IsSpellOnCooldown(11366, true) then
        return 11366 -- Pyroblast (Hot Streak)
    end
    if aoe > 2 then
        if ctx.Near(10) and not ctx.IsSpellOnCooldown(11113, true) then return 11113 end -- Blast Wave
        if not ctx.IsSpellOnCooldown(2120, true) then return 2120 end                    -- Flamestrike
    end
    if not ctx.IsTrackedAuraActive(22959) and not ctx.IsSpellOnCooldown(2948, true) then return 2948 end -- Scorch
    if not ctx.IsSpellOnCooldown(2136, true) then return 2136 end                                        -- Fire Blast
    if not ctx.IsSpellOnCooldown(133, true) then return 133 end                                          -- Fireball
    return nil
end

-- Spec 3: Frost
MAGE.specs[3] = function(ctx)
    local aoe = ctx.SmartAoe()
    if ctx.Power("mana", true) < 20 and not ctx.IsSpellOnCooldown(12051, true) then
        ctx.GlowDefensive(12051, true) -- Evocation
    end
    if ctx.IsTrackedAuraActive(400669) and not ctx.IsSpellOnCooldown(1312002, true) then
        return 1312002 -- Ice Lance (Fingers of Frost)
    end
    if aoe > 2 and ctx.Near(10) then
        if not ctx.IsSpellOnCooldown(120, true) then return 120 end -- Cone of Cold
        if not ctx.IsSpellOnCooldown(122, true) then return 122 end -- Frost Nova
    end
    if not ctx.IsSpellOnCooldown(116, true) then return 116 end -- Frostbolt
    return nil
end

RG:RegisterClass("MAGE", MAGE)
