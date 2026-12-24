-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow_Druid - LoadOnDemand Druid module (WoW: Forever 16001)

local RG = _G.RotaGlow
if not RG then return end

local DRUID = {
    starvedSpell = 5176, -- Wrath
    meleeRangeSpells = { 1082, 5221, 1822, 6807 }, -- Claw, Shred, Rake, Maul
    specNames = {
        [1] = "Balance",
        [2] = "Feral",
        [3] = "Restoration",
    },
    durations = {
        [8921]    = 12, -- Moonfire
        [5570]    = 12, -- Insect Swarm
        [1822]    = 9,  -- Rake
        [1079]    = 12, -- Rip
        [414644]  = 15, -- Lacerate (Classic/SoD)
        [1328617] = 15, -- Lacerate (Forever)
        [770]     = 40, -- Faerie Fire
        [99]      = 30, -- Demoralizing Roar
        [16870]   = 15, -- Clearcasting
        [417141]  = 15, -- Berserk (Forever)
    },
    dots = {
        [8921]    = true,
        [5570]    = true,
        [1822]    = true,
        [1079]    = true,
        [414644]  = true,
        [1328617] = true,
    },
    shortBuffs = {
        [16870]  = 15, -- Clearcasting
        [417141] = 15, -- Berserk
    },
    playerScoped = {
        [16870]  = true,
        [417141] = true,
    },
    specs = {},
}

local function EvaluateDruid(ctx)
    local form = ctx.GetShapeshiftForm()
    local aoe  = ctx.SmartAoe()

    -- Bear Form (usually 1)
    if form == 1 then
        if ctx.InRange(1238122) == true and not ctx.IsSpellOnCooldown(1238122, true) then return 1238122 end
        if ctx.InRange(16979) == true and not ctx.IsSpellOnCooldown(16979, true) then return 16979 end
        if not ctx.Near(8) then
            if not ctx.IsSpellOnCooldown(1238122, true) then return 1238122 end -- Feral Charge (Forever)
            if not ctx.IsSpellOnCooldown(16979, true) then return 16979 end     -- Feral Charge (Classic)
        end
        if ctx.HasSpell(417141) and not ctx.IsSpellOnCooldown(417141, true) then
            ctx.GlowCooldown(417141, true) -- Berserk (Forever)
        end
        if not ctx.IsTrackedAuraActive(99) and aoe >= 2 and not ctx.IsSpellOnCooldown(99, true) then return 99 end -- Demoralizing Roar
        local lacId = ctx.HasSpell(1328617) and 1328617 or 414644
        if (ctx.Stacks("target", lacId) < 5 or not ctx.IsTrackedAuraActive(lacId)) and not ctx.IsSpellOnCooldown(lacId, true) then
            return lacId -- Lacerate
        end
        if aoe >= 2 and not ctx.IsSpellOnCooldown(779, true) then return 779 end -- Swipe
        if not ctx.IsSpellOnCooldown(6807, true) then return 6807 end            -- Maul
        if not ctx.IsSpellOnCooldown(lacId, true) then return lacId end          -- Lacerate
        return nil
    end

    -- Cat Form (usually 3)
    if form == 3 then
        local cp     = ctx.Power("combo_points")
        local energy = ctx.Power("energy")
        if (ctx.InRange(414924) == true or not ctx.Near(8)) and not ctx.IsSpellOnCooldown(414924, true) then
            return 414924 -- Feral Charge - Cat (Forever)
        end
        if ctx.HasSpell(417141) and not ctx.IsSpellOnCooldown(417141, true) then
            ctx.GlowCooldown(417141, true) -- Berserk (Forever)
        end
        if ctx.HasSpell(1322605) and energy <= 60 and not ctx.IsSpellOnCooldown(1322605, true) then
            return 1322605 -- Shifting Power
        end
        if ctx.IsStealthed() and not ctx.IsSpellOnCooldown(6785, true) then return 6785 end -- Ravage
        if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 10) and not ctx.IsTrackedAuraActive(770) and not ctx.IsSpellOnCooldown(770, true) then
            return 770 -- Faerie Fire
        end
        if cp >= 5 then
            if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 8) and not ctx.IsTrackedAuraActive(1079) and not ctx.IsSpellOnCooldown(1079, true) then
                return 1079 -- Rip
            end
            if ctx.HasSpell(1328618) and not ctx.IsSpellOnCooldown(1328618, true) then return 1328618 end -- Ferocious Bite (Forever)
            if not ctx.IsSpellOnCooldown(22568, true) then return 22568 end                               -- Ferocious Bite (Classic)
        end
        if ctx.IsTrackedAuraActive(16870) and not ctx.IsSpellOnCooldown(5221, true) then
            return 5221 -- Shred (Clearcasting)
        end
        if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 8) and not ctx.IsTrackedAuraActive(1822) and not ctx.IsSpellOnCooldown(1822, true) then
            return 1822 -- Rake
        end
        if not ctx.IsSpellOnCooldown(407995, true) then return 407995 end -- Primal Bite
        if not ctx.IsSpellOnCooldown(5221, true) then return 5221 end     -- Shred
        if not ctx.IsSpellOnCooldown(1082, true) then return 1082 end     -- Claw
        return nil
    end

    -- Caster / Moonkin Form
    if ctx.Power("mana", true) < ctx.ManaThreshold() and not ctx.IsSpellOnCooldown(29166, true) then
        ctx.GlowDefensive(29166, true) -- Innervate
    end
    if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 10) and not ctx.IsTrackedAuraActive(770) and not ctx.IsSpellOnCooldown(770, true) then
        return 770 -- Faerie Fire
    end
    if ctx.IsTrackedAuraActive(16870) and not ctx.IsSpellOnCooldown(2912, true) then
        return 2912 -- Starfire (Clearcasting)
    end
    if not ctx.IsTrackedAuraActive(8921) and not ctx.IsSpellOnCooldown(8921, true) then return 8921 end -- Moonfire
    if (ctx.IsBossOrElite() or ctx.TimeToDie() >= 8) and not ctx.IsTrackedAuraActive(5570) and not ctx.IsSpellOnCooldown(5570, true) then
        return 5570 -- Insect Swarm
    end
    if not ctx.IsSpellOnCooldown(2912, true) then return 2912 end -- Starfire
    if not ctx.IsSpellOnCooldown(5176, true) then return 5176 end -- Wrath
    return nil
end

DRUID.specs[1] = EvaluateDruid
DRUID.specs[2] = EvaluateDruid
DRUID.specs[3] = EvaluateDruid

RG:RegisterClass("DRUID", DRUID)
