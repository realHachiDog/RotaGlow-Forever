-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow - Core\TooltipID.lua
-- Clean-room Spell, Aura & Item ID tooltip helper (Forever 16001 safe)
-- Pure Lua 5.1 - Zero external libraries

local _, RG = ...

local IsSecretValue = RG.IsSecretValue
local initialized   = false

local function TooltipHasLabel(tooltip, label)
    if not tooltip or not tooltip.GetName or not tooltip.NumLines then return false end
    local name = tooltip:GetName()
    if type(name) ~= "string" then return false end
    local okN, numLines = pcall(tooltip.NumLines, tooltip)
    if not okN or type(numLines) ~= "number" then return false end
    for i = 1, numLines do
        local left = rawget(_G, name .. "TextLeft" .. i)
        if left and left.GetText then
            local okT, text = pcall(left.GetText, left)
            if okT and not IsSecretValue(text) and type(text) == "string" then
                if string.find(text, label, 1, true) then
                    return true
                end
            end
        end
    end
    return false
end

local function AddIdLine(tooltip, label, idValue)
    local cfg = RG:EnsureDB()
    if not cfg.showSpellIdTooltip then return end
    if not tooltip or not tooltip.AddDoubleLine then return end
    if IsSecretValue(idValue) then return end
    local num = tonumber(idValue)
    if not num or num <= 0 then return end
    if TooltipHasLabel(tooltip, label) then return end
    tooltip:AddDoubleLine("|cffE5B842" .. label .. "|r", "|cffffffff" .. tostring(num) .. "|r")
    if tooltip.Show then pcall(tooltip.Show, tooltip) end
end

function RG:InitTooltipID()
    if initialized then return end
    initialized = true

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        local tdt = Enum.TooltipDataType
        if tdt.Spell ~= nil then
            TooltipDataProcessor.AddTooltipPostCall(tdt.Spell, function(tooltip, data)
                if type(data) == "table" and data.id then
                    AddIdLine(tooltip, "Spell ID", data.id)
                end
            end)
        end
        if tdt.UnitAura ~= nil then
            TooltipDataProcessor.AddTooltipPostCall(tdt.UnitAura, function(tooltip, data)
                if type(data) ~= "table" then return end
                if data.id then
                    AddIdLine(tooltip, "Aura Spell ID", data.id)
                elseif data.auraInstanceID and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID and tooltip and tooltip.GetUnit then
                    local okU, _, unit = pcall(tooltip.GetUnit, tooltip)
                    if okU and not IsSecretValue(unit) and type(unit) == "string" then
                        local okA, aura = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, data.auraInstanceID)
                        if okA and not IsSecretValue(aura) and type(aura) == "table" and not IsSecretValue(aura.spellId) and aura.spellId then
                            AddIdLine(tooltip, "Aura Spell ID", aura.spellId)
                        end
                    end
                end
            end)
        end
        if tdt.Item ~= nil then
            TooltipDataProcessor.AddTooltipPostCall(tdt.Item, function(tooltip, data)
                if type(data) == "table" and data.id then
                    AddIdLine(tooltip, "Item ID", data.id)
                end
            end)
        end
        if tdt.Macro ~= nil then
            TooltipDataProcessor.AddTooltipPostCall(tdt.Macro, function(tooltip, data)
                if type(data) == "table" and data.id and GetMacroSpell then
                    local ok, mSpell = pcall(GetMacroSpell, data.id)
                    if ok and not IsSecretValue(mSpell) and type(mSpell) == "number" then
                        AddIdLine(tooltip, "Spell ID", mSpell)
                    end
                end
            end)
        end
        return
    end

    -- Legacy fallback if TooltipDataProcessor is absent
    if GameTooltip and GameTooltip.HookScript then
        if GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetSpell") then
            GameTooltip:HookScript("OnTooltipSetSpell", function(self)
                if self.GetSpell then
                    local ok, _, sid = pcall(self.GetSpell, self)
                    if ok and sid then AddIdLine(self, "Spell ID", sid) end
                end
            end)
        end
        if GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetItem") then
            GameTooltip:HookScript("OnTooltipSetItem", function(self)
                if self.GetItem then
                    local ok, _, link = pcall(self.GetItem, self)
                    if ok and not IsSecretValue(link) and type(link) == "string" then
                        local itemId = tonumber(string.match(link, "item:(%d+)"))
                        if itemId then AddIdLine(self, "Item ID", itemId) end
                    end
                end
            end)
        end
    end
end
