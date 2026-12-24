-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow - Core\CombatEngine.lua
-- Clean-room WoW: Forever (16001) secret-safe combat & rotation evaluation engine
-- Uses ONLY the active class module's spell durations (zero 30k-line table!).
-- Pure Lua 5.1 - Zero external libraries

local _, RG = ...

local IsSecretValue      = RG.IsSecretValue
local WipeTable          = RG.WipeTable
local GetSpellNameSafe   = RG.GetSpellNameSafe
local NormalizeSpellName = RG.NormalizeSpellName

local legacyGetSpellCooldown      = rawget(_G, "GetSpellCooldown")
local legacyCheckInteract         = rawget(_G, "CheckInteractDistance")
local legacyIsSpellInRange        = rawget(_G, "IsSpellInRange")
local legacyGetTotemInfo          = rawget(_G, "GetTotemInfo")
local legacyGetTotemDuration      = rawget(_G, "GetTotemDuration")
local legacyGetItemCooldown       = rawget(_G, "GetItemCooldown")
local legacyGetItemSpell          = rawget(_G, "GetItemSpell")
local legacyGetItemCount          = rawget(_G, "GetItemCount")
local legacyGetInventoryItemCD    = rawget(_G, "GetInventoryItemCooldown")
local legacyGetBaseCooldown       = rawget(_G, "GetSpellBaseCooldown")
local legacyCombatLogGetInfo      = rawget(_G, "CombatLogGetCurrentEventInfo")
local legacyIsSpellOverlayed      = rawget(_G, "IsSpellOverlayed")

local MECHANICAL_NAMES = {
    mechanical  = true,
    mechanisch  = true,
    ["mécanique"] = true,
    ["mecánico"]  = true,
    ["механизм"]  = true,
    ["기계"]      = true,
    ["机械"]      = true,
    ["機械"]      = true,
}

local BLEED_POISON_SPELLS = {
    [1943]    = true, -- Rupture (Rogue)
    [703]     = true, -- Garrote (Rogue)
    [1310703] = true, -- Venom (Rogue Forever)
    [1329283] = true, -- Shank (Rogue Forever)
    [1329549] = true, -- Shank (alt rank)
    [772]     = true, -- Rend (Warrior)
    [1079]    = true, -- Rip (Druid)
    [1822]    = true, -- Rake (Druid)
    [9005]    = true, -- Pounce (Druid)
    [1978]    = true, -- Serpent Sting (Hunter)
}

local immuneByTarget   = {} -- [unitKey] = { [normSpellName] = true }
local lastCastSpellKey = nil
local lastCastAt       = 0
local simulatingNext   = false
local simCount         = 0
local simSpellIds      = {}
local simSpellKeys     = {}

-- Time-To-Die (TTD) smoothed estimator state
local ttdTargetKey = nil
local ttdStartTime = 0
local ttdStartHp   = 0
local ttdEstimate  = 999

local function MatchesSimulated(spellId, normKey)
    if not simulatingNext or simCount == 0 then return false end
    for i = 1, simCount do
        if simSpellIds[i] == spellId then return true end
        local sk = simSpellKeys[i]
        if sk and normKey == sk then return true end
    end
    return false
end

local function ResetTTD()
    ttdTargetKey = nil
    ttdStartTime = 0
    ttdStartHp   = 0
    ttdEstimate  = 999
end

local function GetBaseCooldownMsSafe(spellId)
    if type(spellId) ~= "number" then return 0 end
    if C_Spell and C_Spell.GetSpellBaseCooldown then
        local ok, ms = pcall(C_Spell.GetSpellBaseCooldown, spellId)
        if ok and not IsSecretValue(ms) and type(ms) == "number" then return ms end
    end
    if type(legacyGetBaseCooldown) == "function" then
        local ok, ms = pcall(legacyGetBaseCooldown, spellId)
        if ok and not IsSecretValue(ms) and type(ms) == "number" then return ms end
    end
    return 0
end

local CLASS_INTERRUPTS = {
    ROGUE   = { 1766 },           -- Kick
    MAGE    = { 2139 },           -- Counterspell
    SHAMAN  = { 8042, 57994 },    -- Earth Shock / Wind Shear
    WARRIOR = { 6552, 72 },       -- Pummel / Shield Bash
    WARLOCK = { 19244, 19647 },   -- Spell Lock
    PRIEST  = { 15487 },          -- Silence
    HUNTER  = { 34490 },          -- Silencing Shot
    DRUID   = { 1238122, 16979 }, -- Feral Charge Interrupt (Forever / Classic)
    PALADIN = {},
}

local CLASS_MAGIC_DISPELS = {
    SHAMAN  = { 370 },   -- Purge
    PRIEST  = { 527 },   -- Dispel Magic
    MAGE    = { 30449 }, -- Spellsteal
    WARLOCK = { 19505 }, -- Devour Magic
}

local CLASS_ENRAGE_DISPELS = {
    HUNTER = { 19801 }, -- Tranquilizing Shot
    DRUID  = { 2908 },  -- Soothe
}

-- Curated Forever / Classic combat consumable rules (checked O(bar items) only)
local CONSUMABLE_RULES = {
    -- Healing potions & Healthstones (HP < 35%)
    [13446] = { kind = "hp", threshold = 35 }, -- Major Healing Potion
    [3928]  = { kind = "hp", threshold = 35 }, -- Superior Healing Potion
    [1710]  = { kind = "hp", threshold = 35 }, -- Greater Healing Potion
    [5512]  = { kind = "hp", threshold = 35 }, -- Healthstone
    [9421]  = { kind = "hp", threshold = 35 }, -- Major Healthstone
    [19013] = { kind = "hp", threshold = 35 }, -- Master Healthstone
    [19012] = { kind = "hp", threshold = 35 }, -- Master Healthstone (rank)
    [22103] = { kind = "hp", threshold = 35 }, -- Master Healthstone (rank)
    -- Mana potions & Runes (Mana < 35%)
    [13444] = { kind = "mana", threshold = 35 }, -- Major Mana Potion
    [13443] = { kind = "mana", threshold = 35 }, -- Superior Mana Potion
    [6149]  = { kind = "mana", threshold = 35 }, -- Greater Mana Potion
    [20520] = { kind = "mana", threshold = 35 }, -- Dark Rune
    [12662] = { kind = "mana", threshold = 35 }, -- Demonic Rune
    -- Offensive combat consumables
    [7676]  = { kind = "energy", class = "ROGUE", threshold = 40 }, -- Thistle Tea
    [13442] = { kind = "combat", class = "WARRIOR" },               -- Mighty Rage Potion
    [22839] = { kind = "combat" },                                  -- Destruction Potion
    [22838] = { kind = "combat" },                                  -- Haste Potion
}

-- Secret-safe reusable hidden Cooldown widget for DurationObject checks
local scratchCooldown = nil
local function IsDurationObjectActive(durObj)
    if durObj == nil then return false end
    if not scratchCooldown then
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:Hide()
        scratchCooldown = CreateFrame("Cooldown", nil, holder, "CooldownFrameTemplate")
    end
    if not scratchCooldown.SetCooldownFromDurationObject then return false end
    local ok = pcall(scratchCooldown.SetCooldownFromDurationObject, scratchCooldown, durObj)
    if not ok then return false end
    local shown = scratchCooldown:IsShown()
    scratchCooldown:SetCooldown(0, 0)
    return shown and true or false
end

-- Class-scoped cast/DoT expiry & stack cache
local trackedExpiry = {} -- [unitKey] = { [normSpellName] = expireTime }
local trackedStacks = {} -- [unitKey] = { [normSpellName] = { count = n, last = t } }
local viewerCache   = {} -- [spellId] = { ids = { [cooldownID] = category }, stamp = t }
local VIEWER_RESCAN = 5.0

local enemyPlates   = {} -- [unitToken] = true
local totemSlots    = {} -- [slot] = normSpellName

local AURA_CATEGORIES = { "TrackedBuff", "TrackedBar", "HiddenAura" }
local BUFF_VIEWERS    = { "BuffIconCooldownViewer", "BuffBarCooldownViewer" }

local function GetSafeTargetKey()
    if not (UnitExists and UnitExists("target")) then return nil end
    if C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret then
        local okS, isSec = pcall(C_Secrets.ShouldUnitIdentityBeSecret, "target")
        if okS and isSec then return "target" end
    end
    if UnitGUID then
        local ok, guid = pcall(UnitGUID, "target")
        if ok and not IsSecretValue(guid) and type(guid) == "string" and guid ~= "" then
            return guid
        end
    end
    return "target"
end

local function IsTargetAliveEnemy()
    if not (UnitExists and UnitExists("target")) then return false end
    if UnitIsDead then
        local okD, isDead = pcall(UnitIsDead, "target")
        if okD and not IsSecretValue(isDead) and isDead == true then return false end
    end
    if UnitCanAttack then
        local okA, canAtk = pcall(UnitCanAttack, "player", "target")
        if okA and not IsSecretValue(canAtk) then return canAtk == true end
    end
    return true
end

local function ShouldEvaluateRotation()
    local cfg = RG:EnsureDB()
    if not cfg.enabled or RG.paused then return false end
    local inCombat = (UnitAffectingCombat and UnitAffectingCombat("player")) or false
    if cfg.combatOnly and not inCombat then
        return false
    end
    if not IsTargetAliveEnemy() then
        return (not cfg.enemyTargetOnly) and inCombat
    end
    return true
end

local function IsPlayerScopedSpell(spellId)
    local mod = RG.activeClass
    if mod and mod.playerScoped and mod.playerScoped[spellId] then return true end
    if mod and mod.shortBuffs and mod.shortBuffs[spellId] then return true end
    local key = NormalizeSpellName(GetSpellNameSafe(spellId))
    if key and RG.playerScopedByName and RG.playerScopedByName[key] then return true end
    if key and RG.shortBuffByName and RG.shortBuffByName[key] then return true end
    if C_Spell and C_Spell.IsSpellHelpful then
        local ok, res = pcall(C_Spell.IsSpellHelpful, spellId)
        if ok and not IsSecretValue(res) and res == true then return true end
    end
    return false
end

local function GetClassSpellDuration(spellId)
    local mod = RG.activeClass
    if not mod then return 9 end
    if mod.durations and mod.durations[spellId] then return mod.durations[spellId] end
    if mod.shortBuffs and mod.shortBuffs[spellId] then return mod.shortBuffs[spellId] end
    local key = NormalizeSpellName(GetSpellNameSafe(spellId))
    if key and RG.durationByName and RG.durationByName[key] then
        return RG.durationByName[key]
    end
    return IsPlayerScopedSpell(spellId) and 60 or 9
end

local function CheckLiveUnitAura(unit, spellId)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    local wantedKey = NormalizeSpellName(GetSpellNameSafe(spellId))
    local filter = (unit == "player") and "HELPFUL" or "HARMFUL|PLAYER"
    local sawSecret = false
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
        if not ok then return nil end
        if not aura then break end
        if IsSecretValue(aura) or type(aura) ~= "table" then
            sawSecret = true
        else
            local sidSec, nmSec = IsSecretValue(aura.spellId), IsSecretValue(aura.name)
            if sidSec or nmSec then
                sawSecret = true
            else
                if aura.spellId == spellId then return true end
                if wantedKey and type(aura.name) == "string" and NormalizeSpellName(aura.name) == wantedKey then
                    return true
                end
            end
        end
    end
    if sawSecret then return nil end
    return false
end

local function ResolveViewerCooldownIDs(spellId)
    local now = GetTime()
    local cached = viewerCache[spellId]
    if cached and (next(cached.ids) ~= nil or (now - cached.stamp) < VIEWER_RESCAN) then
        return cached.ids
    end
    local ids = {}
    viewerCache[spellId] = { ids = ids, stamp = now }

    local cv = C_CooldownViewer
    if not (cv and cv.GetCooldownViewerCategorySet and cv.GetCooldownViewerCooldownInfo) then
        return ids
    end
    local cats = Enum and Enum.CooldownViewerCategory
    if type(cats) ~= "table" then return ids end

    local wantedName = NormalizeSpellName(GetSpellNameSafe(spellId))
    for i = 1, #AURA_CATEGORIES do
        local catId = cats[AURA_CATEGORIES[i]]
        if type(catId) == "number" then
            local okS, list = pcall(cv.GetCooldownViewerCategorySet, catId, true)
            if okS and type(list) == "table" then
                for j = 1, #list do
                    local cid = list[j]
                    local okI, info = pcall(cv.GetCooldownViewerCooldownInfo, cid)
                    if okI and type(info) == "table" and type(cid) == "number" then
                        local hit = (info.spellID == spellId or info.overrideSpellID == spellId)
                        if (not hit) and wantedName and type(info.spellID) == "number" then
                            hit = (NormalizeSpellName(GetSpellNameSafe(info.spellID)) == wantedName)
                        end
                        if (not hit) and type(info.linkedSpellIDs) == "table" then
                            for k = 1, #info.linkedSpellIDs do
                                if info.linkedSpellIDs[k] == spellId then hit = true; break end
                            end
                        end
                        if hit then ids[cid] = catId end
                    end
                end
            end
        end
    end
    return ids
end

local function CheckCooldownViewerAura(spellId)
    local ids = ResolveViewerCooldownIDs(spellId)
    if next(ids) == nil then return nil end
    local sawFalse = false
    for i = 1, #BUFF_VIEWERS do
        local viewer = rawget(_G, BUFF_VIEWERS[i])
        local pool = viewer and viewer.IsShown and viewer:IsShown() and viewer.itemFramePool
        if pool and pool.EnumerateActive then
            for item in pool:EnumerateActive() do
                local ok, cid = pcall(item.GetCooldownID, item)
                if ok and type(cid) == "number" and ids[cid] then
                    local active = item.isActive
                    if not IsSecretValue(active) then
                        if active == true then return true end
                        if active == false then sawFalse = true end
                    end
                end
            end
        end
    end
    if sawFalse then return false end
    return nil
end

-- Public Engine Query Functions
function RG:IsSpellProcced(spellId)
    if type(spellId) ~= "number" then return false end
    local rankId = self:ResolveHighestRank(spellId) or spellId
    if C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed then
        local ok, res = pcall(C_SpellActivationOverlay.IsSpellOverlayed, rankId)
        if ok and not IsSecretValue(res) and res == true then return true end
        if rankId ~= spellId then
            local ok2, res2 = pcall(C_SpellActivationOverlay.IsSpellOverlayed, spellId)
            if ok2 and not IsSecretValue(res2) and res2 == true then return true end
        end
    end
    if type(legacyIsSpellOverlayed) == "function" then
        local ok, res = pcall(legacyIsSpellOverlayed, rankId)
        if ok and not IsSecretValue(res) and res == true then return true end
        if rankId ~= spellId then
            local ok2, res2 = pcall(legacyIsSpellOverlayed, spellId)
            if ok2 and not IsSecretValue(res2) and res2 == true then return true end
        end
    end
    return false
end

function RG:IsTargetBossOrElite()
    if not (UnitExists and UnitExists("target")) then return false end
    if UnitClassification then
        local ok, cls = pcall(UnitClassification, "target")
        if ok and not IsSecretValue(cls) and (cls == "worldboss" or cls == "rareelite" or cls == "elite") then
            return true
        end
    end
    if UnitLevel then
        local okL, lvl = pcall(UnitLevel, "target")
        if okL and not IsSecretValue(lvl) and lvl == -1 then
            return true
        end
    end
    return false
end

local function UpdateTargetTTD()
    if not IsTargetAliveEnemy() or not (UnitHealth and UnitHealthMax) then
        ResetTTD()
        return
    end
    local okH, hp = pcall(UnitHealth, "target")
    local okM, mx = pcall(UnitHealthMax, "target")
    if not okH or not okM or IsSecretValue(hp) or IsSecretValue(mx)
        or type(hp) ~= "number" or type(mx) ~= "number" or mx <= 0
    then
        ttdEstimate = 999
        return
    end
    if hp <= 0 then
        ttdEstimate = 0
        return
    end
    local uKey = GetSafeTargetKey() or "target"
    local now = GetTime()
    if uKey ~= ttdTargetKey or hp > ttdStartHp then
        ttdTargetKey = uKey
        ttdStartTime = now
        ttdStartHp   = hp
        ttdEstimate  = 999
        return
    end
    local dt = now - ttdStartTime
    local dropped = ttdStartHp - hp
    if dt >= 1.5 and dropped > 0 then
        local rawTtd = hp / (dropped / dt)
        if ttdEstimate >= 900 then
            ttdEstimate = rawTtd
        else
            ttdEstimate = (0.65 * ttdEstimate) + (0.35 * rawTtd)
        end
        if ttdEstimate > 999 then ttdEstimate = 999 end
    end
end

function RG:GetTargetTTD()
    return ttdEstimate
end

function RG:GetTargetCreatureType()
    if not (UnitExists and UnitExists("target") and UnitCreatureType) then return nil end
    local ok, cType = pcall(UnitCreatureType, "target")
    if ok and not IsSecretValue(cType) and type(cType) == "string" and cType ~= "" then
        return string.lower(cType)
    end
    return nil
end

function RG:IsSpellImmuneOnTarget(spellId)
    local cfg = RG:EnsureDB()
    if not cfg.smartImmuneSkip or type(spellId) ~= "number" or not IsTargetAliveEnemy() then
        return false
    end
    if BLEED_POISON_SPELLS[spellId] then
        local cType = self:GetTargetCreatureType()
        if cType and MECHANICAL_NAMES[cType] then
            return true
        end
    end
    local key = NormalizeSpellName(GetSpellNameSafe(spellId))
    if not key then return false end
    local uKey = GetSafeTargetKey()
    if uKey and immuneByTarget[uKey] and immuneByTarget[uKey][key] then
        return true
    end
    if immuneByTarget["target"] and immuneByTarget["target"][key] then
        return true
    end
    return false
end

local function MarkTargetImmune(spellKey, destKey)
    if type(spellKey) ~= "string" or spellKey == "" then return end
    local uKey = (type(destKey) == "string" and destKey ~= "") and destKey or GetSafeTargetKey() or "target"
    local tbl = immuneByTarget[uKey]
    if not tbl then
        tbl = {}
        immuneByTarget[uKey] = tbl
    end
    if tbl[spellKey] then return end
    tbl[spellKey] = true
    if RG.EvaluateRotation then RG:EvaluateRotation() end
end

function RG:IsTrackedAuraActive(spellId)
    if type(spellId) ~= "number" then return false end
    local isPlayerScoped = IsPlayerScopedSpell(spellId)
    local normKey = NormalizeSpellName(GetSpellNameSafe(spellId))

    -- 1+1 / 1+2 lookahead dry-run simulation
    if MatchesSimulated(spellId, normKey) then
        if not isPlayerScoped then return true end
        local mod = RG.activeClass
        if (mod and mod.shortBuffs and mod.shortBuffs[spellId]) or (normKey and RG.shortBuffByName and RG.shortBuffByName[normKey]) then
            return true
        end
    end

    if (not isPlayerScoped) and self:IsSpellImmuneOnTarget(spellId) then
        return true
    end

    local unit = isPlayerScoped and "player" or "target"
    if unit == "target" and not IsTargetAliveEnemy() then return false end

    -- 1. Live aura check when not in secret combat mode
    local inCombat = (UnitAffectingCombat and UnitAffectingCombat("player")) or false
    if not inCombat then
        local live = CheckLiveUnitAura(unit, spellId)
        if live ~= nil then return live end
    end

    -- 2. Blizzard CooldownViewer aura check (Forever 16001)
    if GetCVar and GetCVar("cooldownViewerEnabled") == "1" then
        local cvActive = CheckCooldownViewerAura(spellId)
        if cvActive == true then return true end
    end

    -- 3. Cast-tracked timer fallback (keyed by target GUID or "target")
    if not normKey then return false end
    local uKey = (unit == "player") and "player" or GetSafeTargetKey()
    if uKey and trackedExpiry[uKey] then
        local exp = trackedExpiry[uKey][normKey]
        if exp and GetTime() < exp then return true end
    end
    if unit == "target" and uKey ~= "target" and trackedExpiry["target"] then
        local exp = trackedExpiry["target"][normKey]
        if exp and GetTime() < exp then return true end
    end
    return false
end

function RG:IsSpellOnCooldown(spellId, ignoreGcd)
    if type(spellId) ~= "number" then return true end

    -- 1+1 / 1+2 lookahead dry-run simulation
    if simulatingNext then
        local normKey = NormalizeSpellName(GetSpellNameSafe(spellId))
        if MatchesSimulated(spellId, normKey) and GetBaseCooldownMsSafe(spellId) > 1500 then
            return true
        end
    end

    if (not IsPlayerScopedSpell(spellId)) and self:IsSpellImmuneOnTarget(spellId) then
        return true
    end

    local rankId = self:ResolveHighestRank(spellId)
    if not rankId then return true end

    if C_Spell and C_Spell.IsSpellUsable then
        local okU, usable = pcall(C_Spell.IsSpellUsable, rankId)
        if okU and not IsSecretValue(usable) and usable == false then
            return true
        end
    end

    if C_Spell and C_Spell.GetSpellCooldownDuration then
        local okD, durObj = pcall(C_Spell.GetSpellCooldownDuration, rankId, ignoreGcd)
        if okD and durObj ~= nil then
            return IsDurationObjectActive(durObj)
        end
    end

    if C_Spell and C_Spell.GetSpellCooldown then
        local okC, info = pcall(C_Spell.GetSpellCooldown, rankId)
        if okC and type(info) == "table" and not IsSecretValue(info.startTime) and not IsSecretValue(info.duration) then
            local st, dur = info.startTime or 0, info.duration or 0
            if dur <= (ignoreGcd and 1.6 or 0) then return false end
            return (st + dur - GetTime()) > 0
        end
    elseif type(legacyGetSpellCooldown) == "function" then
        local okC, st, dur = pcall(legacyGetSpellCooldown, rankId)
        if okC and not IsSecretValue(st) and not IsSecretValue(dur) then
            if (dur or 0) <= (ignoreGcd and 1.6 or 0) then return false end
            return ((st or 0) + (dur or 0) - GetTime()) > 0
        end
    end
    return false
end

function RG:GetPower(resource, isPercent)
    local ptEnum = Enum and Enum.PowerType
    local mapped = resource
    if resource == "mana" then mapped = "Mana"
    elseif resource == "energy" then mapped = "Energy"
    elseif resource == "rage" then mapped = "Rage"
    elseif resource == "combo_points" then mapped = "ComboPoints"
    end
    local pType = ptEnum and ptEnum[mapped] or 0
    local ok, cur = pcall(UnitPower, "player", pType)
    if not ok or IsSecretValue(cur) or type(cur) ~= "number" then
        if mapped == "Mana" or mapped == "Energy" or mapped == "Rage" then return math.huge end
        return (mapped == "ComboPoints") and 0 or 1
    end
    if not isPercent then return cur end
    local okM, maxVal = pcall(UnitPowerMax, "player", pType)
    if not okM or IsSecretValue(maxVal) or type(maxVal) ~= "number" or maxVal <= 0 then
        return 0
    end
    return (cur / maxVal) * 100
end

local function ReadLiveAuraStacks(unit, spellId)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    local wantedKey = NormalizeSpellName(GetSpellNameSafe(spellId))
    local filter = (unit == "player") and "HELPFUL" or "HARMFUL|PLAYER"
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
        if not ok or not aura then break end
        if not IsSecretValue(aura) and type(aura) == "table" then
            if not IsSecretValue(aura.spellId) and not IsSecretValue(aura.name) then
                local hit = (aura.spellId == spellId)
                if (not hit) and wantedKey and type(aura.name) == "string" and NormalizeSpellName(aura.name) == wantedKey then
                    hit = true
                end
                if hit then
                    local apps = aura.applications
                    if not IsSecretValue(apps) and type(apps) == "number" then
                        return (apps > 0) and apps or 1
                    end
                    return 1
                end
            end
        end
    end
    return nil
end

function RG:GetStacks(unit, spellId)
    if type(spellId) ~= "number" then return 0 end
    local targetUnit = (unit == "player" or IsPlayerScopedSpell(spellId)) and "player" or "target"
    local inCombat = (UnitAffectingCombat and UnitAffectingCombat("player")) or false
    if not inCombat then
        local liveStacks = ReadLiveAuraStacks(targetUnit, spellId)
        if liveStacks ~= nil then return liveStacks end
    end
    local key = NormalizeSpellName(GetSpellNameSafe(spellId))
    local uKey = (targetUnit == "player") and "player" or GetSafeTargetKey()
    if uKey and key and trackedStacks[uKey] and trackedStacks[uKey][key] then
        local st = trackedStacks[uKey][key]
        if (GetTime() - st.last) <= GetClassSpellDuration(spellId) then
            return st.count
        end
    end
    return self:IsTrackedAuraActive(spellId) and 1 or 0
end

function RG:GetEnemyPlateCount()
    local cnt = 0
    for unit in pairs(enemyPlates) do
        if UnitExists and UnitExists(unit) then
            local dead = false
            if UnitIsDead then
                local okD, d = pcall(UnitIsDead, unit)
                dead = (okD and not IsSecretValue(d) and d == true)
            end
            local atk = true
            if UnitCanAttack then
                local okA, a = pcall(UnitCanAttack, "player", unit)
                atk = (not okA) or IsSecretValue(a) or (a == true)
            end
            if not dead and atk then cnt = cnt + 1 end
        else
            enemyPlates[unit] = nil
        end
    end
    return cnt
end

function RG:GetSmartAoe()
    local cfg = RG:EnsureDB()
    if cfg.forceSingleTarget then
        return IsTargetAliveEnemy() and 1 or 0
    end
    if type(cfg.forceTargetCount) == "number" and cfg.forceTargetCount >= 1 then
        return cfg.forceTargetCount
    end
    local cnt = self:GetEnemyPlateCount()
    if cnt == 0 and IsTargetAliveEnemy() then return 1 end
    return cnt
end

function RG:IsTargetCastingInterruptible()
    if not IsTargetAliveEnemy() then return false end
    if UnitCastingInfo then
        local ok, name, _, _, _, _, _, _, notInterruptible = pcall(UnitCastingInfo, "target")
        if ok and not IsSecretValue(name) and type(name) == "string" and name ~= "" then
            if IsSecretValue(notInterruptible) or notInterruptible ~= true then
                return true
            end
        end
    end
    if UnitChannelInfo then
        local ok, name, _, _, _, _, _, notInterruptible = pcall(UnitChannelInfo, "target")
        if ok and not IsSecretValue(name) and type(name) == "string" and name ~= "" then
            if IsSecretValue(notInterruptible) or notInterruptible ~= true then
                return true
            end
        end
    end
    return false
end

function RG:GetTargetDispelNeed()
    if not IsTargetAliveEnemy() or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then
        return false, false
    end
    local needMagic, needEnrage = false, false
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HELPFUL")
        if not ok or not aura then break end
        if not IsSecretValue(aura) and type(aura) == "table" then
            if not needMagic then
                if not IsSecretValue(aura.isStealable) and aura.isStealable == true then
                    needMagic = true
                elseif not IsSecretValue(aura.dispelName) and aura.dispelName == "Magic" then
                    needMagic = true
                end
            end
            if not needEnrage then
                if not IsSecretValue(aura.dispelName) and aura.dispelName == "Enrage" then
                    needEnrage = true
                end
            end
            if needMagic and needEnrage then break end
        end
    end
    return needMagic, needEnrage
end

local function GetItemSpellIdSafe(itemId)
    if type(itemId) ~= "number" then return nil, false end
    if C_Item and C_Item.GetItemSpell then
        local ok, spName, spId = pcall(C_Item.GetItemSpell, itemId)
        if ok then
            local hasSpell = (not IsSecretValue(spName) and type(spName) == "string" and spName ~= "")
                or (not IsSecretValue(spId) and type(spId) == "number" and spId > 0)
            local sid = (not IsSecretValue(spId) and type(spId) == "number" and spId > 0) and spId or nil
            return sid, hasSpell
        end
    end
    if type(legacyGetItemSpell) == "function" then
        local ok, spName, spId = pcall(legacyGetItemSpell, itemId)
        if ok then
            local hasSpell = (not IsSecretValue(spName) and type(spName) == "string" and spName ~= "")
                or (not IsSecretValue(spId) and type(spId) == "number" and spId > 0)
            local sid = (not IsSecretValue(spId) and type(spId) == "number" and spId > 0) and spId or nil
            return sid, hasSpell
        end
    end
    return nil, false
end

local function IsItemReady(itemId, slotId)
    if type(itemId) ~= "number" then return false end
    if slotId and type(legacyGetInventoryItemCD) == "function" then
        local ok, st, dur, enable = pcall(legacyGetInventoryItemCD, "player", slotId)
        if ok and not IsSecretValue(st) and not IsSecretValue(dur) and not IsSecretValue(enable) then
            if enable == 0 then return false end
            if (dur or 0) <= 1.6 then return true end
            return ((st or 0) + (dur or 0) - GetTime()) <= 0
        end
        return false
    end

    if C_Item and C_Item.GetItemCount then
        local okC, cnt = pcall(C_Item.GetItemCount, itemId)
        if okC and not IsSecretValue(cnt) and type(cnt) == "number" and cnt <= 0 then
            return false
        end
    elseif type(legacyGetItemCount) == "function" then
        local okC, cnt = pcall(legacyGetItemCount, itemId)
        if okC and not IsSecretValue(cnt) and type(cnt) == "number" and cnt <= 0 then
            return false
        end
    end

    if C_Container and C_Container.GetItemCooldown then
        local ok, st, dur, enable = pcall(C_Container.GetItemCooldown, itemId)
        if ok and not IsSecretValue(st) and not IsSecretValue(dur) and not IsSecretValue(enable) then
            if enable == 0 then return false end
            if (dur or 0) <= 1.6 then return true end
            return ((st or 0) + (dur or 0) - GetTime()) <= 0
        end
    elseif type(legacyGetItemCooldown) == "function" then
        local ok, st, dur, enable = pcall(legacyGetItemCooldown, itemId)
        if ok and not IsSecretValue(st) and not IsSecretValue(dur) and not IsSecretValue(enable) then
            if enable == 0 then return false end
            if (dur or 0) <= 1.6 then return true end
            return ((st or 0) + (dur or 0) - GetTime()) <= 0
        end
    end
    return false
end

local function ListHasItem(list, itemId)
    for i = 1, #list do
        if list[i].itemId == itemId then return true end
    end
    return false
end

local function ListHasKind(list, kind)
    for i = 1, #list do
        if list[i].kind == kind then return true end
    end
    return false
end

local function AppendReadyTrinkets(list, cfg)
    if not GetInventoryItemID then return end
    if cfg.bossOnlyCooldowns and (not RG:IsTargetBossOrElite()) and RG:GetTargetTTD() < 25 then
        return
    end
    for slot = 13, 14 do
        local ok, itemId = pcall(GetInventoryItemID, "player", slot)
        if ok and not IsSecretValue(itemId) and type(itemId) == "number" and itemId > 0 then
            local spId, hasOnUse = GetItemSpellIdSafe(itemId)
            if hasOnUse and IsItemReady(itemId, slot) and not ListHasItem(list, itemId) then
                local btns = RG.GetButtonsForItem and RG:GetButtonsForItem(itemId, slot, spId) or nil
                if (btns and #btns > 0) or cfg.hudEnabled then
                    list[#list + 1] = { kind = "trinket", itemId = itemId, slotId = slot, spellId = spId }
                end
            end
        end
    end
end

local function AppendReadyConsumables(list, classFile, cfg)
    if not RG.buttonsByItemId or next(RG.buttonsByItemId) == nil then return end
    local hpPct = nil
    local manaPct = nil
    local energyVal = nil
    local allowOffensive = (not cfg.bossOnlyCooldowns) or RG:IsTargetBossOrElite() or RG:GetTargetTTD() >= 25
    for itemId, btns in pairs(RG.buttonsByItemId) do
        local rule = CONSUMABLE_RULES[itemId]
        if rule and btns and #btns > 0 and not ListHasItem(list, itemId) then
            if (not rule.class) or rule.class == classFile then
                local okCond = false
                if rule.kind == "hp" then
                    if hpPct == nil then
                        if UnitHealth and UnitHealthMax then
                            local okH, hp = pcall(UnitHealth, "player")
                            local okM, mx = pcall(UnitHealthMax, "player")
                            if okH and okM and not IsSecretValue(hp) and not IsSecretValue(mx) and type(hp) == "number" and type(mx) == "number" and mx > 0 then
                                hpPct = (hp / mx) * 100
                            else
                                hpPct = 100
                            end
                        else
                            hpPct = 100
                        end
                    end
                    okCond = (hpPct < (cfg.hpThreshold or rule.threshold))
                elseif rule.kind == "mana" then
                    if manaPct == nil then manaPct = RG:GetPower("mana", true) end
                    okCond = (manaPct < (cfg.manaThreshold or rule.threshold))
                elseif rule.kind == "energy" then
                    if energyVal == nil then energyVal = RG:GetPower("energy", false) end
                    okCond = (energyVal < rule.threshold)
                elseif rule.kind == "combat" then
                    okCond = allowOffensive
                end
                if okCond and IsItemReady(itemId, nil) then
                    local spId = GetItemSpellIdSafe(itemId)
                    list[#list + 1] = { kind = "consumable", itemId = itemId, spellId = spId }
                end
            end
        end
    end
end

function RG:IsSpellInRangeSafe(spellId)
    if type(spellId) ~= "number" or not (UnitExists and UnitExists("target")) then
        return nil
    end
    local checkId = (self.ResolveHighestRank and self:ResolveHighestRank(spellId)) or spellId
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, res = pcall(C_Spell.IsSpellInRange, checkId, "target")
        if ok and not IsSecretValue(res) and res ~= nil then
            return (res == true or res == 1)
        end
    end
    if type(legacyIsSpellInRange) == "function" then
        local nm = GetSpellNameSafe(checkId)
        if nm then
            local ok, res = pcall(legacyIsSpellInRange, nm, "target")
            if ok and not IsSecretValue(res) and res ~= nil then
                return (res == 1 or res == true)
            end
        end
    end
    return nil
end

function RG:IsNear(yards)
    if not (UnitExists and UnitExists("target")) then return false end
    local mod = RG.activeClass
    -- Check exact targeted 5-yd melee spell range first so Charge/Intercept
    -- still fire cleanly between 8 and 10 yards instead of being masked by CheckInteractDistance.
    if yards <= 8 and mod then
        if type(mod.meleeRangeSpells) == "table" then
            for i = 1, #mod.meleeRangeSpells do
                local sid = mod.meleeRangeSpells[i]
                if self:IsSpellKnownByNameOrId(sid) then
                    local inRng = self:IsSpellInRangeSafe(sid)
                    if inRng ~= nil then return inRng end
                end
            end
        end
        if mod.starvedSpell then
            local inRng = self:IsSpellInRangeSafe(mod.starvedSpell)
            if inRng ~= nil then return inRng end
        end
    end
    if type(legacyCheckInteract) == "function" then
        local idx = (yards <= 10) and 3 or ((yards <= 12) and 2 or ((yards <= 28) and 1 or nil))
        if idx then
            local ok, res = pcall(legacyCheckInteract, "target", idx)
            if ok and not IsSecretValue(res) and res ~= nil then return res == true end
        end
    end
    return false
end

function RG:IsStarved()
    local mod = RG.activeClass
    local sid = mod and mod.starvedSpell
    if not sid then return false end
    local rankId = self:ResolveHighestRank(sid) or sid
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, _, noPower = pcall(C_Spell.IsSpellUsable, rankId)
        if ok and not IsSecretValue(noPower) and noPower == true then return true end
    end
    return false
end

function RG:IsTotemActive(spellId)
    local key = NormalizeSpellName(GetSpellNameSafe(spellId))
    if not key then return false end
    for slot = 1, 4 do
        if totemSlots[slot] == key then
            if type(legacyGetTotemDuration) == "function" then
                local ok, dur = pcall(legacyGetTotemDuration, slot)
                if ok and (IsSecretValue(dur) or dur ~= nil) then return true end
            else
                return true
            end
        end
    end
    return false
end

-- MaxDps-compatible formula context (works with both ctx:Method() and ctx.Method())
local pendingSecondary = {}
local lookaheadScratch = {}
local pendingPool = false
local function AddSecondary(kind, spellId, enable)
    if simulatingNext then return end
    if enable == false or type(spellId) ~= "number" then return end
    pendingSecondary[#pendingSecondary + 1] = { kind = kind, spellId = spellId }
end

local spellsProxy = setmetatable({}, {
    __index = function(_, spellId)
        return RG:HasSpellOnBars(spellId)
    end,
})

local ctx = { Spells = spellsProxy }
local function MakeCtxFn(fn)
    return function(a, b, c)
        if a == ctx then return fn(b, c) end
        return fn(a, b)
    end
end
ctx.IsTrackedAuraActive     = MakeCtxFn(function(spellId) return RG:IsTrackedAuraActive(spellId) end)
ctx.IsSpellOnCooldown       = MakeCtxFn(function(spellId, ignoreGcd) return RG:IsSpellOnCooldown(spellId, ignoreGcd) end)
ctx.Power                   = MakeCtxFn(function(res, pct) return RG:GetPower(res, pct) end)
ctx.Stacks                  = MakeCtxFn(function(unit, spellId) return RG:GetStacks(unit, spellId) end)
ctx.SmartAoe                = MakeCtxFn(function() return RG:GetSmartAoe() end)
ctx.Near                    = MakeCtxFn(function(yards) return RG:IsNear(yards or 10) end)
ctx.InRange                 = MakeCtxFn(function(spellId) return RG:IsSpellInRangeSafe(spellId) end)
ctx.Starved                 = MakeCtxFn(function() return RG:IsStarved() end)
ctx.IsTotemActive           = MakeCtxFn(function(spellId) return RG:IsTotemActive(spellId) end)
ctx.HasSpell                = MakeCtxFn(function(spellId) return RG:HasSpellOnBars(spellId) end)
ctx.IsSecret                = MakeCtxFn(function(v) return IsSecretValue(v) end)
ctx.issecretvalue           = ctx.IsSecret
ctx.GetShapeshiftForm       = MakeCtxFn(function() return (GetShapeshiftForm and GetShapeshiftForm()) or 0 end)
ctx.IsStealthed             = MakeCtxFn(function() return (IsStealthed and IsStealthed()) and true or false end)
ctx.HealthPercent           = MakeCtxFn(function(unit)
    local u = unit or "player"
    if not (UnitHealth and UnitHealthMax) then return 100 end
    local okH, hp = pcall(UnitHealth, u)
    local okM, mx = pcall(UnitHealthMax, u)
    if not okH or not okM or IsSecretValue(hp) or IsSecretValue(mx) or type(hp) ~= "number" or type(mx) ~= "number" or mx <= 0 then
        return 100
    end
    return (hp / mx) * 100
end)
ctx.GlowCooldown            = MakeCtxFn(function(spellId, enable) AddSecondary("cooldown", spellId, enable) end)
ctx.GlowDefensive           = MakeCtxFn(function(spellId, enable) AddSecondary("defensive", spellId, enable) end)
ctx.GlowDefensiveHPMidnight = ctx.GlowDefensive
ctx.GlowInterrupt           = MakeCtxFn(function(spellId, enable) AddSecondary("interrupt", spellId, enable) end)
ctx.CanInterrupt            = MakeCtxFn(function() return RG:IsTargetCastingInterruptible() end)
ctx.CanDispelMagic          = MakeCtxFn(function() local m = RG:GetTargetDispelNeed(); return m end)
ctx.CanDispelEnrage         = MakeCtxFn(function() local _, e = RG:GetTargetDispelNeed(); return e end)
ctx.GlowDispel              = MakeCtxFn(function(spellId, enable) AddSecondary("dispel", spellId, enable) end)
ctx.Pool                    = MakeCtxFn(function(enable)
    if simulatingNext then return end
    pendingPool = (enable ~= false)
end)
ctx.IsTargetImmune          = MakeCtxFn(function(spellId) return RG:IsSpellImmuneOnTarget(spellId) end)
ctx.CreatureType            = MakeCtxFn(function() return RG:GetTargetCreatureType() end)
ctx.TimeToDie               = MakeCtxFn(function() return RG:GetTargetTTD() end)
ctx.IsBossOrElite           = MakeCtxFn(function() return RG:IsTargetBossOrElite() end)
ctx.IsProcced               = MakeCtxFn(function(spellId) return RG:IsSpellProcced(spellId) end)
ctx.HpThreshold             = MakeCtxFn(function() return RG:EnsureDB().hpThreshold end)
ctx.ManaThreshold           = MakeCtxFn(function() return RG:EnsureDB().manaThreshold end)
ctx.GlowItem                = MakeCtxFn(function(itemId, enable)
    if simulatingNext then return end
    if enable == false or type(itemId) ~= "number" then return end
    local spId = GetItemSpellIdSafe(itemId)
    pendingSecondary[#pendingSecondary + 1] = { kind = "consumable", itemId = itemId, spellId = spId }
end)
RG.FormulaContext = ctx

local function GetPoolInfo(self, classFile, specIdx)
    local function pickKnown(ids)
        for i = 1, #ids do
            if self:IsSpellKnownByNameOrId(ids[i]) then return ids[i] end
        end
        return nil
    end

    if classFile == "WARRIOR" then
        local rage = self:GetPower("rage", false)
        if rage == math.huge then return false, nil, 0 end
        local spender, needed
        if specIdx == 1 and self:IsSpellKnownByNameOrId(12294) then
            spender, needed = 12294, 30 -- Mortal Strike
        elseif specIdx == 2 and self:IsSpellKnownByNameOrId(23881) then
            spender, needed = 23881, 30 -- Bloodthirst
        elseif specIdx == 3 and self:IsSpellKnownByNameOrId(23922) then
            spender, needed = 23922, 20 -- Shield Slam
        else
            spender, needed = pickKnown({ 12294, 23881, 23922, 78 }), 15
        end
        if spender and rage < needed then
            return true, spender, math.max(0, math.min(1, rage / needed))
        end
        return false, spender, 1
    elseif classFile == "ROGUE" then
        local energy = self:GetPower("energy", false)
        if energy == math.huge then return false, nil, 0 end
        local spender = pickKnown({ 399956, 16511, 1752 })
        if spender and energy < 40 then
            return true, spender, math.max(0, math.min(1, energy / 40))
        end
        return false, spender, 1
    elseif classFile == "DRUID" then
        local form = (GetShapeshiftForm and GetShapeshiftForm()) or 0
        if form == 3 then
            local energy = self:GetPower("energy", false)
            if energy == math.huge then return false, nil, 0 end
            local spender = pickKnown({ 5221, 1082 })
            if spender and energy < 40 then
                return true, spender, math.max(0, math.min(1, energy / 40))
            end
            return false, spender, 1
        elseif form == 1 then
            local rage = self:GetPower("rage", false)
            if rage == math.huge then return false, nil, 0 end
            local spender = pickKnown({ 6807, 779 })
            if spender and rage < 20 then
                return true, spender, math.max(0, math.min(1, rage / 20))
            end
            return false, spender, 1
        end
    end

    if self:IsStarved() then
        local manaPct = self:GetPower("mana", true)
        local pct = (manaPct == math.huge) and 0 or math.max(0, math.min(1, manaPct / 100))
        return true, self.activeClass and self.activeClass.starvedSpell or nil, pct
    end
    return false, nil, 0
end

local lastErrorAt = 0
function RG:EvaluateRotation()
    local cfg = RG:EnsureDB()
    local cf = self.activeClassFile or RG.GetPlayerClassFile()
    local specIdx, _, specFn = self:GetActiveSpecInfo()
    local customFn = RG.GetActiveCustomRotation and RG:GetActiveCustomRotation(cf, specIdx) or nil
    if not cfg.enabled or (not customFn and not self.activeClass) then
        if self.ClearRotationGlows then self:ClearRotationGlows() end
        if self.ClearSecondaryGlows then self:ClearSecondaryGlows() end
        if self.UpdateHudDisplay then self:UpdateHudDisplay(nil, nil, nil, false, nil, 0) end
        return
    end
    if not ShouldEvaluateRotation() then
        if not IsTargetAliveEnemy() then
            if trackedExpiry["target"] then WipeTable(trackedExpiry["target"]) end
            if trackedStacks["target"] then WipeTable(trackedStacks["target"]) end
            ResetTTD()
        end
        if self.ClearRotationGlows then self:ClearRotationGlows() end
        if self.ClearSecondaryGlows then self:ClearSecondaryGlows() end
        if self.UpdateHudDisplay then self:UpdateHudDisplay(nil, nil, nil, false, nil, 0) end
        return
    end

    UpdateTargetTTD()

    local activeFn = customFn or specFn
    if type(activeFn) ~= "function" then return end

    WipeTable(pendingSecondary)
    WipeTable(lookaheadScratch)
    pendingPool = false
    local ok, nextSpellId, poolArg = pcall(activeFn, ctx)
    if not ok then
        local now = GetTime()
        if (now - lastErrorAt) > 10 then
            lastErrorAt = now
            RG.Print("|cffF56565Rotation error:|r " .. tostring(nextSpellId))
        end
        return
    end

    local primaryId = nil
    local poolSpellId = nil
    local poolPct = 0
    local inCombat = (UnitAffectingCombat and UnitAffectingCombat("player")) or false

    if nextSpellId == "POOL" then
        pendingPool = true
        local _, fbSpell, fbPct = GetPoolInfo(self, cf, specIdx)
        poolSpellId = (type(poolArg) == "number") and poolArg or fbSpell or (self.activeClass and self.activeClass.starvedSpell) or nil
        poolPct = fbPct or 0
    elseif type(nextSpellId) == "number" then
        primaryId = nextSpellId
    end

    if primaryId == nil and (not pendingPool) and inCombat then
        local shouldPool, spId, pct = GetPoolInfo(self, cf, specIdx)
        if shouldPool then
            pendingPool = true
            poolSpellId = spId
            poolPct = pct or 0
        end
    end

    -- Multi-step dry-run lookahead (1..5 total HUD queue icons, zero side effects)
    local seedId = primaryId or (pendingPool and poolSpellId) or nil
    local qSize = cfg.hudQueueSize or 2
    if seedId and cfg.hudEnabled and not cfg.cdOnlyMode and qSize >= 2 then
        local maxLook = math.min(4, qSize - 1)
        local prevId = seedId
        simulatingNext = true
        for step = 1, maxLook do
            simCount = step
            simSpellIds[step] = prevId
            simSpellKeys[step] = NormalizeSpellName(GetSpellNameSafe(prevId))
            local okS, nextId = pcall(activeFn, ctx)
            if okS and type(nextId) == "number" then
                lookaheadScratch[step] = nextId
                prevId = nextId
            else
                break
            end
        end
        simulatingNext = false
        simCount = 0
        WipeTable(simSpellIds)
        WipeTable(simSpellKeys)
    end

    -- Automatic interrupt detection (target castbar)
    if cfg.showInterrupts and self:IsTargetCastingInterruptible() and not ListHasKind(pendingSecondary, "interrupt") then
        local mod = self.activeClass
        local intList = (mod and mod.interrupts) or (cf and CLASS_INTERRUPTS[cf])
        if type(intList) == "table" then
            for i = 1, #intList do
                local sid = intList[i]
                local usableOnUi = self:HasSpellOnBars(sid) or (cfg.hudEnabled and self:IsSpellKnownByNameOrId(sid))
                if usableOnUi and not self:IsSpellOnCooldown(sid, true) then
                    pendingSecondary[#pendingSecondary + 1] = { kind = "interrupt", spellId = sid }
                    break
                end
            end
        end
    end

    -- Automatic offensive dispel / purge / spellsteal / tranq shot detection
    if cfg.showDispels and not ListHasKind(pendingSecondary, "dispel") then
        local needMagic, needEnrage = self:GetTargetDispelNeed()
        if needMagic and cf and CLASS_MAGIC_DISPELS[cf] then
            local list = CLASS_MAGIC_DISPELS[cf]
            for i = 1, #list do
                local sid = list[i]
                local usableOnUi = self:HasSpellOnBars(sid) or (cfg.hudEnabled and self:IsSpellKnownByNameOrId(sid))
                if usableOnUi and not self:IsSpellOnCooldown(sid, true) then
                    pendingSecondary[#pendingSecondary + 1] = { kind = "dispel", spellId = sid }
                    break
                end
            end
        end
        if needEnrage and cf and CLASS_ENRAGE_DISPELS[cf] and not ListHasKind(pendingSecondary, "dispel") then
            local list = CLASS_ENRAGE_DISPELS[cf]
            for i = 1, #list do
                local sid = list[i]
                local usableOnUi = self:HasSpellOnBars(sid) or (cfg.hudEnabled and self:IsSpellKnownByNameOrId(sid))
                if usableOnUi and not self:IsSpellOnCooldown(sid, true) then
                    pendingSecondary[#pendingSecondary + 1] = { kind = "dispel", spellId = sid }
                    break
                end
            end
        end
    end

    if inCombat then
        if cfg.showTrinkets then
            AppendReadyTrinkets(pendingSecondary, cfg)
        end
        if cfg.showConsumables then
            AppendReadyConsumables(pendingSecondary, cf, cfg)
        end
    end

    if self.ApplyRotationGlows then
        self:ApplyRotationGlows(primaryId, pendingSecondary, lookaheadScratch, pendingPool, poolSpellId, poolPct)
    end
end

local rotTicker = nil
function RG:StopRotationLoop()
    if rotTicker and rotTicker.Cancel then
        pcall(rotTicker.Cancel, rotTicker)
    end
    rotTicker = nil
    if self.ClearRotationGlows then self:ClearRotationGlows() end
    if self.ClearSecondaryGlows then self:ClearSecondaryGlows() end
    if self.UpdateHudDisplay then self:UpdateHudDisplay(nil, nil, nil, false, nil, 0) end
end

function RG:StartRotationLoop()
    local cfg = RG:EnsureDB()
    if not cfg.enabled then return end
    if rotTicker then return end
    if C_Timer and C_Timer.NewTicker then
        rotTicker = C_Timer.NewTicker(cfg.interval, function()
            RG:EvaluateRotation()
        end)
    end
    self:EvaluateRotation()
end

function RG:RestartRotationLoop()
    self:StopRotationLoop()
    self:StartRotationLoop()
end

function RG:DebugCombat()
    local uKey = GetSafeTargetKey() or "none"
    local trackedCnt = 0
    for _, tbl in pairs(trackedExpiry) do
        for _ in pairs(tbl) do trackedCnt = trackedCnt + 1 end
    end
    RG.Print(string.format("  CombatDebug: targetKey=%s aliveEnemy=%s trackedTimers=%d smartAoE=%d", uKey, tostring(IsTargetAliveEnemy()), trackedCnt, self:GetSmartAoe()))
    if RG.detectedBarAddons then
        local bars = {}
        for name in pairs(RG.detectedBarAddons) do bars[#bars + 1] = name end
        RG.Print("  BarAddons: " .. (#bars > 0 and table.concat(bars, ", ") or "Blizzard UI"))
    end
end

function RG:InitCombatEngine()
    if self.activeClass and type(self.activeClass.onEnable) == "function" then
        pcall(self.activeClass.onEnable, self.activeClass)
    end
    self:StartRotationLoop()
end

local ceEv = CreateFrame("Frame")
ceEv:RegisterEvent("PLAYER_TARGET_CHANGED")
ceEv:RegisterEvent("PLAYER_REGEN_DISABLED")
ceEv:RegisterEvent("PLAYER_REGEN_ENABLED")
ceEv:RegisterEvent("PLAYER_DEAD")
ceEv:RegisterEvent("PLAYER_TOTEM_UPDATE")
ceEv:RegisterEvent("NAME_PLATE_UNIT_ADDED")
ceEv:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
pcall(ceEv.RegisterEvent, ceEv, "PLAYER_SPECIALIZATION_CHANGED")
pcall(ceEv.RegisterEvent, ceEv, "CHARACTER_POINTS_CHANGED")
pcall(ceEv.RegisterEvent, ceEv, "PLAYER_TALENT_UPDATE")
pcall(ceEv.RegisterEvent, ceEv, "TRAIT_CONFIG_UPDATED")
pcall(ceEv.RegisterEvent, ceEv, "ACTIVE_COMBAT_CONFIG_CHANGED")
pcall(ceEv.RegisterEvent, ceEv, "TRAIT_TREE_CURRENCY_INFO_UPDATED")
pcall(ceEv.RegisterEvent, ceEv, "UNIT_SPELLCAST_SENT")
ceEv:RegisterEvent("UI_ERROR_MESSAGE")
if ceEv.RegisterUnitEvent then
    ceEv:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
else
    ceEv:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
end
if type(legacyCombatLogGetInfo) == "function" then
    pcall(ceEv.RegisterEvent, ceEv, "COMBAT_LOG_EVENT_UNFILTERED")
end
ceEv:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "UNIT_SPELLCAST_SENT" then
        if arg1 == "player" and not IsSecretValue(arg4) and type(arg4) == "number" then
            local key = NormalizeSpellName(GetSpellNameSafe(arg4))
            if key then
                lastCastSpellKey = key
                lastCastAt = GetTime()
            end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if arg1 == "player" and not IsSecretValue(arg3) and type(arg3) == "number" then
            local nm = GetSpellNameSafe(arg3)
            local key = NormalizeSpellName(nm)
            if key then
                local now = GetTime()
                lastCastSpellKey = key
                lastCastAt = now
                local dur = GetClassSpellDuration(arg3)
                local uKey = IsPlayerScopedSpell(arg3) and "player" or (GetSafeTargetKey() or "target")
                local tbl = trackedExpiry[uKey]
                if not tbl then tbl = {}; trackedExpiry[uKey] = tbl end
                tbl[key] = now + dur

                local trackStack = (RG.activeClass and RG.activeClass.dots and RG.activeClass.dots[arg3])
                    or (RG.dotByName and RG.dotByName[key])
                    or (RG.shortBuffByName and RG.shortBuffByName[key])
                if trackStack then
                    local stTbl = trackedStacks[uKey]
                    if not stTbl then stTbl = {}; trackedStacks[uKey] = stTbl end
                    local cur = stTbl[key]
                    if not cur or (now - cur.last) > dur then
                        stTbl[key] = { count = 1, last = now }
                    else
                        cur.count = cur.count + 1
                        cur.last = now
                    end
                end
            end
            RG:EvaluateRotation()
        end
    elseif event == "UI_ERROR_MESSAGE" then
        if lastCastSpellKey and (GetTime() - lastCastAt) <= 1.6 and not IsSecretValue(arg2) and type(arg2) == "string" then
            local immuneStr = rawget(_G, "SPELL_FAILED_IMMUNE")
            local lowMsg = string.lower(arg2)
            local matched = (type(immuneStr) == "string" and arg2 == immuneStr) or (string.find(lowMsg, "immune", 1, true) ~= nil)
            if matched then
                MarkTargetImmune(lastCastSpellKey, nil)
            end
        end
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        if type(legacyCombatLogGetInfo) == "function" then
            local ok, _, subEvent, _, sourceGUID, _, _, _, destGUID, _, _, _, spellId, spellName, _, missType = pcall(legacyCombatLogGetInfo)
            if ok and not IsSecretValue(subEvent) and subEvent == "SPELL_MISSED"
                and not IsSecretValue(missType) and missType == "IMMUNE"
                and not IsSecretValue(sourceGUID) and UnitGUID
            then
                local okP, playerGUID = pcall(UnitGUID, "player")
                if okP and not IsSecretValue(playerGUID) and sourceGUID == playerGUID then
                    local safeName = (not IsSecretValue(spellName) and type(spellName) == "string") and spellName or nil
                    local safeSid  = (not IsSecretValue(spellId) and type(spellId) == "number") and spellId or nil
                    local safeDest = (not IsSecretValue(destGUID) and type(destGUID) == "string") and destGUID or nil
                    local spKey = NormalizeSpellName(safeName or (safeSid and GetSpellNameSafe(safeSid)))
                    if spKey then
                        MarkTargetImmune(spKey, safeDest)
                    end
                end
            end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        -- Clean anonymous secret-GUID target timers on switch
        if trackedExpiry["target"] then WipeTable(trackedExpiry["target"]) end
        if trackedStacks["target"] then WipeTable(trackedStacks["target"]) end
        if immuneByTarget["target"] then WipeTable(immuneByTarget["target"]) end
        ResetTTD()
        RG:EvaluateRotation()
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- Prune stale expired entries so memory stays flat across long sessions
        WipeTable(immuneByTarget)
        ResetTTD()
        local cutoff = GetTime() - 60
        for uKey, tbl in pairs(trackedExpiry) do
            local empty = true
            for k, exp in pairs(tbl) do
                if exp < cutoff then tbl[k] = nil else empty = false end
            end
            if empty then trackedExpiry[uKey] = nil end
        end
        for uKey, tbl in pairs(trackedStacks) do
            local empty = true
            for k, st in pairs(tbl) do
                if st.last < cutoff then tbl[k] = nil else empty = false end
            end
            if empty then trackedStacks[uKey] = nil end
        end
        RG:EvaluateRotation()
    elseif event == "PLAYER_DEAD" then
        WipeTable(trackedExpiry)
        WipeTable(trackedStacks)
        WipeTable(immuneByTarget)
        ResetTTD()
        RG:ClearRotationGlows()
        RG:ClearSecondaryGlows()
        if RG.UpdateHudDisplay then RG:UpdateHudDisplay(nil, nil, nil, false, nil, 0) end
    elseif event == "PLAYER_TOTEM_UPDATE" then
        if type(arg1) == "number" and not IsSecretValue(arg1) and type(legacyGetTotemInfo) == "function" then
            local ok, _, name = pcall(legacyGetTotemInfo, arg1)
            if ok and not IsSecretValue(name) and type(name) == "string" and name ~= "" then
                totemSlots[arg1] = NormalizeSpellName(name)
            else
                totemSlots[arg1] = nil
            end
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if type(arg1) == "string" then enemyPlates[arg1] = true end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if type(arg1) == "string" then enemyPlates[arg1] = nil end
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" or event == "CHARACTER_POINTS_CHANGED" or event == "PLAYER_TALENT_UPDATE"
        or event == "TRAIT_CONFIG_UPDATED" or event == "ACTIVE_COMBAT_CONFIG_CHANGED" or event == "TRAIT_TREE_CURRENCY_INFO_UPDATED"
    then
        if RG.InvalidateSpecCache then RG:InvalidateSpecCache() end
        RG:GetActiveSpecInfo()
        if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
        RG:EvaluateRotation()
    else
        RG:EvaluateRotation()
    end
end)

-- Dedicated target-cast watcher for instant (0ms) interrupt detection
local targetCastEv = CreateFrame("Frame")
if targetCastEv.RegisterUnitEvent then
    targetCastEv:RegisterUnitEvent("UNIT_SPELLCAST_START", "target")
    targetCastEv:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "target")
    targetCastEv:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "target")
    targetCastEv:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "target")
    targetCastEv:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "target")
else
    targetCastEv:RegisterEvent("UNIT_SPELLCAST_START")
    targetCastEv:RegisterEvent("UNIT_SPELLCAST_STOP")
    targetCastEv:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
    targetCastEv:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
    targetCastEv:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
end
targetCastEv:SetScript("OnEvent", function(_, _, unit)
    if unit == "target" then
        RG:EvaluateRotation()
    end
end)
