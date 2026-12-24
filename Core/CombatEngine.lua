-- RotaGlow - Core\CombatEngine.lua
-- Clean-room WoW: Forever (16001) secret-safe combat & rotation evaluation engine
-- Uses ONLY the active class module's spell durations (zero 30k-line table!).
-- Pure Lua 5.1 - Zero external libraries

local _, RG = ...

local IsSecretValue      = RG.IsSecretValue
local WipeTable          = RG.WipeTable
local GetSpellNameSafe   = RG.GetSpellNameSafe
local NormalizeSpellName = RG.NormalizeSpellName

local legacyGetSpellCooldown = rawget(_G, "GetSpellCooldown")
local legacyCheckInteract    = rawget(_G, "CheckInteractDistance")
local legacyIsSpellInRange   = rawget(_G, "IsSpellInRange")
local legacyGetTotemInfo     = rawget(_G, "GetTotemInfo")
local legacyGetTotemDuration = rawget(_G, "GetTotemDuration")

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
    if not cfg.enabled then return false end
    if not IsTargetAliveEnemy() then
        return (not cfg.enemyTargetOnly) and (UnitAffectingCombat and UnitAffectingCombat("player") or false)
    end
    if cfg.enemyTargetOnly then
        return true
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
                        local hit = (info.spellID == spellId or info.overrideSpellID == spellId or info.linkedSpellID == spellId)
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
function RG:IsTrackedAuraActive(spellId)
    if type(spellId) ~= "number" then return false end
    local unit = IsPlayerScopedSpell(spellId) and "player" or "target"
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
    local key = NormalizeSpellName(GetSpellNameSafe(spellId))
    if not key then return false end
    local uKey = (unit == "player") and "player" or GetSafeTargetKey()
    if uKey and trackedExpiry[uKey] then
        local exp = trackedExpiry[uKey][key]
        if exp and GetTime() < exp then return true end
    end
    if unit == "target" and uKey ~= "target" and trackedExpiry["target"] then
        local exp = trackedExpiry["target"][key]
        if exp and GetTime() < exp then return true end
    end
    return false
end

function RG:IsSpellOnCooldown(spellId, ignoreGcd)
    if type(spellId) ~= "number" then return true end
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
    local cnt = self:GetEnemyPlateCount()
    if cnt == 0 and IsTargetAliveEnemy() then return 1 end
    return cnt
end

function RG:IsNear(yards)
    if not (UnitExists and UnitExists("target")) then return false end
    if type(legacyCheckInteract) == "function" then
        local idx = (yards <= 10) and 3 or ((yards <= 12) and 2 or ((yards <= 28) and 1 or nil))
        if idx then
            local ok, res = pcall(legacyCheckInteract, "target", idx)
            if ok and not IsSecretValue(res) and res ~= nil then return res == true end
        end
    end
    local mod = RG.activeClass
    if yards <= 8 and mod and mod.starvedSpell and type(legacyIsSpellInRange) == "function" then
        local nm = GetSpellNameSafe(mod.starvedSpell)
        if nm then
            local ok, res = pcall(legacyIsSpellInRange, nm, "target")
            if ok and not IsSecretValue(res) and res ~= nil then return res == 1 or res == true end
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
local function AddSecondary(kind, spellId, enable)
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
RG.FormulaContext = ctx

local lastErrorAt = 0
function RG:EvaluateRotation()
    local cfg = RG:EnsureDB()
    local cf = self.activeClassFile or RG.GetPlayerClassFile()
    local specIdx, _, specFn = self:GetActiveSpecInfo()
    local customFn = RG.GetActiveCustomRotation and RG:GetActiveCustomRotation(cf, specIdx) or nil
    if not cfg.enabled or (not customFn and not self.activeClass) then
        if self.ClearRotationGlows then self:ClearRotationGlows() end
        if self.ClearSecondaryGlows then self:ClearSecondaryGlows() end
        return
    end
    if not ShouldEvaluateRotation() then
        if not IsTargetAliveEnemy() then
            if trackedExpiry["target"] then WipeTable(trackedExpiry["target"]) end
            if trackedStacks["target"] then WipeTable(trackedStacks["target"]) end
        end
        if self.ClearRotationGlows then self:ClearRotationGlows() end
        if self.ClearSecondaryGlows then self:ClearSecondaryGlows() end
        return
    end

    local activeFn = customFn or specFn
    if type(activeFn) ~= "function" then return end

    WipeTable(pendingSecondary)
    local ok, nextSpellId = pcall(activeFn, ctx)
    if not ok then
        local now = GetTime()
        if (now - lastErrorAt) > 10 then
            lastErrorAt = now
            RG.Print("|cffF56565Rotation error:|r " .. tostring(nextSpellId))
        end
        return
    end

    if self.ApplyRotationGlows then
        self:ApplyRotationGlows(type(nextSpellId) == "number" and nextSpellId or nil, pendingSecondary)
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
ceEv:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
ceEv:RegisterEvent("CHARACTER_POINTS_CHANGED")
if ceEv.RegisterUnitEvent then
    ceEv:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
else
    ceEv:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
end
ceEv:SetScript("OnEvent", function(_, event, arg1, _, arg3)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if arg1 == "player" and not IsSecretValue(arg3) and type(arg3) == "number" then
            local nm = GetSpellNameSafe(arg3)
            local key = NormalizeSpellName(nm)
            if key then
                local now = GetTime()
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
    elseif event == "PLAYER_TARGET_CHANGED" then
        -- Clean anonymous secret-GUID target timers on switch
        if trackedExpiry["target"] then WipeTable(trackedExpiry["target"]) end
        if trackedStacks["target"] then WipeTable(trackedStacks["target"]) end
        RG:EvaluateRotation()
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- Prune stale expired entries so memory stays flat across long sessions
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
        RG:ClearRotationGlows()
        RG:ClearSecondaryGlows()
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
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" or event == "CHARACTER_POINTS_CHANGED" then
        RG:GetActiveSpecInfo()
        if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
        RG:EvaluateRotation()
    else
        RG:EvaluateRotation()
    end
end)
