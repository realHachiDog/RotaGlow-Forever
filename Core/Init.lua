-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow - Core\Init.lua
-- Namespace, SavedVariables, shared utilities, class module registry & slash commands
-- Pure Lua 5.1 / WoW: Forever (16001) - Zero external libraries

local ADDON_NAME, RG = ...
_G.RotaGlow = RG

RG.name         = ADDON_NAME
RG.version      = "0.1.0"
RG.classModules = RG.classModules or {}
RG.activeClass  = nil
RG.activeSpec   = 1
RG.paused       = false

RG.VALID_STYLES = {
    circling  = true,
    clean     = true,
    breathing = true,
    classic   = true,
    brackets  = true,
    pixel     = true,
    ring      = true,
    solid     = true,
    starburst = true,
    shimmer   = true,
}

RG.STYLE_LIST = {
    "circling",
    "clean",
    "breathing",
    "classic",
    "brackets",
    "pixel",
    "ring",
    "solid",
    "starburst",
    "shimmer",
}

RG.VALID_COLOR_MODES = {
    smart = true,
    class = true,
}

RG.DEFAULT_SMART_COLORS = {
    default   = { 1.00, 0.85, 0.20 }, -- Gold (Rotation)
    proc      = { 1.00, 0.12, 0.08 }, -- Red (Proc)
    cooldown  = { 1.00, 1.00, 1.00 }, -- White (Cooldown)
    debuff    = { 0.65, 0.30, 1.00 }, -- Purple (Debuff / DoT)
    buff      = { 0.20, 0.55, 1.00 }, -- Blue (Buff / Missing Self-Buff)
    weapon    = { 1.00, 0.55, 0.10 }, -- Orange (Missing Weapon Buff)
    oor       = { 0.95, 0.16, 0.16 }, -- Crimson Red (Out of Range)
    interrupt = { 0.00, 0.90, 0.95 }, -- Electric Cyan (Interrupt)
}

RG.DEFAULTS = {
    enabled            = true,
    style              = "circling",
    scale              = 1.45,
    colorMode          = "smart",
    startAnim          = true,
    shimmerOverlay     = false,
    enemyTargetOnly    = true,
    missingBuffs       = true,
    weaponBuffs        = true,
    rangeIndicator     = true,
    showSecondary      = true,
    interval           = 0.15,
    disableBarGlow     = false,
    combatOnly         = false,
    cdOnlyMode         = false,
    showCooldowns      = true,
    showDefensives     = true,
    showInterrupts     = true,
    showDispels        = true,
    showTrinkets       = true,
    showConsumables    = false,
    forceSingleTarget  = false,
    forceTargetCount   = 0,
    hudEnabled         = false,
    hudLocked          = false,
    hudSize            = 54,
    hudShowSecondary   = true,
    hudPoint           = "CENTER",
    hudX               = 0,
    hudY               = -140,
    hudShowNext        = true,
    hudQueueSize       = 2,
    bossOnlyCooldowns  = false,
    hpThreshold        = 35,
    manaThreshold      = 25,
    smartImmuneSkip    = true,
    minimapShown       = true,
    minimapAngle       = 225,
    versionCheck       = true,
    showSpellIdTooltip = true,
}

local issecretvalueFn      = rawget(_G, "issecretvalue")
local canaccessvalueFn     = rawget(_G, "canaccessvalue")
local legacySpellInfo      = rawget(_G, "GetSpellInfo")
local legacySpellTexture   = rawget(_G, "GetSpellTexture")
local legacyItemIcon       = rawget(_G, "GetItemIcon")
local legacyGetSpec        = rawget(_G, "GetSpecialization")
local legacyGetTabs        = rawget(_G, "GetNumTalentTabs")
local legacyGetTabInfo     = rawget(_G, "GetTalentTabInfo")

local spellNameCache      = {}
local spellTexCache       = {}
local itemTexCache        = {}
local normalizedNameCache = {}

function RG.IsSecretValue(v)
    if v == nil then return false end
    if type(issecretvalueFn) == "function" then
        local ok, res = pcall(issecretvalueFn, v)
        if ok and res then return true end
    end
    if type(canaccessvalueFn) == "function" then
        local ok, res = pcall(canaccessvalueFn, v)
        if ok and res == false then return true end
    end
    return false
end

function RG.WipeTable(t)
    if type(t) ~= "table" then return end
    if type(wipe) == "function" then
        wipe(t)
        return
    end
    for k in pairs(t) do
        t[k] = nil
    end
end

function RG.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffE5B842[RotaGlow]|r " .. tostring(msg))
    end
end

function RG.GetSpellNameSafe(spellId)
    if type(spellId) ~= "number" then return nil end
    local cached = spellNameCache[spellId]
    if cached ~= nil then return cached end
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, spellId)
        if ok and type(name) == "string" and name ~= "" and not RG.IsSecretValue(name) then
            spellNameCache[spellId] = name
            return name
        end
    end
    if type(legacySpellInfo) == "function" then
        local ok, name = pcall(legacySpellInfo, spellId)
        if ok and type(name) == "string" and name ~= "" and not RG.IsSecretValue(name) then
            spellNameCache[spellId] = name
            return name
        end
    end
    return nil
end

function RG.GetSpellTextureSafe(spellId)
    if type(spellId) ~= "number" then return nil end
    local cached = spellTexCache[spellId]
    if cached ~= nil then return cached or nil end
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, tex = pcall(C_Spell.GetSpellTexture, spellId)
        if ok and tex ~= nil and not RG.IsSecretValue(tex) then
            spellTexCache[spellId] = tex
            return tex
        end
    end
    if type(legacySpellTexture) == "function" then
        local ok, tex = pcall(legacySpellTexture, spellId)
        if ok and tex ~= nil and not RG.IsSecretValue(tex) then
            spellTexCache[spellId] = tex
            return tex
        end
    end
    spellTexCache[spellId] = false
    return nil
end

function RG.GetItemTextureSafe(itemId)
    if type(itemId) ~= "number" then return nil end
    local cached = itemTexCache[itemId]
    if cached ~= nil then return cached or nil end
    if C_Item and C_Item.GetItemIconByID then
        local ok, tex = pcall(C_Item.GetItemIconByID, itemId)
        if ok and tex ~= nil and not RG.IsSecretValue(tex) then
            itemTexCache[itemId] = tex
            return tex
        end
    end
    if type(legacyItemIcon) == "function" then
        local ok, tex = pcall(legacyItemIcon, itemId)
        if ok and tex ~= nil and not RG.IsSecretValue(tex) then
            itemTexCache[itemId] = tex
            return tex
        end
    end
    itemTexCache[itemId] = false
    return nil
end

function RG.NormalizeSpellName(name)
    if type(name) ~= "string" or name == "" then return nil end
    local cached = normalizedNameCache[name]
    if cached ~= nil then return cached end
    local base = string.match(name, "^(.-)%s*%(") or name
    local norm = string.lower(string.gsub(base, "^%s*(.-)%s*$", "%1"))
    normalizedNameCache[name] = norm
    return norm
end

function RG.GetPlayerClassFile()
    if not UnitClass then return nil end
    local _, classFile = UnitClass("player")
    if RG.IsSecretValue(classFile) then return nil end
    return classFile
end

function RG.GetPlayerClassRGB()
    local classFile = RG.GetPlayerClassFile()
    local colors = rawget(_G, "RAID_CLASS_COLORS")
    local c = classFile and type(colors) == "table" and colors[classFile]
    if type(c) == "table" and type(c.r) == "number" then
        return c.r, c.g or 1, c.b or 1
    end
    return 1.00, 0.85, 0.20
end

function RG.GetPlayerSpecIndex()
    if C_SpecializationInfo and C_SpecializationInfo.GetSpecialization then
        local ok, spec = pcall(C_SpecializationInfo.GetSpecialization)
        if ok and type(spec) == "number" and spec >= 1 and spec <= 4 then
            return spec
        end
    end
    if type(legacyGetSpec) == "function" then
        local ok, spec = pcall(legacyGetSpec)
        if ok and type(spec) == "number" and spec >= 1 and spec <= 4 then
            return spec
        end
    end
    if type(legacyGetTabs) == "function" and type(legacyGetTabInfo) == "function" then
        local okN, numTabs = pcall(legacyGetTabs)
        if okN and type(numTabs) == "number" and numTabs >= 1 then
            local bestIdx, bestPts = 1, -1
            for i = 1, numTabs do
                local okT, _, _, pts = pcall(legacyGetTabInfo, i)
                if okT and type(pts) == "number" and pts > bestPts then
                    bestPts = pts
                    bestIdx = i
                end
            end
            return bestIdx
        end
    end
    return 1
end

local function ClampChannel(v, fallback)
    local n = tonumber(v)
    if not n then return fallback end
    if n < 0 then return 0 end
    if n > 1 then return 1 end
    return n
end

function RG:EnsureDB()
    if type(_G.RotaGlowDB) ~= "table" then
        _G.RotaGlowDB = {}
    end
    local db = _G.RotaGlowDB
    if db.enabled == nil then db.enabled = RG.DEFAULTS.enabled end
    if db.startAnim == nil then db.startAnim = RG.DEFAULTS.startAnim end
    if db.shimmerOverlay == nil then db.shimmerOverlay = RG.DEFAULTS.shimmerOverlay end
    if db.enemyTargetOnly == nil then db.enemyTargetOnly = RG.DEFAULTS.enemyTargetOnly end
    if db.missingBuffs == nil then db.missingBuffs = RG.DEFAULTS.missingBuffs end
    if db.weaponBuffs == nil then db.weaponBuffs = RG.DEFAULTS.weaponBuffs end
    if db.rangeIndicator == nil then db.rangeIndicator = RG.DEFAULTS.rangeIndicator end
    if db.disableBarGlow == nil then db.disableBarGlow = RG.DEFAULTS.disableBarGlow end
    if db.combatOnly == nil then db.combatOnly = RG.DEFAULTS.combatOnly end
    if db.cdOnlyMode == nil then db.cdOnlyMode = RG.DEFAULTS.cdOnlyMode end
    if db.showCooldowns == nil then
        db.showCooldowns = (db.showSecondary ~= nil) and (db.showSecondary and true or false) or RG.DEFAULTS.showCooldowns
    end
    if db.showDefensives == nil then
        db.showDefensives = (db.showSecondary ~= nil) and (db.showSecondary and true or false) or RG.DEFAULTS.showDefensives
    end
    db.showSecondary = (db.showCooldowns or db.showDefensives) and true or false
    if db.showInterrupts == nil then db.showInterrupts = RG.DEFAULTS.showInterrupts end
    if db.showDispels == nil then db.showDispels = RG.DEFAULTS.showDispels end
    if db.showTrinkets == nil then db.showTrinkets = RG.DEFAULTS.showTrinkets end
    if db.showConsumables == nil then db.showConsumables = RG.DEFAULTS.showConsumables end
    if db.forceSingleTarget == nil then db.forceSingleTarget = RG.DEFAULTS.forceSingleTarget end
    if db.hudEnabled == nil then db.hudEnabled = RG.DEFAULTS.hudEnabled end
    if db.hudLocked == nil then db.hudLocked = RG.DEFAULTS.hudLocked end
    if db.hudShowSecondary == nil then db.hudShowSecondary = RG.DEFAULTS.hudShowSecondary end
    if db.hudQueueSize == nil then
        db.hudQueueSize = (db.hudShowNext == false) and 1 or 2
    end
    local hqs = tonumber(db.hudQueueSize)
    if not hqs then
        hqs = RG.DEFAULTS.hudQueueSize
    else
        hqs = math.floor(hqs + 0.5)
        if hqs < 1 then hqs = 1 end
        if hqs > 3 then hqs = 3 end
    end
    db.hudQueueSize = hqs
    db.hudShowNext = (hqs >= 2)
    if db.bossOnlyCooldowns == nil then db.bossOnlyCooldowns = RG.DEFAULTS.bossOnlyCooldowns end
    local hpT = tonumber(db.hpThreshold)
    if not hpT then
        hpT = RG.DEFAULTS.hpThreshold
    else
        hpT = math.floor(hpT + 0.5)
        if hpT < 10 then hpT = 10 end
        if hpT > 80 then hpT = 80 end
    end
    db.hpThreshold = hpT
    local mnT = tonumber(db.manaThreshold)
    if not mnT then
        mnT = RG.DEFAULTS.manaThreshold
    else
        mnT = math.floor(mnT + 0.5)
        if mnT < 10 then mnT = 10 end
        if mnT > 80 then mnT = 80 end
    end
    db.manaThreshold = mnT
    if db.smartImmuneSkip == nil then db.smartImmuneSkip = RG.DEFAULTS.smartImmuneSkip end
    if db.minimapShown == nil then db.minimapShown = RG.DEFAULTS.minimapShown end
    if db.versionCheck == nil then db.versionCheck = RG.DEFAULTS.versionCheck end
    if db.showSpellIdTooltip == nil then db.showSpellIdTooltip = RG.DEFAULTS.showSpellIdTooltip end
    if type(db.minimapAngle) ~= "number" then db.minimapAngle = RG.DEFAULTS.minimapAngle end
    if not RG.VALID_STYLES[db.style] then db.style = RG.DEFAULTS.style end
    if not RG.VALID_COLOR_MODES[db.colorMode] then db.colorMode = RG.DEFAULTS.colorMode end

    local sc = tonumber(db.scale)
    if not sc or sc < 0.8 or sc > 2.0 then sc = RG.DEFAULTS.scale end
    db.scale = sc

    local iv = tonumber(db.interval)
    if not iv or iv < 0.05 or iv > 0.50 then iv = RG.DEFAULTS.interval end
    db.interval = iv

    local ftc = tonumber(db.forceTargetCount)
    if not ftc then
        ftc = RG.DEFAULTS.forceTargetCount
    else
        ftc = math.floor(ftc + 0.5)
        if ftc < 0 then ftc = 0 end
        if ftc > 10 then ftc = 10 end
    end
    db.forceTargetCount = ftc

    local hsz = tonumber(db.hudSize)
    if not hsz then
        hsz = RG.DEFAULTS.hudSize
    else
        hsz = math.floor(hsz + 0.5)
        if hsz < 32 then hsz = 32 end
        if hsz > 96 then hsz = 96 end
    end
    db.hudSize = hsz

    if type(db.hudPoint) ~= "string" or db.hudPoint == "" then
        db.hudPoint = RG.DEFAULTS.hudPoint
    end
    if type(db.hudX) ~= "number" then db.hudX = RG.DEFAULTS.hudX end
    if type(db.hudY) ~= "number" then db.hudY = RG.DEFAULTS.hudY end

    if type(db.smartColors) ~= "table" then
        db.smartColors = {}
    end
    for k, def in pairs(RG.DEFAULT_SMART_COLORS) do
        local c = db.smartColors[k]
        if type(c) ~= "table" then
            db.smartColors[k] = { def[1], def[2], def[3] }
        else
            c[1] = ClampChannel(c[1], def[1])
            c[2] = ClampChannel(c[2], def[2])
            c[3] = ClampChannel(c[3], def[3])
        end
    end
    self.db = db
    return db
end

function RG:GetSmartColor(key)
    local def = RG.DEFAULT_SMART_COLORS[key] or RG.DEFAULT_SMART_COLORS.default
    local db = self.db or self:EnsureDB()
    local c = db.smartColors and db.smartColors[key]
    if type(c) == "table" then
        return ClampChannel(c[1], def[1]), ClampChannel(c[2], def[2]), ClampChannel(c[3], def[3])
    end
    return def[1], def[2], def[3]
end

function RG:SetSmartColor(key, r, g, b)
    if not RG.DEFAULT_SMART_COLORS[key] then return end
    local db = self:EnsureDB()
    local def = RG.DEFAULT_SMART_COLORS[key]
    local entry = db.smartColors[key]
    if type(entry) ~= "table" then
        entry = {}
        db.smartColors[key] = entry
    end
    entry[1] = ClampChannel(r, def[1])
    entry[2] = ClampChannel(g, def[2])
    entry[3] = ClampChannel(b, def[3])
end

function RG:ResetSmartColors()
    local db = self:EnsureDB()
    local out = {}
    for k, def in pairs(RG.DEFAULT_SMART_COLORS) do
        out[k] = { def[1], def[2], def[3] }
    end
    db.smartColors = out
end

-- Class module registry (LoadOnDemand modules call RG:RegisterClass)
local CLASS_ADDON_MAP = {
    WARRIOR = "RotaGlow_Warrior",
    PALADIN = "RotaGlow_Paladin",
    HUNTER  = "RotaGlow_Hunter",
    ROGUE   = "RotaGlow_Rogue",
    PRIEST  = "RotaGlow_Priest",
    SHAMAN  = "RotaGlow_Shaman",
    MAGE    = "RotaGlow_Mage",
    WARLOCK = "RotaGlow_Warlock",
    DRUID   = "RotaGlow_Druid",
}

RG.durationByName     = {}
RG.dotByName          = {}
RG.shortBuffByName    = {}
RG.playerScopedByName = {}

function RG:BuildClassLookupTables(moduleDef)
    RG.WipeTable(self.durationByName)
    RG.WipeTable(self.dotByName)
    RG.WipeTable(self.shortBuffByName)
    RG.WipeTable(self.playerScopedByName)
    if type(moduleDef) ~= "table" then return end
    if type(moduleDef.durations) == "table" then
        for sid, dur in pairs(moduleDef.durations) do
            local key = RG.NormalizeSpellName(RG.GetSpellNameSafe(sid))
            if key then self.durationByName[key] = dur end
        end
    end
    if type(moduleDef.shortBuffs) == "table" then
        for sid, dur in pairs(moduleDef.shortBuffs) do
            local key = RG.NormalizeSpellName(RG.GetSpellNameSafe(sid))
            if key then
                self.shortBuffByName[key] = true
                if not self.durationByName[key] then self.durationByName[key] = dur end
            end
        end
    end
    if type(moduleDef.dots) == "table" then
        for sid in pairs(moduleDef.dots) do
            local key = RG.NormalizeSpellName(RG.GetSpellNameSafe(sid))
            if key then self.dotByName[key] = true end
        end
    end
    if type(moduleDef.playerScoped) == "table" then
        for sid in pairs(moduleDef.playerScoped) do
            local key = RG.NormalizeSpellName(RG.GetSpellNameSafe(sid))
            if key then self.playerScopedByName[key] = true end
        end
    end
end

function RG:RegisterClass(classFile, moduleDef)
    if type(classFile) ~= "string" or type(moduleDef) ~= "table" then return end
    classFile = string.upper(classFile)
    self.classModules[classFile] = moduleDef
    if RG.GetPlayerClassFile() == classFile then
        self.activeClass = moduleDef
        self.activeClassFile = classFile
        self:BuildClassLookupTables(moduleDef)
        if self.OnClassModuleLoaded then
            self:OnClassModuleLoaded(moduleDef)
        end
    end
end

function RG:LoadClassModule()
    local classFile = RG.GetPlayerClassFile()
    if not classFile then return nil end
    if self.classModules[classFile] then
        self.activeClass = self.classModules[classFile]
        self.activeClassFile = classFile
        self:BuildClassLookupTables(self.activeClass)
        return self.activeClass
    end

    local addonName = CLASS_ADDON_MAP[classFile]
    if addonName then
        if C_AddOns and C_AddOns.LoadAddOn then
            pcall(C_AddOns.LoadAddOn, addonName)
        elseif type(rawget(_G, "LoadAddOn")) == "function" then
            pcall(rawget(_G, "LoadAddOn"), addonName)
        end
    end

    local mod = self.classModules[classFile]
    self.activeClass = mod
    if mod then
        self.activeClassFile = classFile
        self:BuildClassLookupTables(mod)
    end
    self.activeClassFile = classFile
    return mod
end

function RG:GetActiveSpecInfo()
    local specIdx = RG.GetPlayerSpecIndex()
    self.activeSpec = specIdx
    local mod = self.activeClass
    local specName = (mod and mod.specNames and mod.specNames[specIdx]) or ("Spec " .. tostring(specIdx))
    local specFn = mod and mod.specs and (mod.specs[specIdx] or mod.specs[1]) or nil
    return specIdx, specName, specFn
end

-- Key Binding labels & global toggle handlers (used by Bindings.xml)
_G.BINDING_HEADER_ROTAGLOW       = "RotaGlow"
_G.BINDING_NAME_ROTAGLOW_TOGGLE_ST      = "Toggle Force Single-Target"
_G.BINDING_NAME_ROTAGLOW_TOGGLE_ENABLED = "Toggle RotaGlow On/Off"
_G.BINDING_NAME_ROTAGLOW_TOGGLE_CDONLY  = "Toggle CD-Only Mode"
_G.BINDING_NAME_ROTAGLOW_CYCLE_MODE     = "Cycle Mode (Auto / ST / AoE / CD-Only)"
_G.BINDING_NAME_ROTAGLOW_TOGGLE_PAUSE   = "Pause / Resume RotaGlow"

local function OnOffFlag(val)
    return val and "|cff38D975ON|r" or "|cffF56565OFF|r"
end

function _G.RotaGlow_CycleMode()
    local cfg = RG:EnsureDB()
    local label
    if cfg.cdOnlyMode then
        cfg.cdOnlyMode = false
        cfg.forceSingleTarget = false
        cfg.forceTargetCount = 0
        label = "|cff38D975Auto|r"
    elseif cfg.forceTargetCount >= 3 then
        cfg.cdOnlyMode = true
        cfg.forceSingleTarget = false
        cfg.forceTargetCount = 0
        label = "|cffFFFFFFCD-Only|r"
    elseif cfg.forceSingleTarget then
        cfg.cdOnlyMode = false
        cfg.forceSingleTarget = false
        cfg.forceTargetCount = 3
        label = "|cffFFD933AoE (3+)|r"
    else
        cfg.cdOnlyMode = false
        cfg.forceSingleTarget = true
        cfg.forceTargetCount = 0
        label = "|cff63B3EDSingle-Target (ST)|r"
    end
    if RG.EvaluateRotation then RG:EvaluateRotation() end
    if RG.RefreshHudLayout then RG:RefreshHudLayout() end
    if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
    RG.Print("Mode: " .. label)
end

function _G.RotaGlow_TogglePause()
    RG.paused = not RG.paused
    if RG.EvaluateRotation then RG:EvaluateRotation() end
    if RG.RefreshHudLayout then RG:RefreshHudLayout() end
    if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
    RG.Print("Rotation: " .. (RG.paused and "|cffF56565PAUSED|r" or "|cff38D975RESUMED|r"))
end

function _G.RotaGlow_ToggleForceST()
    local cfg = RG:EnsureDB()
    cfg.forceSingleTarget = not cfg.forceSingleTarget
    if cfg.forceSingleTarget and cfg.forceTargetCount > 0 then
        cfg.forceTargetCount = 0
    end
    if RG.EvaluateRotation then RG:EvaluateRotation() end
    if RG.RefreshHudLayout then RG:RefreshHudLayout() end
    if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
    RG.Print("Force Single-Target: " .. OnOffFlag(cfg.forceSingleTarget))
end

function _G.RotaGlow_ToggleEnabled()
    local cfg = RG:EnsureDB()
    cfg.enabled = not cfg.enabled
    if cfg.enabled then
        if RG.StartRotationLoop then RG:StartRotationLoop() end
        if RG.UpdateMissingBuffGlows then RG:UpdateMissingBuffGlows(true) end
        if RG.UpdateMissingWeaponBuffGlows then RG:UpdateMissingWeaponBuffGlows(true) end
    else
        if RG.StopRotationLoop then RG:StopRotationLoop() end
        if RG.HideAllGlows then RG:HideAllGlows(true, false) end
    end
    if RG.RefreshHudLayout then RG:RefreshHudLayout() end
    if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
    RG.Print("RotaGlow: " .. OnOffFlag(cfg.enabled))
end

function _G.RotaGlow_ToggleCDOnly()
    local cfg = RG:EnsureDB()
    cfg.cdOnlyMode = not cfg.cdOnlyMode
    if RG.EvaluateRotation then RG:EvaluateRotation() end
    if RG.RefreshHudLayout then RG:RefreshHudLayout() end
    if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
    RG.Print("CD-Only Mode: " .. OnOffFlag(cfg.cdOnlyMode))
end

-- Slash commands
local function HandleSlash(msg)
    local cfg = RG:EnsureDB()
    local input = strtrim and strtrim(msg or "") or tostring(msg or "")
    local cmd, arg = string.match(string.lower(input), "^(%S*)%s*(.*)$")

    if cmd == "on" then
        cfg.enabled = true
        if RG.StartRotationLoop then RG:StartRotationLoop() end
        if RG.UpdateMissingBuffGlows then RG:UpdateMissingBuffGlows(true) end
        if RG.UpdateMissingWeaponBuffGlows then RG:UpdateMissingWeaponBuffGlows(true) end
        if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
        RG.Print("Enabled (style: |cff38D975" .. cfg.style .. "|r, color: |cff38D975" .. cfg.colorMode .. "|r, interval: |cff38D975" .. string.format("%.2fs", cfg.interval) .. "|r).")
    elseif cmd == "off" then
        cfg.enabled = false
        if RG.StopRotationLoop then RG:StopRotationLoop() end
        if RG.HideAllGlows then RG:HideAllGlows(true, false) end
        if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
        RG.Print("Disabled.")
    elseif cmd == "style" then
        if RG.VALID_STYLES[arg] then
            cfg.style = arg
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Style set to: |cff38D975" .. arg .. "|r")
        else
            RG.Print("Valid styles: " .. table.concat(RG.STYLE_LIST, ", ") .. " (current: " .. cfg.style .. ")")
        end
    elseif cmd == "color" then
        if RG.VALID_COLOR_MODES[arg] then
            cfg.colorMode = arg
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Color mode set to: |cff38D975" .. arg .. "|r")
        else
            RG.Print("Usage: /rg color smart|class (current: " .. cfg.colorMode .. ")")
        end
    elseif cmd == "scale" then
        local num = tonumber(arg)
        if num and num >= 0.8 and num <= 2.0 then
            cfg.scale = num
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Scale set to: |cff38D975" .. string.format("%.2fx", num) .. "|r")
        else
            RG.Print("Usage: /rg scale <0.8-2.0> (current: " .. string.format("%.2f", cfg.scale) .. ")")
        end
    elseif cmd == "interval" then
        local num = tonumber(arg)
        if num and num >= 0.05 and num <= 0.50 then
            cfg.interval = math.floor(num * 100 + 0.5) / 100
            if RG.RestartRotationLoop then RG:RestartRotationLoop() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Update interval set to: |cff38D975" .. string.format("%.2fs", cfg.interval) .. "|r")
        else
            RG.Print("Usage: /rg interval <0.05-0.50> (current: " .. string.format("%.2fs", cfg.interval) .. ")")
        end
    elseif cmd == "flash" then
        if arg == "on" or arg == "off" then
            cfg.startAnim = (arg == "on")
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Start flash: " .. OnOffFlag(cfg.startAnim))
        else
            RG.Print("Usage: /rg flash on|off")
        end
    elseif cmd == "shimmer" then
        if arg == "on" or arg == "off" then
            cfg.shimmerOverlay = (arg == "on")
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Mix Shimmer Sweep: " .. OnOffFlag(cfg.shimmerOverlay))
        else
            RG.Print("Usage: /rg shimmer on|off")
        end
    elseif cmd == "buffs" then
        if arg == "on" or arg == "off" then
            cfg.missingBuffs = (arg == "on")
            if RG.UpdateMissingBuffGlows then RG:UpdateMissingBuffGlows(true) end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Missing self-buff reminders: " .. OnOffFlag(cfg.missingBuffs))
        else
            RG.Print("Usage: /rg buffs on|off")
        end
    elseif cmd == "weapon" then
        if arg == "on" or arg == "off" then
            cfg.weaponBuffs = (arg == "on")
            if RG.UpdateMissingWeaponBuffGlows then RG:UpdateMissingWeaponBuffGlows(true) end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Missing weapon buff reminders: " .. OnOffFlag(cfg.weaponBuffs))
        else
            RG.Print("Usage: /rg weapon on|off")
        end
    elseif cmd == "range" then
        if arg == "on" or arg == "off" then
            cfg.rangeIndicator = (arg == "on")
            if RG.UpdateOutOfRangeStates then RG:UpdateOutOfRangeStates() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Out-of-range indicator: " .. OnOffFlag(cfg.rangeIndicator))
        else
            RG.Print("Usage: /rg range on|off")
        end
    elseif cmd == "target" then
        if arg == "on" or arg == "off" then
            cfg.enemyTargetOnly = (arg == "on")
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Only show with enemy target: " .. OnOffFlag(cfg.enemyTargetOnly))
        else
            RG.Print("Usage: /rg target on|off")
        end
    elseif cmd == "secondary" then
        if arg == "on" or arg == "off" then
            local flag = (arg == "on")
            cfg.showCooldowns = flag
            cfg.showDefensives = flag
            cfg.showSecondary = flag
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Cooldown & defensive glows: " .. OnOffFlag(flag))
        else
            RG.Print("Usage: /rg secondary on|off")
        end
    elseif cmd == "st" then
        if arg == "on" or arg == "off" then
            cfg.forceSingleTarget = (arg == "on")
        else
            cfg.forceSingleTarget = not cfg.forceSingleTarget
        end
        if cfg.forceSingleTarget and cfg.forceTargetCount > 0 then
            cfg.forceTargetCount = 0
        end
        if RG.EvaluateRotation then RG:EvaluateRotation() end
        if RG.RefreshHudLayout then RG:RefreshHudLayout() end
        if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
        RG.Print("Force Single-Target: " .. OnOffFlag(cfg.forceSingleTarget))
    elseif cmd == "targets" then
        if arg == "auto" or arg == "0" then
            cfg.forceTargetCount = 0
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Target count override: |cff38D975Auto|r")
        else
            local num = tonumber(arg)
            if num and num >= 1 and num <= 10 then
                cfg.forceTargetCount = math.floor(num + 0.5)
                cfg.forceSingleTarget = false
                if RG.EvaluateRotation then RG:EvaluateRotation() end
                if RG.RefreshHudLayout then RG:RefreshHudLayout() end
                if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
                RG.Print("Forced target count: |cff38D975" .. cfg.forceTargetCount .. "|r")
            else
                RG.Print("Usage: /rg targets auto|1-10 (current: " .. (cfg.forceTargetCount == 0 and "Auto" or tostring(cfg.forceTargetCount)) .. ")")
            end
        end
    elseif cmd == "hud" then
        local sub, val = string.match(arg, "^(%S*)%s*(.*)$")
        if sub == "on" or sub == "off" then
            cfg.hudEnabled = (sub == "on")
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Floating Spell HUD: " .. OnOffFlag(cfg.hudEnabled))
        elseif sub == "lock" or sub == "unlock" then
            cfg.hudLocked = (sub == "lock")
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Floating Spell HUD locked: " .. OnOffFlag(cfg.hudLocked))
        elseif sub == "reset" then
            if RG.ResetHudPosition then RG:ResetHudPosition() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Floating Spell HUD position reset.")
        elseif sub == "size" then
            local sz = tonumber(val)
            if sz and sz >= 32 and sz <= 96 then
                cfg.hudSize = math.floor(sz + 0.5)
                if RG.RefreshHudLayout then RG:RefreshHudLayout() end
                if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
                RG.Print("HUD icon size set to: |cff38D975" .. cfg.hudSize .. "px|r")
            else
                RG.Print("Usage: /rg hud size <32-96> (current: " .. tostring(cfg.hudSize) .. ")")
            end
        elseif sub == "next" then
            if val == "on" or val == "off" then
                cfg.hudQueueSize = (val == "on") and 2 or 1
            else
                cfg.hudQueueSize = (cfg.hudQueueSize >= 2) and 1 or 2
            end
            cfg.hudShowNext = (cfg.hudQueueSize >= 2)
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("HUD Queue Size: |cff38D975" .. tostring(cfg.hudQueueSize) .. "|r")
        elseif sub == "queue" then
            local q = tonumber(val)
            if q and q >= 1 and q <= 3 then
                cfg.hudQueueSize = math.floor(q + 0.5)
                cfg.hudShowNext = (cfg.hudQueueSize >= 2)
                if RG.RefreshHudLayout then RG:RefreshHudLayout() end
                if RG.EvaluateRotation then RG:EvaluateRotation() end
                if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
                RG.Print("HUD Queue Size set to: |cff38D975" .. tostring(cfg.hudQueueSize) .. "|r")
            else
                RG.Print("Usage: /rg hud queue <1|2|3> (current: " .. tostring(cfg.hudQueueSize) .. ")")
            end
        else
            RG.Print("Usage: /rg hud on|off|lock|unlock|next|queue <1-3>|reset|size <32-96>")
        end
    elseif cmd == "pause" then
        _G.RotaGlow_TogglePause()
    elseif cmd == "mode" then
        if arg == "auto" then
            cfg.cdOnlyMode = false; cfg.forceSingleTarget = false; cfg.forceTargetCount = 0
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Mode: |cff38D975Auto|r")
        elseif arg == "st" then
            cfg.cdOnlyMode = false; cfg.forceSingleTarget = true; cfg.forceTargetCount = 0
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Mode: |cff63B3EDSingle-Target (ST)|r")
        elseif arg == "aoe" then
            cfg.cdOnlyMode = false; cfg.forceSingleTarget = false; cfg.forceTargetCount = 3
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Mode: |cffFFD933AoE (3+)|r")
        elseif arg == "cdonly" or arg == "cd" then
            cfg.cdOnlyMode = true; cfg.forceSingleTarget = false; cfg.forceTargetCount = 0
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Mode: |cffFFFFFFCD-Only|r")
        else
            _G.RotaGlow_CycleMode()
        end
    elseif cmd == "bosscd" then
        if arg == "on" or arg == "off" then
            cfg.bossOnlyCooldowns = (arg == "on")
        else
            cfg.bossOnlyCooldowns = not cfg.bossOnlyCooldowns
        end
        if RG.EvaluateRotation then RG:EvaluateRotation() end
        if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
        RG.Print("Boss/Elite-Only Cooldowns & Trinkets: " .. OnOffFlag(cfg.bossOnlyCooldowns))
    elseif cmd == "hp" then
        local pct = tonumber(arg)
        if pct and pct >= 10 and pct <= 80 then
            cfg.hpThreshold = math.floor(pct + 0.5)
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("HP threshold set to: |cff38D975" .. cfg.hpThreshold .. "%|r")
        else
            RG.Print("Usage: /rg hp <10-80> (current: " .. tostring(cfg.hpThreshold) .. "%)")
        end
    elseif cmd == "mana" then
        local pct = tonumber(arg)
        if pct and pct >= 10 and pct <= 80 then
            cfg.manaThreshold = math.floor(pct + 0.5)
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Mana threshold set to: |cff38D975" .. cfg.manaThreshold .. "%|r")
        else
            RG.Print("Usage: /rg mana <10-80> (current: " .. tostring(cfg.manaThreshold) .. "%)")
        end
    elseif cmd == "immune" then
        if arg == "on" or arg == "off" then
            cfg.smartImmuneSkip = (arg == "on")
        else
            cfg.smartImmuneSkip = not cfg.smartImmuneSkip
        end
        if RG.EvaluateRotation then RG:EvaluateRotation() end
        if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
        RG.Print("Smart Immune Skip: " .. OnOffFlag(cfg.smartImmuneSkip))
    elseif cmd == "minimap" then
        if arg == "on" or arg == "off" then
            cfg.minimapShown = (arg == "on")
        else
            cfg.minimapShown = not cfg.minimapShown
        end
        if RG.RefreshMinimapButton then RG:RefreshMinimapButton() end
        if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
        RG.Print("Minimap Button: " .. OnOffFlag(cfg.minimapShown))
    elseif cmd == "version" or cmd == "ver" then
        if arg == "on" or arg == "off" then
            cfg.versionCheck = (arg == "on")
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Version Update Alerts: " .. OnOffFlag(cfg.versionCheck))
        else
            local highest = RG.highestSeenVersion or RG.version
            local L = RG.L or {}
            if highest ~= RG.version and RG.IsNewerVersion and RG.IsNewerVersion(highest, RG.version) then
                RG.Print(string.format(L["VER_UPDATE_MSG"] or "A newer version (v%s) is available! Running v%s.", highest, RG.version))
            else
                RG.Print(string.format(L["VER_UP_TO_DATE"] or "Version v%s (up to date).", RG.version))
            end
        end
    elseif cmd == "barglow" then
        if arg == "on" or arg == "off" then
            cfg.disableBarGlow = (arg == "off")
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Action bar rotation glows: " .. OnOffFlag(not cfg.disableBarGlow))
        else
            RG.Print("Usage: /rg barglow on|off")
        end
    elseif cmd == "cdonly" then
        if arg == "on" or arg == "off" then
            cfg.cdOnlyMode = (arg == "on")
        else
            cfg.cdOnlyMode = not cfg.cdOnlyMode
        end
        if RG.EvaluateRotation then RG:EvaluateRotation() end
        if RG.RefreshHudLayout then RG:RefreshHudLayout() end
        if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
        RG.Print("CD-Only Mode: " .. OnOffFlag(cfg.cdOnlyMode))
    elseif cmd == "combat" then
        if arg == "on" or arg == "off" then
            cfg.combatOnly = (arg == "on")
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Combat-Only Mode: " .. OnOffFlag(cfg.combatOnly))
        else
            RG.Print("Usage: /rg combat on|off")
        end
    elseif cmd == "cooldowns" then
        if arg == "on" or arg == "off" then
            cfg.showCooldowns = (arg == "on")
            cfg.showSecondary = (cfg.showCooldowns or cfg.showDefensives) and true or false
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Offensive cooldown glows: " .. OnOffFlag(cfg.showCooldowns))
        else
            RG.Print("Usage: /rg cooldowns on|off")
        end
    elseif cmd == "defensives" then
        if arg == "on" or arg == "off" then
            cfg.showDefensives = (arg == "on")
            cfg.showSecondary = (cfg.showCooldowns or cfg.showDefensives) and true or false
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Defensive glows: " .. OnOffFlag(cfg.showDefensives))
        else
            RG.Print("Usage: /rg defensives on|off")
        end
    elseif cmd == "interrupts" then
        if arg == "on" or arg == "off" then
            cfg.showInterrupts = (arg == "on")
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Auto-interrupt highlights: " .. OnOffFlag(cfg.showInterrupts))
        else
            RG.Print("Usage: /rg interrupts on|off")
        end
    elseif cmd == "dispels" or cmd == "purge" then
        if arg == "on" or arg == "off" then
            cfg.showDispels = (arg == "on")
        else
            cfg.showDispels = not cfg.showDispels
        end
        if RG.EvaluateRotation then RG:EvaluateRotation() end
        if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
        RG.Print("Auto-Dispel / Purge highlights: " .. OnOffFlag(cfg.showDispels))
    elseif cmd == "trinkets" then
        if arg == "on" or arg == "off" then
            cfg.showTrinkets = (arg == "on")
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("On-use trinket highlights: " .. OnOffFlag(cfg.showTrinkets))
        else
            RG.Print("Usage: /rg trinkets on|off")
        end
    elseif cmd == "consumables" then
        if arg == "on" or arg == "off" then
            cfg.showConsumables = (arg == "on")
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Combat consumable highlights: " .. OnOffFlag(cfg.showConsumables))
        else
            RG.Print("Usage: /rg consumables on|off")
        end
    elseif cmd == "tooltip" then
        if arg == "on" or arg == "off" then
            cfg.showSpellIdTooltip = (arg == "on")
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Spell & Item ID tooltips: " .. OnOffFlag(cfg.showSpellIdTooltip))
        else
            RG.Print("Usage: /rg tooltip on|off")
        end
    elseif cmd == "custom" or cmd == "editor" then
        if RG.OpenCustomEditor then RG:OpenCustomEditor() end
    elseif cmd == "preview" then
        if RG.TriggerBarPreview then RG:TriggerBarPreview() end
    elseif cmd == "options" or cmd == "config" then
        if RG.OpenOptionsPanel then RG:OpenOptionsPanel() end
    elseif cmd == "debug" then
        local cf = RG.GetPlayerClassFile() or "UNKNOWN"
        local specIdx, specName = RG:GetActiveSpecInfo()
        local modState = RG.activeClass and "|cff38D975loaded|r" or "|cffF56565missing|r"
        local btnCnt = RG.knownActionButtons and #RG.knownActionButtons or 0
        local plateCnt = RG.GetEnemyPlateCount and RG:GetEnemyPlateCount() or 0
        local tgtOverride = cfg.forceSingleTarget and "ST" or (cfg.forceTargetCount > 0 and tostring(cfg.forceTargetCount) or "auto")
        local ttdVal = RG.GetTargetTTD and RG:GetTargetTTD() or 999
        RG.Print(string.format("Debug v%s: class=%s spec=%d(%s) module=%s buttons=%d enemyPlates=%d targets=%s hud=%s queue=%d cdOnly=%s bossCD=%s paused=%s ttd=%.1fs", RG.version, cf, specIdx, specName, modState, btnCnt, plateCnt, tgtOverride, tostring(cfg.hudEnabled), cfg.hudQueueSize, tostring(cfg.cdOnlyMode), tostring(cfg.bossOnlyCooldowns), tostring(RG.paused), ttdVal))
        if RG.DebugCombat then RG:DebugCombat() end
    else
        local cf = RG.GetPlayerClassFile() or "?"
        local specIdx, specName = RG:GetActiveSpecInfo()
        local isCustom = RG.GetActiveCustomRotation and (RG:GetActiveCustomRotation(cf, specIdx) ~= nil)
        local customTag = isCustom and " |cffFFD933[Custom]|r" or ""
        local modTxt = RG.activeClass and ("|cff38D975" .. cf .. "/" .. specName .. "|r" .. customTag) or ("|cffF56565no module (" .. cf .. ")|r" .. customTag)
        RG.Print(string.format("v%s | %s | Module: %s | Style: %s | Color: %s | Scale: %.2fx | Tick: %.2fs", RG.version, OnOffFlag(cfg.enabled), modTxt, cfg.style, cfg.colorMode, cfg.scale, cfg.interval))
        RG.Print("Commands: /rg on|off | pause | mode | bosscd | hp | mana | style | color | scale | interval | st | targets | hud | barglow | cdonly | combat | cooldowns | defensives | interrupts | dispels | trinkets | consumables | immune | minimap | version | tooltip | buffs | weapon | range | target | custom | preview | debug | options")
    end
end

_G.SLASH_ROTAGLOW1 = "/rg"
_G.SLASH_ROTAGLOW2 = "/rotaglow"
_G.SlashCmdList["ROTAGLOW"] = HandleSlash

-- Bootstrap lifecycle
local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("ADDON_LOADED")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        RG:EnsureDB()
    elseif event == "PLAYER_LOGIN" then
        RG:EnsureDB()
        if RG.RebuildSpellBookCache then RG:RebuildSpellBookCache() end
        if RG.RebuildActionBarCache then RG:RebuildActionBarCache(true) end
        RG:LoadClassModule()
        if RG.InitGlowEngine then RG:InitGlowEngine() end
        if RG.InitHudFrame then RG:InitHudFrame() end
        if RG.InitCombatEngine then RG:InitCombatEngine() end
        if RG.InitTooltipID then RG:InitTooltipID() end
        if RG.InitMinimapButton then RG:InitMinimapButton() end
        if RG.InitVersionCheck then RG:InitVersionCheck() end
        if RG.RegisterOptionsPanel then RG:RegisterOptionsPanel() end
        -- One-time delayed scan for late-loading action bar addons
        if C_Timer and C_Timer.After then
            C_Timer.After(2.0, function()
                if RG.RebuildSpellBookCache then RG:RebuildSpellBookCache() end
                if RG.RebuildActionBarCache then RG:RebuildActionBarCache(true) end
                if RG.UpdateMissingBuffGlows then RG:UpdateMissingBuffGlows() end
                if RG.UpdateMissingWeaponBuffGlows then RG:UpdateMissingWeaponBuffGlows() end
            end)
        end
        self:UnregisterEvent("PLAYER_LOGIN")
    end
end)
