-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow_Warrior - LoadOnDemand Warrior module (WoW: Forever 16001)
-- Clean-room spell durations & priority lists (zero bloated tables)

local RG = _G.RotaGlow
if not RG then return end

local WARRIOR = {
    starvedSpell = 78, -- Heroic Strike
    meleeRangeSpells = { 1715, 772, 7386, 12294, 23881 }, -- true targeted 5-yd melee range checks
    specNames = {
        [1] = "Arms",
        [2] = "Fury",
        [3] = "Protection",
    },
    durations = {
        [772]     = 15, -- Rend
        [6343]    = 30, -- Thunder Clap
        [1160]    = 30, -- Demoralizing Shout
        [7386]    = 30, -- Sunder Armor
        [2565]    = 5,  -- Shield Block
        [402975]  = 20, -- Victorious (Forever)
        [1282733] = 5,  -- Overpower Ready (Forever)
    },
    dots = {
        [772] = true, -- Rend
    },
    shortBuffs = {
        [2565]    = 5,  -- Shield Block
        [402975]  = 20, -- Victorious
        [1282733] = 5,  -- Overpower Ready
    },
    playerScoped = {
        [2565]    = true,
        [402975]  = true,
        [1282733] = true,
    },
    specs = {},
}

local function TryGapCloser(ctx)
    -- Native Charge/Intercept 8-25yd range check FIRST (works cleanly at 8-10 yds!)
    if ctx.InRange(100) == true and not ctx.IsSpellOnCooldown(100, true) then
        return 100 -- Charge
    end
    if ctx.InRange(20252) == true and not ctx.IsSpellOnCooldown(20252, true) then
        return 20252 -- Intercept
    end
    -- Outside melee range (e.g. >25 yds walking up -> shows Charge with OOR pulse!)
    if not ctx.Near(8) then
        if not ctx.IsSpellOnCooldown(100, true) then return 100 end     -- Charge
        if not ctx.IsSpellOnCooldown(20252, true) then return 20252 end -- Intercept
    end
    return nil
end

local function TrySlam(ctx)
    if ctx.HasSpell(1240193) and not ctx.IsSpellOnCooldown(1240193, true) then return 1240193 end -- Slam (Forever)
    if not ctx.IsSpellOnCooldown(1464, true) then return 1464 end                                 -- Slam (Classic)
    return nil
end

-- Spec 1: Arms
WARRIOR.specs[1] = function(ctx)
    local opener = TryGapCloser(ctx)
    if opener then return opener end

    local aoe   = ctx.SmartAoe()
    local rage  = ctx.Power("rage")
    local hpPct = ctx.HealthPercent("target")

    if (hpPct <= 20 or ctx.IsProcced(5308)) and not ctx.IsSpellOnCooldown(5308, true) then return 5308 end -- Execute
    if (ctx.IsProcced(402927) or ctx.IsTrackedAuraActive(402975)) and not ctx.IsSpellOnCooldown(402927, true) then
        return 402927 -- Victory Rush (Forever)
    end
    if (ctx.IsProcced(7384) or ctx.IsTrackedAuraActive(1282733)) and not ctx.IsSpellOnCooldown(7384, true) then
        return 7384 -- Overpower
    end
    if not ctx.IsSpellOnCooldown(12294, true) then return 12294 end -- Mortal Strike
    if not ctx.IsSpellOnCooldown(7384, true) then return 7384 end   -- Overpower
    if aoe >= 2 and not ctx.IsSpellOnCooldown(12292, true) then
        ctx.GlowCooldown(12292, true)                                -- Sweeping Strikes
    end
    if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 8) and not ctx.IsTrackedAuraActive(772) and not ctx.IsSpellOnCooldown(772, true) then
        return 772 -- Rend
    end
    if aoe >= 2 and not ctx.IsSpellOnCooldown(1680, true) then return 1680 end              -- Whirlwind
    if rage >= 45 and not ctx.IsSpellOnCooldown(1680, true) then return 1680 end            -- Whirlwind
    if aoe >= 2 and rage >= 40 and not ctx.IsSpellOnCooldown(845, true) then return 845 end -- Cleave
    local slam = TrySlam(ctx)
    if slam then return slam end
    if rage >= 50 and not ctx.IsSpellOnCooldown(78, true) then return 78 end                -- Heroic Strike
    return nil
end

-- Spec 2: Fury
WARRIOR.specs[2] = function(ctx)
    local opener = TryGapCloser(ctx)
    if opener then return opener end

    local aoe   = ctx.SmartAoe()
    local rage  = ctx.Power("rage")
    local hpPct = ctx.HealthPercent("target")

    if (hpPct <= 20 or ctx.IsProcced(5308)) and not ctx.IsSpellOnCooldown(5308, true) then return 5308 end -- Execute
    if (ctx.IsProcced(402927) or ctx.IsTrackedAuraActive(402975)) and not ctx.IsSpellOnCooldown(402927, true) then
        return 402927 -- Victory Rush (Forever)
    end
    if not ctx.IsSpellOnCooldown(23881, true) then return 23881 end -- Bloodthirst
    if not ctx.IsSpellOnCooldown(1680, true) then return 1680 end   -- Whirlwind
    if (ctx.IsProcced(7384) or ctx.IsTrackedAuraActive(1282733)) and not ctx.IsSpellOnCooldown(7384, true) then
        return 7384 -- Overpower
    end
    if not ctx.IsSpellOnCooldown(29801, true) then return 29801 end -- Rampage
    if not ctx.IsSpellOnCooldown(7384, true) then return 7384 end   -- Overpower
    local isLowLevelFury = (not ctx.HasSpell(23881)) and (not ctx.HasSpell(1680))
    if isLowLevelFury and (ctx.IsBossOrElite() or ctx.TimeToDie() >= 8) and not ctx.IsTrackedAuraActive(772) and not ctx.IsSpellOnCooldown(772, true) then
        return 772 -- Rend (low-level Fury filler)
    end
    if aoe >= 2 and rage >= 45 and not ctx.IsSpellOnCooldown(845, true) then return 845 end -- Cleave
    if rage >= (isLowLevelFury and 15 or 50) and not ctx.IsSpellOnCooldown(78, true) then return 78 end -- Heroic Strike
    return nil
end

-- Spec 3: Protection
WARRIOR.specs[3] = function(ctx)
    local opener = TryGapCloser(ctx)
    if opener then return opener end

    local aoe  = ctx.SmartAoe()
    local rage = ctx.Power("rage")

    if not ctx.IsTrackedAuraActive(2565) and not ctx.IsSpellOnCooldown(2565, true) then
        ctx.GlowDefensive(2565, true)                                -- Shield Block
    end
    if not ctx.IsSpellOnCooldown(23922, true) then return 23922 end -- Shield Slam
    if not ctx.IsSpellOnCooldown(6572, true) then return 6572 end   -- Revenge
    if (aoe >= 2 or not ctx.IsTrackedAuraActive(6343)) and not ctx.IsSpellOnCooldown(6343, true) then
        return 6343                                                  -- Thunder Clap
    end
    if not ctx.IsSpellOnCooldown(20243, true) then return 20243 end -- Devastate
    if not ctx.IsSpellOnCooldown(12809, true) then return 12809 end -- Concussion Blow
    if not ctx.IsTrackedAuraActive(7386) and not ctx.IsSpellOnCooldown(7386, true) then return 7386 end -- Sunder Armor
    if aoe >= 2 and rage >= 55 and not ctx.IsSpellOnCooldown(845, true) then return 845 end             -- Cleave
    if rage >= 55 and not ctx.IsSpellOnCooldown(78, true) then return 78 end                            -- Heroic Strike
    return nil
end

RG:RegisterClass("WARRIOR", WARRIOR)
