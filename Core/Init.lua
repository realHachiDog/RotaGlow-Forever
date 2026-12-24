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
    default  = { 1.00, 0.85, 0.20 }, -- Gold (Rotation)
    proc     = { 1.00, 0.12, 0.08 }, -- Red (Proc)
    cooldown = { 1.00, 1.00, 1.00 }, -- White (Cooldown)
    debuff   = { 0.65, 0.30, 1.00 }, -- Purple (Debuff / DoT)
    buff     = { 0.20, 0.55, 1.00 }, -- Blue (Buff / Missing Self-Buff)
    weapon   = { 1.00, 0.55, 0.10 }, -- Orange (Missing Weapon Buff)
    oor      = { 0.95, 0.16, 0.16 }, -- Crimson Red (Out of Range)
}

RG.DEFAULTS = {
    enabled         = true,
    style           = "circling",
    scale           = 1.45,
    colorMode       = "smart",
    startAnim       = true,
    shimmerOverlay  = false,
    enemyTargetOnly = true,
    missingBuffs    = true,
    weaponBuffs     = true,
    rangeIndicator  = true,
    showSecondary   = true,
    interval        = 0.15,
}

local issecretvalueFn  = rawget(_G, "issecretvalue")
local canaccessvalueFn = rawget(_G, "canaccessvalue")
local legacySpellInfo  = rawget(_G, "GetSpellInfo")
local legacyGetSpec    = rawget(_G, "GetSpecialization")
local legacyGetTabs    = rawget(_G, "GetNumTalentTabs")
local legacyGetTabInfo = rawget(_G, "GetTalentTabInfo")

local spellNameCache      = {}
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
    if db.showSecondary == nil then db.showSecondary = RG.DEFAULTS.showSecondary end
    if not RG.VALID_STYLES[db.style] then db.style = RG.DEFAULTS.style end
    if not RG.VALID_COLOR_MODES[db.colorMode] then db.colorMode = RG.DEFAULTS.colorMode end

    local sc = tonumber(db.scale)
    if not sc or sc < 0.8 or sc > 2.0 then sc = RG.DEFAULTS.scale end
    db.scale = sc

    local iv = tonumber(db.interval)
    if not iv or iv < 0.05 or iv > 0.50 then iv = RG.DEFAULTS.interval end
    db.interval = iv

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

-- Slash commands
local function OnOffFlag(val)
    return val and "|cff38D975ON|r" or "|cffF56565OFF|r"
end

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
            cfg.showSecondary = (arg == "on")
            if RG.ClearSecondaryGlows and not cfg.showSecondary then RG:ClearSecondaryGlows() end
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
            RG.Print("Cooldown & defensive glows: " .. OnOffFlag(cfg.showSecondary))
        else
            RG.Print("Usage: /rg secondary on|off")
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
        RG.Print(string.format("Debug v%s: class=%s spec=%d(%s) module=%s buttons=%d enemyPlates=%d", RG.version, cf, specIdx, specName, modState, btnCnt, plateCnt))
        if RG.DebugCombat then RG:DebugCombat() end
    else
        local cf = RG.GetPlayerClassFile() or "?"
        local specIdx, specName = RG:GetActiveSpecInfo()
        local isCustom = RG.GetActiveCustomRotation and (RG:GetActiveCustomRotation(cf, specIdx) ~= nil)
        local customTag = isCustom and " |cffFFD933[Custom]|r" or ""
        local modTxt = RG.activeClass and ("|cff38D975" .. cf .. "/" .. specName .. "|r" .. customTag) or ("|cffF56565no module (" .. cf .. ")|r" .. customTag)
        RG.Print(string.format("v%s | %s | Module: %s | Style: %s | Color: %s | Scale: %.2fx | Tick: %.2fs", RG.version, OnOffFlag(cfg.enabled), modTxt, cfg.style, cfg.colorMode, cfg.scale, cfg.interval))
        RG.Print("Commands: /rg on|off | style <name> | color smart|class | scale <0.8-2.0> | interval <0.05-0.50> | flash | shimmer | buffs | weapon | range | target | secondary | custom | preview | debug | options")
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
        if RG.InitCombatEngine then RG:InitCombatEngine() end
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
