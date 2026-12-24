-- RotaGlow_Paladin - LoadOnDemand Paladin module (WoW: Forever 16001)

local RG = _G.RotaGlow
if not RG then return end

local PALADIN = {
    starvedSpell = 639, -- Holy Light
    specNames = {
        [1] = "Holy",
        [2] = "Protection",
        [3] = "Retribution",
    },
    durations = {
        [21084]   = 30, -- Seal of Righteousness
        [20154]   = 30, -- Seal of Righteousness (Rank 1)
        [20375]   = 30, -- Seal of Command
        [20925]   = 10, -- Holy Shield
        [1311703] = 10, -- Echo proc A
        [1311704] = 10, -- Echo proc B
    },
    dots = {},
    shortBuffs = {
        [21084]   = 30,
        [20154]   = 30,
        [20375]   = 30,
        [20925]   = 10,
        [1311703] = 10,
        [1311704] = 10,
    },
    playerScoped = {
        [21084]   = true,
        [20154]   = true,
        [20375]   = true,
        [20925]   = true,
        [1311703] = true,
        [1311704] = true,
    },
    specs = {},
}

-- Spec 1: Holy
PALADIN.specs[1] = function(ctx)
    local aoe = ctx.SmartAoe()
    if not ctx.IsTrackedAuraActive(21084) and not ctx.IsTrackedAuraActive(20154) and not ctx.IsSpellOnCooldown(21084, true) then
        return 21084 -- Seal of Righteousness
    end
    if not ctx.IsSpellOnCooldown(20271, true) then return 20271 end     -- Judgement
    if not ctx.IsSpellOnCooldown(1311606, true) then return 1311606 end -- Holy Shock
    if not ctx.IsSpellOnCooldown(879, true) then return 879 end         -- Exorcism
    if aoe >= 2 and not ctx.IsSpellOnCooldown(26573, true) then return 26573 end -- Consecration
    return nil
end

-- Spec 2: Protection
PALADIN.specs[2] = function(ctx)
    local aoe = ctx.SmartAoe()
    if not ctx.IsTrackedAuraActive(20925) and not ctx.IsSpellOnCooldown(20925, true) then
        ctx.GlowDefensive(20925, true) -- Holy Shield
    end
    if not ctx.IsTrackedAuraActive(20154) and not ctx.IsTrackedAuraActive(21084) and not ctx.IsSpellOnCooldown(20154, true) then
        return 20154 -- Seal of Righteousness
    end
    if aoe >= 2 and not ctx.IsSpellOnCooldown(26573, true) then return 26573 end -- Consecration
    if not ctx.IsSpellOnCooldown(20271, true) then return 20271 end              -- Judgement
    if not ctx.IsSpellOnCooldown(26573, true) then return 26573 end              -- Consecration
    return nil
end

-- Spec 3: Retribution
PALADIN.specs[3] = function(ctx)
    local aoe = ctx.SmartAoe()
    local echoActive = ctx.IsTrackedAuraActive(1311703) or ctx.IsTrackedAuraActive(1311704)
    if not ctx.IsSpellOnCooldown(24275, true) then return 24275 end -- Hammer of Wrath
    if echoActive and not ctx.IsSpellOnCooldown(879, true) then return 879 end -- Exorcism
    if not ctx.IsTrackedAuraActive(20375) and not ctx.IsTrackedAuraActive(20154) and not ctx.IsTrackedAuraActive(21084) then
        if not ctx.IsSpellOnCooldown(20375, true) then return 20375 end -- Seal of Command
        if not ctx.IsSpellOnCooldown(20154, true) then return 20154 end -- Seal of Righteousness
    end
    if not ctx.IsSpellOnCooldown(20271, true) then return 20271 end     -- Judgement
    if not ctx.IsSpellOnCooldown(879, true) then return 879 end         -- Exorcism
    if aoe >= 2 and not ctx.IsSpellOnCooldown(26573, true) then return 26573 end -- Consecration
    return nil
end

RG:RegisterClass("PALADIN", PALADIN)
