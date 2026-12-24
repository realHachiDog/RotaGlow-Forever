-- RotaGlow_Druid - LoadOnDemand Druid module (WoW: Forever 16001)

local RG = _G.RotaGlow
if not RG then return end

local DRUID = {
    starvedSpell = 5176, -- Wrath
    specNames = {
        [1] = "Balance",
        [2] = "Feral",
        [3] = "Restoration",
    },
    durations = {
        [8921]   = 12, -- Moonfire
        [5570]   = 12, -- Insect Swarm
        [1822]   = 9,  -- Rake
        [1079]   = 12, -- Rip
        [414644] = 15, -- Lacerate
        [770]    = 40, -- Faerie Fire
        [99]     = 30, -- Demoralizing Roar
        [16870]  = 15, -- Clearcasting
    },
    dots = {
        [8921]   = true,
        [5570]   = true,
        [1822]   = true,
        [1079]   = true,
        [414644] = true,
    },
    shortBuffs = {
        [16870] = 15, -- Clearcasting
    },
    playerScoped = {
        [16870] = true,
    },
    specs = {},
}

local function EvaluateDruid(ctx)
    local form = ctx.GetShapeshiftForm()
    local aoe  = ctx.SmartAoe()

    -- Bear Form (usually 1)
    if form == 1 then
        if not ctx.IsTrackedAuraActive(99) and aoe >= 2 and not ctx.IsSpellOnCooldown(99, true) then return 99 end -- Demoralizing Roar
        if (ctx.Stacks("target", 414644) < 5 or not ctx.IsTrackedAuraActive(414644)) and not ctx.IsSpellOnCooldown(414644, true) then
            return 414644 -- Lacerate
        end
        if aoe >= 2 and not ctx.IsSpellOnCooldown(779, true) then return 779 end -- Swipe
        if not ctx.IsSpellOnCooldown(6807, true) then return 6807 end            -- Maul
        if not ctx.IsSpellOnCooldown(414644, true) then return 414644 end        -- Lacerate
        return nil
    end

    -- Cat Form (usually 3)
    if form == 3 then
        local cp     = ctx.Power("combo_points")
        local energy = ctx.Power("energy")
        if ctx.HasSpell(1322605) and energy <= 60 and not ctx.IsSpellOnCooldown(1322605, true) then
            return 1322605 -- Shifting Power
        end
        if ctx.IsStealthed() and not ctx.IsSpellOnCooldown(6785, true) then return 6785 end -- Ravage
        if not ctx.IsTrackedAuraActive(770) and not ctx.IsSpellOnCooldown(770, true) then return 770 end -- Faerie Fire
        if cp >= 5 and not ctx.IsTrackedAuraActive(1079) and not ctx.IsSpellOnCooldown(1079, true) then return 1079 end -- Rip
        if cp >= 5 and not ctx.IsSpellOnCooldown(22568, true) then return 22568 end -- Ferocious Bite
        if not ctx.IsTrackedAuraActive(1822) and not ctx.IsSpellOnCooldown(1822, true) then return 1822 end -- Rake
        if not ctx.IsSpellOnCooldown(407995, true) then return 407995 end -- Primal Bite
        if not ctx.IsSpellOnCooldown(5221, true) then return 5221 end     -- Shred
        if not ctx.IsSpellOnCooldown(1082, true) then return 1082 end     -- Claw
        return nil
    end

    -- Caster / Moonkin Form
    if ctx.Power("mana", true) < 25 and not ctx.IsSpellOnCooldown(29166, true) then
        ctx.GlowDefensive(29166, true) -- Innervate
    end
    if not ctx.IsTrackedAuraActive(770) and not ctx.IsSpellOnCooldown(770, true) then return 770 end    -- Faerie Fire
    if not ctx.IsTrackedAuraActive(8921) and not ctx.IsSpellOnCooldown(8921, true) then return 8921 end -- Moonfire
    if not ctx.IsTrackedAuraActive(5570) and not ctx.IsSpellOnCooldown(5570, true) then return 5570 end -- Insect Swarm
    if not ctx.IsSpellOnCooldown(2912, true) then return 2912 end                                       -- Starfire
    if not ctx.IsSpellOnCooldown(5176, true) then return 5176 end                                       -- Wrath
    return nil
end

DRUID.specs[1] = EvaluateDruid
DRUID.specs[2] = EvaluateDruid
DRUID.specs[3] = EvaluateDruid

RG:RegisterClass("DRUID", DRUID)
