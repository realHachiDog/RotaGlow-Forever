-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow_Warlock - LoadOnDemand Warlock module (WoW: Forever 16001)
-- Clean-room spell durations & priority lists (zero bloated tables)

local RG = _G.RotaGlow
if not RG then return end

local WARLOCK = {
    starvedSpell = 686, -- Shadow Bolt
    specNames = {
        [1] = "Affliction",
        [2] = "Demonology",
        [3] = "Destruction",
    },
    durations = {
        [440892]  = 300, -- Curse of the Elements (Forever)
        [702]     = 120, -- Curse of Weakness
        [1714]    = 30,  -- Curse of Tongues
        [603]     = 60,  -- Bane of Doom
        [980]     = 24,  -- Bane of Agony
        [172]     = 18,  -- Corruption
        [18265]   = 30,  -- Siphon Life
        [348]     = 15,  -- Immolate
        [30108]   = 18,  -- Unstable Affliction
        [27243]   = 18,  -- Seed of Corruption
        [1316697] = 18,  -- Wrack (Forever)
        [1225228] = 30,  -- Bane of Havoc (Forever)
        [17941]   = 10,  -- Shadow Trance (Nightfall proc)
        [440873]  = 10,  -- Decimation (Forever proc)
    },
    dots = {
        [603]     = true, -- Bane of Doom
        [980]     = true, -- Bane of Agony
        [172]     = true, -- Corruption
        [18265]   = true, -- Siphon Life
        [348]     = true, -- Immolate
        [30108]   = true, -- Unstable Affliction
        [27243]   = true, -- Seed of Corruption
        [1316697] = true, -- Wrack
    },
    shortBuffs = {
        [17941]   = 10, -- Shadow Trance
        [440873]  = 10, -- Decimation
        [1225228] = 30, -- Bane of Havoc
    },
    playerScoped = {
        [17941]   = true,
        [440873]  = true,
        [1225228] = true,
    },
    specs = {},
}

local function ApplyCurseAndBane(ctx)
    local worthLong = ctx.IsBossOrElite() or ctx.TimeToDie() >= 15
    if worthLong and (not ctx.IsTrackedAuraActive(440892) and not ctx.IsTrackedAuraActive(702)) and not ctx.IsSpellOnCooldown(440892, true) then
        return 440892 -- Curse of the Elements
    end
    if worthLong and not ctx.IsSpellOnCooldown(18288, true) then
        return 18288 -- Amplify Curse
    end
    if worthLong and not ctx.IsSpellOnCooldown(603, true) then
        return 603 -- Bane of Doom
    end
    if (not ctx.Spells[603] or not worthLong) and (not ctx.IsTrackedAuraActive(980)) and not ctx.IsSpellOnCooldown(980, true) then
        return 980 -- Bane of Agony
    end
    return nil
end

-- Spec 1: Affliction
WARLOCK.specs[1] = function(ctx)
    local aoe = ctx.SmartAoe()
    local hpPct = ctx.HealthPercent("target")
    if ctx.Power("mana", true) < ctx.ManaThreshold() or ctx.Starved() then
        ctx.GlowDefensive(1454, true) -- Life Tap
    end
    if aoe > 2 and ctx.Near(10) then
        ctx.GlowDefensive(1949, true) -- Hellfire
    end

    -- Instant Shadow Trance / Nightfall proc
    if (ctx.IsProcced(686) or ctx.IsTrackedAuraActive(17941)) and not ctx.IsSpellOnCooldown(686, true) then
        return 686 -- Shadow Bolt (instant)
    end

    -- Execute phase
    if hpPct <= 20 and ctx.HasSpell(1120) and not ctx.IsSpellOnCooldown(1120, true) then
        return 1120 -- Drain Soul
    end

    local opener = ApplyCurseAndBane(ctx)
    if opener then return opener end

    if not ctx.IsTrackedAuraActive(172) and not ctx.IsSpellOnCooldown(172, true) then return 172 end         -- Corruption
    if not ctx.IsTrackedAuraActive(18265) and not ctx.IsSpellOnCooldown(18265, true) then return 18265 end     -- Siphon Life
    if not ctx.IsTrackedAuraActive(30108) and not ctx.IsSpellOnCooldown(30108, true) then return 30108 end     -- Unstable Affliction
    if ctx.HasSpell(1316697) and not ctx.IsTrackedAuraActive(1316697) and not ctx.IsSpellOnCooldown(1316697, true) then
        return 1316697 -- Wrack (Forever)
    end
    if not ctx.IsTrackedAuraActive(348) and not ctx.IsSpellOnCooldown(348, true) then return 348 end         -- Immolate

    if aoe > 2 and not ctx.IsSpellOnCooldown(5740, true) then return 5740 end -- Rain of Fire
    if not ctx.IsSpellOnCooldown(686, true) then return 686 end               -- Shadow Bolt
    return nil
end

-- Spec 2: Demonology
WARLOCK.specs[2] = function(ctx)
    local aoe = ctx.SmartAoe()
    if ctx.Power("mana", true) < ctx.ManaThreshold() or ctx.Starved() then
        ctx.GlowDefensive(1454, true) -- Life Tap
    end
    if aoe > 2 and ctx.Near(10) then
        ctx.GlowDefensive(1949, true) -- Hellfire
    end

    -- Instant Decimation / Nightfall procs
    if (ctx.IsProcced(6353) or ctx.IsTrackedAuraActive(440873)) and not ctx.IsSpellOnCooldown(6353, true) then
        return 6353 -- Soul Fire (Decimation)
    end
    if (ctx.IsProcced(686) or ctx.IsTrackedAuraActive(17941)) and not ctx.IsSpellOnCooldown(686, true) then
        return 686 -- Shadow Bolt (instant)
    end

    local opener = ApplyCurseAndBane(ctx)
    if opener then return opener end

    if not ctx.IsTrackedAuraActive(172) and not ctx.IsSpellOnCooldown(172, true) then return 172 end -- Corruption
    if not ctx.IsTrackedAuraActive(348) and not ctx.IsSpellOnCooldown(348, true) then return 348 end -- Immolate
    if aoe > 2 and not ctx.IsSpellOnCooldown(5740, true) then return 5740 end                        -- Rain of Fire
    if not ctx.IsSpellOnCooldown(6353, true) then return 6353 end                                    -- Soul Fire
    if not ctx.IsSpellOnCooldown(686, true) then return 686 end                                      -- Shadow Bolt
    return nil
end

-- Spec 3: Destruction
WARLOCK.specs[3] = function(ctx)
    local aoe = ctx.SmartAoe()
    local hpPct = ctx.HealthPercent("target")
    local worthLong = ctx.IsBossOrElite() or ctx.TimeToDie() >= 15
    if ctx.Power("mana", true) < ctx.ManaThreshold() or ctx.Starved() then
        ctx.GlowDefensive(1454, true) -- Life Tap
    end
    if aoe > 2 and ctx.Near(10) then
        ctx.GlowDefensive(1949, true) -- Hellfire
    end

    -- Execute Shadowburn priority
    if hpPct <= 20 and not ctx.IsSpellOnCooldown(17877, true) then
        return 17877 -- Shadowburn
    end
    if (ctx.IsProcced(686) or ctx.IsTrackedAuraActive(17941)) and not ctx.IsSpellOnCooldown(686, true) then
        return 686 -- Shadow Bolt (instant)
    end

    if worthLong and (not ctx.IsTrackedAuraActive(440892) and not ctx.IsTrackedAuraActive(702)) and not ctx.IsSpellOnCooldown(440892, true) then
        return 440892 -- Curse of the Elements
    end
    if not ctx.IsTrackedAuraActive(348) and not ctx.IsSpellOnCooldown(348, true) then return 348 end   -- Immolate
    if not ctx.IsSpellOnCooldown(17962, true) then return 17962 end                                     -- Conflagrate
    if not ctx.IsSpellOnCooldown(17877, true) then return 17877 end                                     -- Shadowburn
    if not ctx.IsTrackedAuraActive(172) and not ctx.IsSpellOnCooldown(172, true) then return 172 end   -- Corruption
    if aoe > 2 and not ctx.IsSpellOnCooldown(5740, true) then return 5740 end                           -- Rain of Fire
    if not ctx.IsSpellOnCooldown(29722, true) then return 29722 end                                     -- Incinerate
    if not ctx.IsSpellOnCooldown(686, true) then return 686 end                                         -- Shadow Bolt
    return nil
end

RG:RegisterClass("WARLOCK", WARLOCK)
