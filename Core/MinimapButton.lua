-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow - Core\MinimapButton.lua
-- Zero-library minimap button with draggable orbit & right-click Quick Menu
-- Pure Lua 5.1 / WoW: Forever (16001)

local _, RG = ...

local WHITE_TEX  = "Interface\\Buttons\\WHITE8x8"
local ICON_TEX   = "Interface\\Icons\\INV_Misc_Orb_05"
local BORDER_TEX = "Interface\\Minimap\\MiniMap-TrackingBorder"
local MASK_TEX   = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local mmButton   = nil
local quickMenu  = nil
local menuCatcher = nil
local dragging   = false

local function UpdateButtonPosition(angleDeg)
    if not mmButton or not Minimap then return end
    local rad = math.rad(angleDeg or 225)
    local w = (Minimap.GetWidth and Minimap:GetWidth()) or 140
    local radius = (w * 0.5) + 6
    mmButton:ClearAllPoints()
    mmButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * radius, math.sin(rad) * radius)
end

local function CloseQuickMenu()
    if quickMenu then quickMenu:Hide() end
    if menuCatcher then menuCatcher:Hide() end
end

local function RefreshQuickMenuRows()
    if not quickMenu or not quickMenu.rows then return end
    local cfg = RG:EnsureDB()
    for i = 1, #quickMenu.rows do
        local row = quickMenu.rows[i]
        if row.getState then
            local on = row.getState(cfg)
            row.stateText:SetText(on and "|cff38D975ON|r" or "|cffF56565OFF|r")
        end
    end
end

local function BuildQuickMenu()
    if quickMenu then return quickMenu end
    local L = RG.L or {}

    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:SetScript("OnClick", CloseQuickMenu)
    catcher:Hide()
    menuCatcher = catcher

    local m = CreateFrame("Frame", "RotaGlowQuickMenu", UIParent, "BackdropTemplate")
    m:SetSize(218, 250)
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:SetClampedToScreen(true)
    m:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
    m:SetBackdropColor(0.05, 0.07, 0.11, 0.97)
    m:SetBackdropBorderColor(0.90, 0.72, 0.26, 0.90)
    m:EnableMouse(true)
    m:Hide()

    local title = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("|cffE5B842RotaGlow|r  |cff94A3B8v" .. RG.version .. "|r")

    local div = m:CreateTexture(nil, "ARTWORK")
    div:SetHeight(1); div:SetPoint("TOPLEFT", 10, -28); div:SetPoint("TOPRIGHT", -10, -28)
    div:SetColorTexture(0.90, 0.72, 0.26, 0.45)

    local items = {
        {
            label = L["MM_ENABLE"] or "Enable RotaGlow",
            getState = function(c) return c.enabled end,
            onClick = function()
                if _G.RotaGlow_ToggleEnabled then _G.RotaGlow_ToggleEnabled() end
                RefreshQuickMenuRows()
            end,
        },
        {
            label = L["MM_PAUSE"] or "Pause Rotation",
            getState = function() return RG.paused end,
            onClick = function()
                if _G.RotaGlow_TogglePause then _G.RotaGlow_TogglePause() end
                RefreshQuickMenuRows()
            end,
        },
        {
            label = L["MM_FORCE_ST"] or "Force Single-Target",
            getState = function(c) return c.forceSingleTarget end,
            onClick = function()
                if _G.RotaGlow_ToggleForceST then _G.RotaGlow_ToggleForceST() end
                RefreshQuickMenuRows()
            end,
        },
        {
            label = L["MM_CD_ONLY"] or "CD-Only Mode",
            getState = function(c) return c.cdOnlyMode end,
            onClick = function()
                if _G.RotaGlow_ToggleCDOnly then _G.RotaGlow_ToggleCDOnly() end
                RefreshQuickMenuRows()
            end,
        },
        {
            label = L["MM_BOSS_CD"] or "Boss/Elite-Only CDs",
            getState = function(c) return c.bossOnlyCooldowns end,
            onClick = function()
                local c = RG:EnsureDB(); c.bossOnlyCooldowns = not c.bossOnlyCooldowns
                if RG.EvaluateRotation then RG:EvaluateRotation() end
                if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
                RefreshQuickMenuRows()
            end,
        },
        {
            label = L["MM_CYCLE_MODE"] or "Cycle Mode (Auto/ST/AoE/CD)",
            onClick = function()
                if _G.RotaGlow_CycleMode then _G.RotaGlow_CycleMode() end
                RefreshQuickMenuRows()
            end,
        },
        {
            label = L["MM_HUD"] or "Floating Spell HUD",
            getState = function(c) return c.hudEnabled end,
            onClick = function()
                local c = RG:EnsureDB(); c.hudEnabled = not c.hudEnabled
                if RG.RefreshHudLayout then RG:RefreshHudLayout() end
                if RG.EvaluateRotation then RG:EvaluateRotation() end
                if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
                RefreshQuickMenuRows()
            end,
        },
        {
            label = L["MM_HUD_LOCK"] or "Lock HUD Position",
            getState = function(c) return c.hudLocked end,
            onClick = function()
                local c = RG:EnsureDB(); c.hudLocked = not c.hudLocked
                if RG.RefreshHudLayout then RG:RefreshHudLayout() end
                if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
                RefreshQuickMenuRows()
            end,
        },
        {
            label = L["MM_IMMUNE_SKIP"] or "Smart Immune Skip",
            getState = function(c) return c.smartImmuneSkip end,
            onClick = function()
                local c = RG:EnsureDB(); c.smartImmuneSkip = not c.smartImmuneSkip
                if RG.EvaluateRotation then RG:EvaluateRotation() end
                if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
                RefreshQuickMenuRows()
            end,
        },
        {
            label = L["MM_DISABLE_BARS"] or "Disable Bar Glows",
            getState = function(c) return c.disableBarGlow end,
            onClick = function()
                local c = RG:EnsureDB(); c.disableBarGlow = not c.disableBarGlow
                if RG.EvaluateRotation then RG:EvaluateRotation() end
                if RG.RefreshOptionsPanel then RG:RefreshOptionsPanel() end
                RefreshQuickMenuRows()
            end,
        },
        { sep = true },
        {
            label = L["MM_OPEN_OPTIONS"] or "Open Options...",
            onClick = function()
                CloseQuickMenu()
                if RG.OpenOptionsPanel then RG:OpenOptionsPanel() end
            end,
        },
        {
            label = L["MM_CUSTOM_EDITOR"] or "Custom Rotation Editor...",
            onClick = function()
                CloseQuickMenu()
                if RG.OpenCustomEditor then RG:OpenCustomEditor() end
            end,
        },
    }

    m.rows = {}
    local y = -34
    for i = 1, #items do
        local def = items[i]
        if def.sep then
            local s = m:CreateTexture(nil, "ARTWORK")
            s:SetHeight(1); s:SetPoint("TOPLEFT", 10, y - 3); s:SetPoint("TOPRIGHT", -10, y - 3)
            s:SetColorTexture(0.32, 0.38, 0.48, 0.55)
            y = y - 8
        else
            local btn = CreateFrame("Button", nil, m)
            btn:SetSize(202, 21)
            btn:SetPoint("TOPLEFT", 8, y)

            local hl = btn:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(0.95, 0.78, 0.28, 0.16)

            local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("LEFT", 6, 0)
            lbl:SetText(def.label)

            if def.getState then
                local st = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                st:SetPoint("RIGHT", -6, 0)
                btn.stateText = st
                btn.getState = def.getState
            end

            btn:SetScript("OnClick", def.onClick)
            m.rows[#m.rows + 1] = btn
            y = y - 22
        end
    end
    m:SetHeight(math.abs(y) + 8)
    m:SetScript("OnHide", function()
        if menuCatcher then menuCatcher:Hide() end
    end)

    if UISpecialFrames then
        UISpecialFrames[#UISpecialFrames + 1] = "RotaGlowQuickMenu"
    end
    quickMenu = m
    return m
end

local function ToggleQuickMenu()
    local m = BuildQuickMenu()
    if m:IsShown() then
        CloseQuickMenu()
        return
    end
    RefreshQuickMenuRows()
    m:ClearAllPoints()
    if mmButton then
        m:SetPoint("TOPRIGHT", mmButton, "BOTTOMLEFT", 0, -4)
    else
        m:SetPoint("CENTER")
    end
    if menuCatcher then menuCatcher:Show() end
    m:Show()
end

function RG:RefreshMinimapButton()
    if not mmButton then return end
    local cfg = RG:EnsureDB()
    UpdateButtonPosition(cfg.minimapAngle)
    mmButton:SetShown(cfg.minimapShown and true or false)
end

function RG:InitMinimapButton()
    if mmButton or not Minimap then return end
    local cfg = RG:EnsureDB()

    local b = CreateFrame("Button", "RotaGlowMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(22, 22)
    bg:SetPoint("CENTER", 0, 0)
    bg:SetColorTexture(0.06, 0.08, 0.12, 0.92)

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture(ICON_TEX)
    if icon.SetMask then
        pcall(icon.SetMask, icon, MASK_TEX)
    else
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", 0, 0)
    border:SetTexture(BORDER_TEX)

    b:SetScript("OnDragStart", function(self)
        dragging = true
        self:SetScript("OnUpdate", function()
            if not dragging or not Minimap then return end
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale() or 1
            if not mx or not my then return end
            local angle = math.deg(math.atan2((cy / scale) - my, (cx / scale) - mx))
            if angle < 0 then angle = angle + 360 end
            RG:EnsureDB().minimapAngle = angle
            UpdateButtonPosition(angle)
        end)
    end)
    b:SetScript("OnDragStop", function(self)
        dragging = false
        self:SetScript("OnUpdate", nil)
    end)

    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            ToggleQuickMenu()
        else
            CloseQuickMenu()
            if IsShiftKeyDown and IsShiftKeyDown() then
                if RG.OpenCustomEditor then RG:OpenCustomEditor() end
            else
                if RG.OpenOptionsPanel then RG:OpenOptionsPanel() end
            end
        end
    end)

    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local c = RG:EnsureDB()
        local L = RG.L or {}
        local cf = RG.GetPlayerClassFile() or "?"
        local _, specName = RG:GetActiveSpecInfo()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cffE5B842RotaGlow|r  |cff94A3B8v" .. RG.version .. "|r")
        GameTooltip:AddLine("|cff38D975" .. cf .. " / " .. specName .. "|r", 1, 1, 1)

        local flags = {}
        if RG.paused then flags[#flags + 1] = "PAUSED" end
        if c.forceSingleTarget then flags[#flags + 1] = "ST" end
        if c.cdOnlyMode then flags[#flags + 1] = "CD-Only" end
        if c.bossOnlyCooldowns then flags[#flags + 1] = "BossCD" end
        if c.hudEnabled then flags[#flags + 1] = "HUD" end
        if #flags > 0 then
            GameTooltip:AddLine("|cffFFD933" .. table.concat(flags, " • ") .. "|r")
        end

        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["MM_LEFT_CLICK"] or "Left-Click: Options", 0.85, 0.88, 0.94)
        GameTooltip:AddLine(L["MM_RIGHT_CLICK"] or "Right-Click: Quick Menu", 0.85, 0.88, 0.94)
        GameTooltip:AddLine(L["MM_SHIFT_CLICK"] or "Shift+Click: Custom Editor", 0.85, 0.88, 0.94)
        GameTooltip:AddLine(L["MM_DRAG"] or "Drag: Move button", 0.65, 0.70, 0.78)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    mmButton = b
    UpdateButtonPosition(cfg.minimapAngle)
    b:SetShown(cfg.minimapShown and true or false)
end
