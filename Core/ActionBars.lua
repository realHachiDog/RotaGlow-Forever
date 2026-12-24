-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow - Core\ActionBars.lua
-- Universal cached spellbook & action bar scanner (Zero bundled external libraries)
-- Supports Blizzard UI, Bartender4, Dominos, ElvUI, ButtonForge, SVUI_ActionBars,
-- SyncUI, LUI, DiabolicUI, AzeriteUI, Neuron, KkthnxUI, and any LibActionButton-1.0* addon.

local _, RG = ...

local IsSecretValue      = RG.IsSecretValue
local GetSpellNameSafe   = RG.GetSpellNameSafe
local NormalizeSpellName = RG.NormalizeSpellName
local WipeTable          = RG.WipeTable

local legacyGetNumSpellTabs  = rawget(_G, "GetNumSpellTabs")
local legacyGetSpellTabInfo  = rawget(_G, "GetSpellTabInfo")
local legacyGetSpellBookItem = rawget(_G, "GetSpellBookItemInfo")

local BLIZZ_BAR_PREFIXES = {
    "ActionButton",
    "MultiBarBottomLeftButton",
    "MultiBarBottomRightButton",
    "MultiBarRightButton",
    "MultiBarLeftButton",
    "MultiBar5Button",
    "MultiBar6Button",
    "MultiBar7Button",
    "MultiBarBottomLeftActionButton",
    "MultiBarBottomRightActionButton",
    "MultiBarRightActionButton",
    "MultiBarLeftActionButton",
    "MultiBar5ActionButton",
    "MultiBar6ActionButton",
    "MultiBar7ActionButton",
    "OverrideActionBarButton",
}

RG.knownActionButtons = {}
RG.registeredButtons  = {} -- [btn] = true (external custom bar addons)
RG.detectedBarAddons  = {}
RG.spellBookByName    = {} -- [normName] = { highest = id, ids = { id1, ... } }
RG.knownSpellNames    = {} -- [normName] = true
RG.knownSpellIds      = {} -- [spellId] = true
RG.buttonsBySpellId   = {} -- [spellId] = { btn1, ... }
RG.buttonsBySpellName = {} -- [normName] = { btn1, ... }
RG.buttonsByItemId    = {} -- [itemId] = { btn1, ... }
RG.buttonsBySlot      = {} -- [slotId] = { btn1, ... } (e.g. 13, 14 trinkets)
RG.spellIdByButton    = {} -- [btn] = spellId
RG.macroTextByButton  = {} -- [btn] = lowercased macro name + body

local knownButtonsDirty = true
local barCacheDirty     = true
local barRefreshTimer   = nil
local emptyList         = {}

local function IsAddonLoadedSafe(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, res = pcall(C_AddOns.IsAddOnLoaded, name)
        if ok then return res == true end
    end
    local fn = rawget(_G, "IsAddOnLoaded")
    if type(fn) == "function" then
        local ok, res = pcall(fn, name)
        if ok then return res == true end
    end
    return false
end

function RG.GetButtonActionSlot(btn)
    if not btn or type(btn) ~= "table" then return nil end
    if btn.GetPagedID then
        local ok, val = pcall(btn.GetPagedID, btn)
        if ok and not IsSecretValue(val) and type(val) == "number" and val > 0 then
            return val
        end
    end
    if btn.CalculateAction then
        local ok, val = pcall(btn.CalculateAction, btn)
        if ok and not IsSecretValue(val) and type(val) == "number" and val > 0 then
            return val
        end
    end
    if not IsSecretValue(btn.action) and type(btn.action) == "number" and btn.action > 0 then
        return btn.action
    end
    if btn.GetAttribute then
        local ok, val = pcall(btn.GetAttribute, btn, "action")
        local num = ok and not IsSecretValue(val) and tonumber(val) or nil
        if num and num > 0 then
            return num
        end
    end
    return nil
end

function RG:RegisterActionButton(btn)
    if type(btn) ~= "table" then return false end
    self.registeredButtons[btn] = true
    knownButtonsDirty = true
    barCacheDirty = true
    return true
end

function RG:GetKnownActionButtons(force)
    if not knownButtonsDirty and not force then
        return self.knownActionButtons
    end

    local list = {}
    local seen = {}
    WipeTable(self.detectedBarAddons)
    local detected = self.detectedBarAddons

    local function add(btn)
        if btn and not seen[btn] and type(btn) == "table" then
            seen[btn] = true
            list[#list + 1] = btn
        end
    end

    -- 1. Blizzard standard & override action bars
    for p = 1, #BLIZZ_BAR_PREFIXES do
        local prefix = BLIZZ_BAR_PREFIXES[p]
        local maxIdx = (prefix == "OverrideActionBarButton") and 6 or 12
        for i = 1, maxIdx do
            add(rawget(_G, prefix .. i))
        end
    end

    -- 2. Passive LibActionButton-1.0* auto-discovery (zero bundled libraries!)
    -- Covers Bartender4, ElvUI, KkthnxUI, NDui, ls_UI, LUI, and any future LAB fork
    local ls = rawget(_G, "LibStub")
    if type(ls) == "table" and type(ls.libs) == "table" then
        for libName, lib in pairs(ls.libs) do
            if type(libName) == "string" and string.sub(libName, 1, 19) == "LibActionButton-1.0"
                and type(lib) == "table" and type(lib.GetAllButtons) == "function"
            then
                local ok, buttons = pcall(lib.GetAllButtons, lib)
                if ok and type(buttons) == "table" then
                    detected[libName] = true
                    for btn in pairs(buttons) do
                        if type(btn) == "table" then
                            add(btn)
                        elseif type(buttons[btn]) == "table" then
                            add(buttons[btn])
                        end
                    end
                end
            end
        end
    end

    -- 3. Addon-gated frame scans (only execute when that bar addon is actually loaded)
    if IsAddonLoadedSafe("Bartender4") then
        detected["Bartender4"] = true
        for i = 1, 120 do add(rawget(_G, "BT4Button" .. i)) end
    end
    if IsAddonLoadedSafe("Dominos") then
        detected["Dominos"] = true
        for i = 1, 168 do add(rawget(_G, "DominosActionButton" .. i)) end
    end
    if IsAddonLoadedSafe("ElvUI") then
        detected["ElvUI"] = true
        for b = 1, 15 do
            for i = 1, 12 do add(rawget(_G, "ElvUI_Bar" .. b .. "Button" .. i)) end
        end
    end
    if IsAddonLoadedSafe("ButtonForge") then
        detected["ButtonForge"] = true
        for i = 1, 200 do add(rawget(_G, "ButtonForge" .. i)) end
    end
    if IsAddonLoadedSafe("SVUI_ActionBars") then
        detected["SVUI_ActionBars"] = true
        for b = 1, 10 do
            for i = 1, 12 do add(rawget(_G, "SVUI_ActionBar" .. b .. "_Button" .. i)) end
        end
    end
    if IsAddonLoadedSafe("SyncUI") then
        detected["SyncUI"] = true
        for i = 1, 12 do add(rawget(_G, "SyncUI_ActionBarButton" .. i)) end
        for b = 1, 5 do
            for i = 1, 12 do add(rawget(_G, "SyncUI_Multibar" .. b .. "Button" .. i)) end
        end
    end
    if IsAddonLoadedSafe("LUI") then
        detected["LUI"] = true
        for b = 1, 6 do
            for i = 1, 12 do add(rawget(_G, "LUI_ActionBar" .. b .. "Button" .. i)) end
        end
    end
    if IsAddonLoadedSafe("DiabolicUI") or IsAddonLoadedSafe("DiabolicUI2") then
        detected["DiabolicUI"] = true
        for i = 1, 60 do
            add(rawget(_G, "DiabolicUIActionButton" .. i))
            add(rawget(_G, "GP_ActionButton" .. i))
        end
    end
    if IsAddonLoadedSafe("AzeriteUI") or IsAddonLoadedSafe("AzeriteUI5") then
        detected["AzeriteUI"] = true
        for i = 1, 60 do
            add(rawget(_G, "AzeriteUI_ActionButton" .. i))
            add(rawget(_G, "GP_ActionButton" .. i))
        end
    end
    if IsAddonLoadedSafe("Neuron") then
        detected["Neuron"] = true
        for b = 1, 12 do
            for i = 1, 24 do add(rawget(_G, "NeuronActionBar" .. b .. "Button" .. i)) end
        end
    end
    if IsAddonLoadedSafe("KkthnxUI") then
        detected["KkthnxUI"] = true
    end

    -- 4. Custom buttons registered via RotaGlowAPI:RegisterActionButton(btn)
    for btn in pairs(self.registeredButtons) do
        add(btn)
    end

    self.knownActionButtons = list
    knownButtonsDirty = false
    return list
end

function RG:RebuildSpellBookCache()
    WipeTable(self.spellBookByName)
    WipeTable(self.knownSpellNames)
    WipeTable(self.knownSpellIds)

    local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
    if C_SpellBook and C_SpellBook.GetSpellBookSkillLineInfo and C_SpellBook.GetSpellBookItemInfo then
        local lineIdx = 1
        while true do
            local okL, line = pcall(C_SpellBook.GetSpellBookSkillLineInfo, lineIdx)
            if not okL or not line then break end
            local offset = line.itemIndexOffset or 0
            local count  = line.numSpellBookItems or 0
            for slot = offset + 1, offset + count do
                local okI, info = pcall(C_SpellBook.GetSpellBookItemInfo, slot, bank)
                if okI and info and not IsSecretValue(info.spellID) and type(info.spellID) == "number" then
                    if not info.isPassive then
                        local sid = info.spellID
                        self.knownSpellIds[sid] = true
                        local nm = GetSpellNameSafe(sid)
                        local key = NormalizeSpellName(nm)
                        if key then
                            self.knownSpellNames[key] = true
                            local entry = self.spellBookByName[key]
                            if not entry then
                                entry = { highest = sid, ids = { sid } }
                                self.spellBookByName[key] = entry
                            else
                                entry.ids[#entry.ids + 1] = sid
                                entry.highest = sid
                            end
                        end
                    end
                end
            end
            lineIdx = lineIdx + 1
        end
    elseif type(legacyGetNumSpellTabs) == "function" and type(legacyGetSpellTabInfo) == "function" and type(legacyGetSpellBookItem) == "function" then
        local okN, numTabs = pcall(legacyGetNumSpellTabs)
        if okN and type(numTabs) == "number" then
            for t = 1, numTabs do
                local okT, _, _, offset, count = pcall(legacyGetSpellTabInfo, t)
                if okT and offset and count then
                    for slot = offset + 1, offset + count do
                        local okI, itemType, sid = pcall(legacyGetSpellBookItem, slot, "spell")
                        if okI and itemType == "SPELL" and type(sid) == "number" then
                            self.knownSpellIds[sid] = true
                            local key = NormalizeSpellName(GetSpellNameSafe(sid))
                            if key then
                                self.knownSpellNames[key] = true
                                local entry = self.spellBookByName[key]
                                if not entry then
                                    entry = { highest = sid, ids = { sid } }
                                    self.spellBookByName[key] = entry
                                else
                                    entry.ids[#entry.ids + 1] = sid
                                    entry.highest = sid
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

function RG:ResolveHighestRank(spellId)
    if type(spellId) ~= "number" then return nil end
    local nm = GetSpellNameSafe(spellId)
    local key = NormalizeSpellName(nm)
    if key then
        local entry = self.spellBookByName[key]
        if entry and entry.highest then
            return entry.highest
        end
    end
    if self.knownSpellIds[spellId] then
        return spellId
    end
    if IsPlayerSpell then
        local ok, res = pcall(IsPlayerSpell, spellId)
        if ok and not IsSecretValue(res) and res == true then
            return spellId
        end
    end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, res = pcall(C_SpellBook.IsSpellKnown, spellId)
        if ok and not IsSecretValue(res) and res == true then
            return spellId
        end
    end
    if C_SpellBook and C_SpellBook.IsSpellInSpellBook then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local ok, res = pcall(C_SpellBook.IsSpellInSpellBook, spellId, bank)
        if ok and not IsSecretValue(res) and res == true then
            return spellId
        end
    end
    return nil
end

function RG:IsSpellKnownByNameOrId(spellId)
    return self:ResolveHighestRank(spellId) ~= nil
end

local function AddUniqueButton(tbl, key, btn)
    if not key then return end
    local list = tbl[key]
    if not list then
        list = { btn }
        tbl[key] = list
        return
    end
    for i = 1, #list do
        if list[i] == btn then return end
    end
    list[#list + 1] = btn
end

function RG:RebuildActionBarCache(force)
    if not barCacheDirty and not force then return end
    WipeTable(self.buttonsBySpellId)
    WipeTable(self.buttonsBySpellName)
    WipeTable(self.buttonsByItemId)
    WipeTable(self.buttonsBySlot)
    WipeTable(self.spellIdByButton)
    WipeTable(self.macroTextByButton)

    local btns = self:GetKnownActionButtons(force)
    local seen = {}

    local function recordSpell(btn, sid, nameHint)
        if type(sid) == "number" and not IsSecretValue(sid) then
            AddUniqueButton(self.buttonsBySpellId, sid, btn)
            if not self.spellIdByButton[btn] then
                self.spellIdByButton[btn] = sid
            end
            local key = NormalizeSpellName(nameHint or GetSpellNameSafe(sid))
            if key then
                AddUniqueButton(self.buttonsBySpellName, key, btn)
            end
        elseif type(nameHint) == "string" and nameHint ~= "" and not IsSecretValue(nameHint) then
            local key = NormalizeSpellName(nameHint)
            if key then
                AddUniqueButton(self.buttonsBySpellName, key, btn)
            end
        end
    end

    local function recordItem(btn, itemId)
        if type(itemId) ~= "number" or IsSecretValue(itemId) then return end
        AddUniqueButton(self.buttonsByItemId, itemId, btn)
        if C_Item and C_Item.GetItemSpell then
            local okS, _, itSpellId = pcall(C_Item.GetItemSpell, itemId)
            if okS and not IsSecretValue(itSpellId) and type(itSpellId) == "number" then
                recordSpell(btn, itSpellId, nil)
            end
        end
    end

    local function recordMacro(btn, macroRef)
        if not macroRef then return end
        if GetMacroSpell then
            local okM, mSpell = pcall(GetMacroSpell, macroRef)
            if okM and not IsSecretValue(mSpell) then
                if type(mSpell) == "number" then
                    recordSpell(btn, mSpell, nil)
                elseif type(mSpell) == "string" and mSpell ~= "" then
                    recordSpell(btn, nil, mSpell)
                end
            end
        end
        if GetMacroInfo then
            local okI, mName, _, mBody = pcall(GetMacroInfo, macroRef)
            if okI then
                local partA = (not IsSecretValue(mName) and type(mName) == "string") and mName or ""
                local partB = (not IsSecretValue(mBody) and type(mBody) == "string") and mBody or ""
                if partA ~= "" or partB ~= "" then
                    local lower = string.lower(partA .. " " .. partB)
                    self.macroTextByButton[btn] = lower
                    if string.find(lower, "/use[^\n]*%f[%d]13%f[%D]") then
                        AddUniqueButton(self.buttonsBySlot, 13, btn)
                    end
                    if string.find(lower, "/use[^\n]*%f[%d]14%f[%D]") then
                        AddUniqueButton(self.buttonsBySlot, 14, btn)
                    end
                end
            end
        end
    end

    for i = 1, #btns do
        local btn = btns[i]
        if btn and not seen[btn] and (not btn.IsShown or btn:IsShown()) then
            seen[btn] = true
            local resolved = false

            -- LibActionButton-1.0 standard GetAction() method
            if type(btn.GetAction) == "function" then
                local okA, aType, aVal = pcall(btn.GetAction, btn)
                if okA and not IsSecretValue(aType) and not IsSecretValue(aVal) then
                    if aType == "action" and type(aVal) == "number" and GetActionInfo then
                        local okI, iType, iId = pcall(GetActionInfo, aVal)
                        if okI and not IsSecretValue(iType) and not IsSecretValue(iId) then
                            if iType == "spell" and type(iId) == "number" then
                                recordSpell(btn, iId, nil); resolved = true
                            elseif iType == "macro" and iId then
                                recordMacro(btn, iId); resolved = true
                            elseif iType == "item" and type(iId) == "number" then
                                recordItem(btn, iId); resolved = true
                            end
                        end
                    elseif aType == "spell" and type(aVal) == "number" then
                        recordSpell(btn, aVal, nil); resolved = true
                    elseif aType == "macro" and aVal then
                        recordMacro(btn, aVal); resolved = true
                    elseif aType == "item" and type(aVal) == "number" then
                        recordItem(btn, aVal); resolved = true
                    end
                end
            end

            -- Fallback: GetActionInfo on button action slot
            if not resolved then
                local action = RG.GetButtonActionSlot(btn)
                if action and GetActionInfo then
                    local ok, aType, aId = pcall(GetActionInfo, action)
                    if ok and not IsSecretValue(aType) and not IsSecretValue(aId) then
                        if aType == "spell" and type(aId) == "number" then
                            recordSpell(btn, aId, nil); resolved = true
                        elseif aType == "macro" and aId then
                            recordMacro(btn, aId); resolved = true
                        elseif aType == "item" and type(aId) == "number" then
                            recordItem(btn, aId); resolved = true
                        end
                    end
                end
            end

            -- Fallback: direct GetSpellId() method (LAB / Neuron / custom bars)
            if not resolved and type(btn.GetSpellId) == "function" then
                local okS, sid = pcall(btn.GetSpellId, btn)
                if okS and not IsSecretValue(sid) and type(sid) == "number" and sid > 0 then
                    recordSpell(btn, sid, nil); resolved = true
                end
            end

            -- Fallback: secure button attributes (macro/spell/item)
            if not resolved and btn.GetAttribute then
                local okT, bType = pcall(btn.GetAttribute, btn, "type")
                if okT and not IsSecretValue(bType) then
                    if bType == "spell" then
                        local okS, spRef = pcall(btn.GetAttribute, btn, "spell")
                        if okS and not IsSecretValue(spRef) then
                            if type(spRef) == "number" then
                                recordSpell(btn, spRef, nil)
                            elseif type(spRef) == "string" and spRef ~= "" then
                                recordSpell(btn, nil, spRef)
                            end
                        end
                    elseif bType == "macro" then
                        local okM, mRef = pcall(btn.GetAttribute, btn, "macro")
                        if okM and not IsSecretValue(mRef) and mRef then
                            recordMacro(btn, mRef)
                        end
                    elseif bType == "item" then
                        local okI, itRef = pcall(btn.GetAttribute, btn, "item")
                        if okI and not IsSecretValue(itRef) and type(itRef) == "number" then
                            recordItem(btn, itRef)
                        end
                    end
                end
            end
        end
    end

    barCacheDirty = false
end

function RG:GetButtonsForSpell(spellId)
    if type(spellId) ~= "number" then return emptyList end
    if barCacheDirty then self:RebuildActionBarCache() end

    local direct = self.buttonsBySpellId[spellId]
    if direct and #direct > 0 then return direct end

    local rankId = self:ResolveHighestRank(spellId)
    if rankId and rankId ~= spellId then
        local ranked = self.buttonsBySpellId[rankId]
        if ranked and #ranked > 0 then return ranked end
    end

    local key = NormalizeSpellName(GetSpellNameSafe(spellId))
    if key then
        local byName = self.buttonsBySpellName[key]
        if byName and #byName > 0 then return byName end
    end
    return emptyList
end

function RG:HasSpellOnBars(spellId)
    local btns = self:GetButtonsForSpell(spellId)
    return btns and #btns > 0
end

local itemBtnsScratch = {}
local itemBtnsSeen    = {}
function RG:GetButtonsForItem(itemId, slotId, spellId)
    if barCacheDirty then self:RebuildActionBarCache() end
    WipeTable(itemBtnsScratch)
    WipeTable(itemBtnsSeen)

    local function collect(list)
        if not list then return end
        for i = 1, #list do
            local b = list[i]
            if b and not itemBtnsSeen[b] then
                itemBtnsSeen[b] = true
                itemBtnsScratch[#itemBtnsScratch + 1] = b
            end
        end
    end

    if type(itemId) == "number" then
        collect(self.buttonsByItemId[itemId])
    end
    if type(slotId) == "number" then
        collect(self.buttonsBySlot[slotId])
    end
    if type(spellId) == "number" then
        collect(self:GetButtonsForSpell(spellId))
    end
    return (#itemBtnsScratch > 0) and itemBtnsScratch or emptyList
end

function RG:GetHotkeyForSpell(spellId)
    local btns = self:GetButtonsForSpell(spellId)
    if not btns or #btns == 0 then return nil end
    local btn = btns[1]
    local hk = btn and btn.HotKey
    if not (hk and hk.GetText) then return nil end
    local ok, text = pcall(hk.GetText, hk)
    if not ok or IsSecretValue(text) or type(text) ~= "string" then return nil end
    if text == "" or text == (rawget(_G, "RANGE_INDICATOR") or "●") then return nil end
    local short = string.upper(text)
    short = string.gsub(short, "SHIFT%-", "S-")
    short = string.gsub(short, "CTRL%-", "C-")
    short = string.gsub(short, "ALT%-", "A-")
    short = string.gsub(short, "MOUSE WHEEL UP", "MWU")
    short = string.gsub(short, "MOUSE WHEEL DOWN", "MWD")
    short = string.gsub(short, "BUTTON", "M")
    return short
end

function RG:GetButtonsMatchingTokens(tokens, ignoreCreate)
    if type(tokens) ~= "table" or #tokens == 0 then return emptyList end
    if barCacheDirty then self:RebuildActionBarCache() end
    local out = nil
    for btn, text in pairs(self.macroTextByButton) do
        if (not ignoreCreate) or not string.find(text, "create ", 1, true) then
            for i = 1, #tokens do
                if string.find(text, tokens[i], 1, true) then
                    if not out then out = {} end
                    out[#out + 1] = btn
                    break
                end
            end
        end
    end
    return out or emptyList
end

function RG:CollectPreviewButtons(maxCount)
    local found, seen = {}, {}
    local btns = self:GetKnownActionButtons()
    for i = 1, #btns do
        local btn = btns[i]
        if btn and not seen[btn] and (not btn.IsShown or btn:IsShown()) then
            if not btn.GetWidth or (btn:GetWidth() or 0) > 0 then
                local slot = RG.GetButtonActionSlot(btn)
                if (slot and (not HasAction or HasAction(slot))) or self.spellIdByButton[btn] then
                    seen[btn] = true
                    found[#found + 1] = btn
                    if #found >= maxCount then return found end
                end
            end
        end
    end
    for i = 1, 12 do
        local btn = rawget(_G, "ActionButton" .. i)
        if btn and not seen[btn] and (not btn.IsShown or btn:IsShown()) then
            found[#found + 1] = btn
            if #found >= maxCount then return found end
        end
    end
    return found
end

function RG:ScheduleBarRefresh(rebuildSpellbook, rebuildKnown)
    if rebuildKnown then knownButtonsDirty = true end
    barCacheDirty = true
    if barRefreshTimer and barRefreshTimer.Cancel then
        pcall(barRefreshTimer.Cancel, barRefreshTimer)
    end
    local function doRefresh()
        barRefreshTimer = nil
        if rebuildSpellbook then
            RG:RebuildSpellBookCache()
        end
        RG:RebuildActionBarCache(rebuildKnown)
        if RG.UpdateMissingBuffGlows then RG:UpdateMissingBuffGlows() end
        if RG.UpdateMissingWeaponBuffGlows then RG:UpdateMissingWeaponBuffGlows() end
        if RG.EvaluateRotation then RG:EvaluateRotation() end
    end
    if C_Timer and C_Timer.NewTimer then
        barRefreshTimer = C_Timer.NewTimer(0.15, doRefresh)
    else
        doRefresh()
    end
end

-- Event watcher (zero ACTION_RANGE_CHECK_UPDATE spam, debounced!)
local barEv = CreateFrame("Frame")
barEv:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
barEv:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
barEv:RegisterEvent("UPDATE_BONUS_ACTIONBAR")
barEv:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
barEv:RegisterEvent("UPDATE_MACROS")
barEv:RegisterEvent("SPELLS_CHANGED")
barEv:SetScript("OnEvent", function(_, event)
    if event == "SPELLS_CHANGED" then
        RG:ScheduleBarRefresh(true, true)
    elseif event == "ACTIONBAR_PAGE_CHANGED" or event == "UPDATE_BONUS_ACTIONBAR" or event == "UPDATE_SHAPESHIFT_FORM" then
        RG:ScheduleBarRefresh(false, true)
    else
        RG:ScheduleBarRefresh(false, false)
    end
end)
