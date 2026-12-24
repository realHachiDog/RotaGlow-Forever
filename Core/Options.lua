-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow - Core\Options.lua
-- Native 2-tab localized Blizzard Options panel (ESC -> Options -> AddOns -> RotaGlow)
-- Pure Lua 5.1 - Zero external libraries

local _, RG = ...

local WHITE_TEX = "Interface\\Buttons\\WHITE8x8"
local optionsPanel = nil
local blizzCategoryID = nil
local updatingUI = false
local activeTab = 1

local function L(key, fallback)
    local tbl = RG.L
    if tbl and tbl[key] ~= nil and tbl[key] ~= key then
        return tbl[key]
    end
    return fallback or key
end

local SMART_COLOR_DEFS = {
    { key = "default",   label = "Rotation" },
    { key = "proc",      label = "Proc" },
    { key = "cooldown",  label = "Cooldown" },
    { key = "debuff",    label = "Debuff / DoT" },
    { key = "buff",      label = "Buff" },
    { key = "weapon",    label = "Weapon" },
    { key = "interrupt", label = "Interrupt" },
    { key = "oor",       label = "Out of Range" },
}

local previewCycleIndex  = 1
local previewOverrideKey = nil
local barPreviewTimer    = nil
local barPreviewButtons  = {}

local function ClearBarPreview()
    if barPreviewTimer and barPreviewTimer.Cancel then
        pcall(barPreviewTimer.Cancel, barPreviewTimer)
    end
    barPreviewTimer = nil
    for i = 1, #barPreviewButtons do
        RG:HideGlow(barPreviewButtons[i], "_rg_bar_preview")
    end
    barPreviewButtons = {}
end

function RG:TriggerBarPreview()
    ClearBarPreview()
    local cfg = RG:EnsureDB()
    local btns = RG:CollectPreviewButtons(5)
    if #btns == 0 then
        RG.Print("No visible action buttons found to preview.")
        return
    end
    local cr, cg, cb = RG.GetPlayerClassRGB()
    for i = 1, #btns do
        local btn = btns[i]
        local col
        if cfg.colorMode == "smart" then
            local p = SMART_COLOR_DEFS[((i - 1) % 5) + 1]
            local r, g, b = RG:GetSmartColor(p.key)
            col = { r, g, b, 0.95 }
        else
            col = { cr, cg, cb, 0.95 }
        end
        RG:ShowGlow(btn, "_rg_bar_preview", (i == 3) and "cooldown" or "normal", nil, col)
        barPreviewButtons[#barPreviewButtons + 1] = btn
    end
    RG.Print("Previewing |cff38D975" .. cfg.style .. "|r on " .. #btns .. " bar button(s) for 5s.")
    if C_Timer and C_Timer.NewTimer then
        barPreviewTimer = C_Timer.NewTimer(5, ClearBarPreview)
    end
end

local function RefreshEmbeddedPreview()
    if not optionsPanel or not optionsPanel.previewBtn then return end
    local btn = optionsPanel.previewBtn
    if not optionsPanel:IsShown() or activeTab ~= 1 then
        RG:HideGlow(btn, "_rg_panel_preview")
        return
    end
    local cfg = RG:EnsureDB()
    if btn.iconTex then
        local actTex = (GetActionTexture and GetActionTexture(1)) or nil
        btn.iconTex:SetTexture(actTex or "Interface\\Icons\\Spell_Shadow_ShadowBolt")
    end
    local col, capText, previewKey
    local title = L("OPT_LIVE_PREVIEW", "Live Preview")
    if previewOverrideKey and RG.DEFAULT_SMART_COLORS[previewOverrideKey] then
        previewKey = previewOverrideKey
        local r, g, b = RG:GetSmartColor(previewOverrideKey)
        local lbl = previewOverrideKey
        for i = 1, #SMART_COLOR_DEFS do
            if SMART_COLOR_DEFS[i].key == previewOverrideKey then lbl = SMART_COLOR_DEFS[i].label; break end
        end
        col = { r, g, b, 0.95 }
        capText = title .. "\n|cff94A3B8(" .. lbl .. " - click)|r"
    elseif cfg.colorMode == "smart" then
        local p = SMART_COLOR_DEFS[previewCycleIndex] or SMART_COLOR_DEFS[1]
        previewKey = p.key
        local r, g, b = RG:GetSmartColor(p.key)
        col = { r, g, b, 0.95 }
        capText = title .. "\n|cff94A3B8(" .. p.label .. " - click)|r"
    else
        local r, g, b = RG.GetPlayerClassRGB()
        col = { r, g, b, 0.95 }
        capText = title .. "\n|cff94A3B8(" .. L("OPT_COLOR_CLASS", "Class Color") .. ")|r"
    end
    if optionsPanel.previewHint then optionsPanel.previewHint:SetText(capText) end
    if cfg.enabled then
        RG:ShowGlow(btn, "_rg_panel_preview", "normal", nil, col)
        local ov = btn._rgOverlays and btn._rgOverlays["_rg_panel_preview"]
        if ov and ov.layers then
            local target = ov.layers[cfg.style] or ov.layers.clean
            if target then
                RG:ApplyOutOfRangeVisual(ov, target, previewKey == "oor", col[1], col[2], col[3], col[4])
            end
        end
    else
        RG:HideGlow(btn, "_rg_panel_preview")
    end
end

local function OpenSmartColorPicker(colorKey)
    if not ColorPickerFrame or not RG.DEFAULT_SMART_COLORS[colorKey] then return end
    RG:EnsureDB()
    local prevR, prevG, prevB = RG:GetSmartColor(colorKey)
    previewOverrideKey = colorKey
    RefreshEmbeddedPreview()

    local function applyColor(r, g, b)
        RG:SetSmartColor(colorKey, r, g, b)
        if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
        if optionsPanel and optionsPanel:IsShown() then
            local sw = optionsPanel.colorSwatches and optionsPanel.colorSwatches[colorKey]
            if sw and sw.swatch then sw.swatch:SetColorTexture(RG:GetSmartColor(colorKey)) end
            RefreshEmbeddedPreview()
        end
    end

    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({
            r = prevR, g = prevG, b = prevB, opacity = 1.0, hasOpacity = false,
            swatchFunc = function() local r, g, b = ColorPickerFrame:GetColorRGB(); applyColor(r, g, b) end,
            cancelFunc = function() applyColor(prevR, prevG, prevB) end,
        })
    else
        local setRGB = rawget(ColorPickerFrame, "SetColorRGB")
        if type(setRGB) == "function" then setRGB(ColorPickerFrame, prevR, prevG, prevB) end
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.previousValues = { prevR, prevG, prevB }
        ColorPickerFrame.func = function() local r, g, b = ColorPickerFrame:GetColorRGB(); applyColor(r, g, b) end
        ColorPickerFrame.opacityFunc = nil
        ColorPickerFrame.cancelFunc = function(restore)
            applyColor(restore and restore[1] or prevR, restore and restore[2] or prevG, restore and restore[3] or prevB)
        end
        ColorPickerFrame:Hide(); ColorPickerFrame:Show()
    end
end

local function SelectTab(idx)
    activeTab = idx
    if not optionsPanel then return end
    if optionsPanel.tabFrames then
        for i, frame in ipairs(optionsPanel.tabFrames) do
            frame:SetShown(i == idx)
        end
    end
    if optionsPanel.tabButtons then
        for i, btn in ipairs(optionsPanel.tabButtons) do
            if i == idx then
                btn:SetBackdropColor(0.24, 0.19, 0.08, 0.96)
                btn:SetBackdropBorderColor(0.95, 0.78, 0.28, 1.0)
                if btn.lbl then btn.lbl:SetTextColor(1.0, 0.88, 0.35) end
            else
                btn:SetBackdropColor(0.08, 0.10, 0.15, 0.92)
                btn:SetBackdropBorderColor(0.28, 0.33, 0.42, 0.85)
                if btn.lbl then btn.lbl:SetTextColor(0.82, 0.86, 0.92) end
            end
        end
    end
    if idx ~= 1 and optionsPanel.previewBtn then
        RG:HideGlow(optionsPanel.previewBtn, "_rg_panel_preview")
    else
        RefreshEmbeddedPreview()
    end
end

function RG:RefreshOptionsPanel()
    if not optionsPanel then return end
    local cfg = RG:EnsureDB()
    updatingUI = true

    if optionsPanel.statusText then
        local cf = RG.GetPlayerClassFile() or "?"
        local specIdx, specName = RG:GetActiveSpecInfo()
        local isCustom = RG.GetActiveCustomRotation and (RG:GetActiveCustomRotation(cf, specIdx) ~= nil)
        local customTag = isCustom and "  |cffFFD933[Custom Active]|r" or ""
        local modLabel = RG.activeClass and ("|cff38D975Loaded: " .. cf .. " / " .. specName .. "|r") or ("|cffF56565No class module for " .. cf .. "|r")
        optionsPanel.statusText:SetText("Status: " .. modLabel .. customTag .. "  |cff94A3B8• Zero external libraries|r")
        if optionsPanel.specBtn and optionsPanel.specBtn.lbl then
            local ov = RG:GetSpecOverride(cf)
            local modeTxt = (ov == 0) and (L("OPT_AUTO", "Auto") .. " (" .. specName .. ")") or (specName .. " (Manual)")
            optionsPanel.specBtn.lbl:SetText(string.format(L("OPT_SPEC_BTN", "Spec: %s"), modeTxt))
        end
    end

    if optionsPanel.checkboxes then
        for key, cb in pairs(optionsPanel.checkboxes) do
            cb:SetChecked(cfg[key] and true or false)
        end
    end
    if optionsPanel.styleButtons then
        for id, btn in pairs(optionsPanel.styleButtons) do
            if id == cfg.style then
                btn:SetBackdropColor(0.24, 0.19, 0.08, 0.96)
                btn:SetBackdropBorderColor(0.95, 0.78, 0.28, 1.0)
                if btn.lbl then btn.lbl:SetTextColor(1.0, 0.88, 0.35) end
            else
                btn:SetBackdropColor(0.08, 0.10, 0.15, 0.92)
                btn:SetBackdropBorderColor(0.28, 0.33, 0.42, 0.85)
                if btn.lbl then btn.lbl:SetTextColor(0.82, 0.86, 0.92) end
            end
        end
    end
    if optionsPanel.colorButtons then
        for id, btn in pairs(optionsPanel.colorButtons) do
            if id == cfg.colorMode then
                btn:SetBackdropColor(0.24, 0.19, 0.08, 0.96)
                btn:SetBackdropBorderColor(0.95, 0.78, 0.28, 1.0)
                if btn.lbl then btn.lbl:SetTextColor(1.0, 0.88, 0.35) end
            else
                btn:SetBackdropColor(0.08, 0.10, 0.15, 0.92)
                btn:SetBackdropBorderColor(0.28, 0.33, 0.42, 0.85)
                if btn.lbl then btn.lbl:SetTextColor(0.82, 0.86, 0.92) end
            end
        end
    end
    if optionsPanel.colorSwatches then
        for key, btn in pairs(optionsPanel.colorSwatches) do
            if btn.swatch then btn.swatch:SetColorTexture(RG:GetSmartColor(key)) end
        end
    end
    if optionsPanel.scaleSlider then optionsPanel.scaleSlider:SetValue(cfg.scale) end
    if optionsPanel.scaleVal then optionsPanel.scaleVal:SetText(string.format("%.2fx", cfg.scale)) end
    if optionsPanel.intervalSlider then optionsPanel.intervalSlider:SetValue(cfg.interval) end
    if optionsPanel.intervalVal then optionsPanel.intervalVal:SetText(string.format("%.2fs", cfg.interval)) end
    if optionsPanel.targetCountSlider then optionsPanel.targetCountSlider:SetValue(cfg.forceTargetCount or 0) end
    if optionsPanel.targetCountVal then
        optionsPanel.targetCountVal:SetText((cfg.forceTargetCount == 0) and L("OPT_AUTO", "Auto") or tostring(cfg.forceTargetCount))
    end
    if optionsPanel.hudSizeSlider then optionsPanel.hudSizeSlider:SetValue(cfg.hudSize or 54) end
    if optionsPanel.hudSizeVal then optionsPanel.hudSizeVal:SetText(tostring(cfg.hudSize or 54) .. "px") end
    if optionsPanel.hudQueueSlider then optionsPanel.hudQueueSlider:SetValue(cfg.hudQueueSize or 2) end
    if optionsPanel.hudQueueVal then optionsPanel.hudQueueVal:SetText(tostring(cfg.hudQueueSize or 2)) end
    if optionsPanel.hpThreshSlider then optionsPanel.hpThreshSlider:SetValue(cfg.hpThreshold or 35) end
    if optionsPanel.hpThreshVal then optionsPanel.hpThreshVal:SetText(tostring(cfg.hpThreshold or 35) .. "%") end
    if optionsPanel.manaThreshSlider then optionsPanel.manaThreshSlider:SetValue(cfg.manaThreshold or 25) end
    if optionsPanel.manaThreshVal then optionsPanel.manaThreshVal:SetText(tostring(cfg.manaThreshold or 25) .. "%") end

    updatingUI = false
    RefreshEmbeddedPreview()
end

local function CreateToggleBtn(parent, width, height, labelText, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, height)
    b:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
    b:SetBackdropColor(0.08, 0.10, 0.15, 0.92)
    b:SetBackdropBorderColor(0.28, 0.33, 0.42, 0.85)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1); hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(0.95, 0.78, 0.28, 0.16)
    local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER"); lbl:SetText(labelText)
    b.lbl = lbl
    b:SetScript("OnClick", onClick)
    return b
end

local function CreateCheckbox(parent, x, y, labelText, width, onToggle)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22); cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", cb, "RIGHT", 6, 0); lbl:SetText(labelText)
    local hit = CreateFrame("Button", nil, parent)
    hit:SetPoint("LEFT", cb, "RIGHT", 0, 0); hit:SetSize(width or 220, 22)
    hit:SetScript("OnClick", function() cb:Click() end)
    cb:SetScript("OnClick", function(self) onToggle(self:GetChecked() and true or false) end)
    return cb
end

local function CreateStyledSlider(parent, x, y, width, minV, maxV, stepV)
    local sl = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    sl:SetSize(width, 14); sl:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    sl:SetOrientation("HORIZONTAL"); sl:SetMinMaxValues(minV, maxV); sl:SetValueStep(stepV)
    if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
    sl:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
    sl:SetBackdropColor(0.07, 0.09, 0.14, 0.95)
    sl:SetBackdropBorderColor(0.32, 0.38, 0.48, 0.85)
    local thumb = sl:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(12, 18); thumb:SetColorTexture(0.95, 0.78, 0.28, 0.95)
    sl:SetThumbTexture(thumb)
    return sl
end

function RG:OpenOptionsPanel()
    local legacyOpen = rawget(_G, "InterfaceOptionsFrame_OpenToCategory")
    if _G.Settings and _G.Settings.OpenToCategory and blizzCategoryID then
        pcall(_G.Settings.OpenToCategory, blizzCategoryID)
    elseif type(legacyOpen) == "function" and optionsPanel then
        pcall(legacyOpen, optionsPanel)
        pcall(legacyOpen, optionsPanel)
    end
end

function RG:RegisterOptionsPanel()
    if optionsPanel then return end
    local panel = CreateFrame("Frame", "RotaGlowOptionsPanel")
    panel.name = "RotaGlow"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("|cffE5B842RotaGlow|r  |cff94A3B8v" .. RG.version .. "|r")

    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("|cffA0AEC0" .. L("ADDON_SUBTITLE", "Zero-library modular rotation helper & GPU-accelerated glow engine for WoW: Forever.") .. "|r")

    local statusText = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -4)
    panel.statusText = statusText

    -- Tab bar
    local tab1Btn = CreateToggleBtn(panel, 165, 24, L("TAB_VISUALS", "Visuals & Glow"), function() SelectTab(1) end)
    tab1Btn:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -74)
    local tab2Btn = CreateToggleBtn(panel, 190, 24, L("TAB_COMBAT", "Combat, HUD & Tools"), function() SelectTab(2) end)
    tab2Btn:SetPoint("LEFT", tab1Btn, "RIGHT", 8, 0)
    local specBtn = CreateToggleBtn(panel, 180, 24, "Spec: Auto", function()
        if RG.CycleSpecOverride then RG:CycleSpecOverride() end
    end)
    specBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 388, -74)
    panel.specBtn = specBtn
    panel.tabButtons = { tab1Btn, tab2Btn }

    local div = panel:CreateTexture(nil, "ARTWORK")
    div:SetHeight(1); div:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -101); div:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -101)
    div:SetColorTexture(0.90, 0.72, 0.26, 0.55)

    -- Tab 1: Visuals & Glow
    local tab1 = CreateFrame("Frame", nil, panel)
    tab1:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -106)
    tab1:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 48)

    -- Tab 2: Combat, HUD & Tools
    local tab2 = CreateFrame("Frame", nil, panel)
    tab2:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -106)
    tab2:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 48)
    tab2:Hide()
    panel.tabFrames = { tab1, tab2 }

    panel.checkboxes = {
        -- Tab 1 checkboxes (2 cols x 4 rows)
        enabled = CreateCheckbox(tab1, 14, -4, L("OPT_ENABLE", "Enable RotaGlow"), 185, function(v)
            local cfg = RG:EnsureDB(); cfg.enabled = v
            if v then
                if RG.StartRotationLoop then RG:StartRotationLoop() end
                if RG.UpdateMissingBuffGlows then RG:UpdateMissingBuffGlows(true) end
                if RG.UpdateMissingWeaponBuffGlows then RG:UpdateMissingWeaponBuffGlows(true) end
            else
                if RG.StopRotationLoop then RG:StopRotationLoop() end
                if RG.HideAllGlows then RG:HideAllGlows(true, false) end
            end
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            RG:RefreshOptionsPanel()
        end),
        disableBarGlow = CreateCheckbox(tab1, 286, -4, L("OPT_DISABLE_BAR_GLOW", "Disable Bar Glows (HUD Only)"), 225, function(v)
            RG:EnsureDB().disableBarGlow = v
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        rangeIndicator = CreateCheckbox(tab1, 14, -30, L("OPT_RANGE", "Out-of-Range Indicator"), 200, function(v)
            RG:EnsureDB().rangeIndicator = v
            if RG.UpdateOutOfRangeStates then RG:UpdateOutOfRangeStates() end
            RG:RefreshOptionsPanel()
        end),
        startAnim = CreateCheckbox(tab1, 286, -30, L("OPT_START_FLASH", "Play Start Flash (Circling)"), 215, function(v)
            RG:EnsureDB().startAnim = v
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            RG:RefreshOptionsPanel()
        end),
        shimmerOverlay = CreateCheckbox(tab1, 14, -56, L("OPT_SHIMMER", "Mix Shimmer Sweep Overlay"), 215, function(v)
            RG:EnsureDB().shimmerOverlay = v
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            RG:RefreshOptionsPanel()
        end),
        missingBuffs = CreateCheckbox(tab1, 286, -56, L("OPT_MISSING_BUFFS", "Missing Self-Buff Reminders"), 225, function(v)
            RG:EnsureDB().missingBuffs = v
            if RG.UpdateMissingBuffGlows then RG:UpdateMissingBuffGlows(true) end
            RG:RefreshOptionsPanel()
        end),
        weaponBuffs = CreateCheckbox(tab1, 14, -82, L("OPT_WEAPON_BUFFS", "Missing Weapon Buff Reminders"), 225, function(v)
            RG:EnsureDB().weaponBuffs = v
            if RG.UpdateMissingWeaponBuffGlows then RG:UpdateMissingWeaponBuffGlows(true) end
            RG:RefreshOptionsPanel()
        end),
        showSpellIdTooltip = CreateCheckbox(tab1, 286, -82, L("OPT_TOOLTIP_ID", "Spell & Item ID Tooltips"), 220, function(v)
            RG:EnsureDB().showSpellIdTooltip = v
            RG:RefreshOptionsPanel()
        end),

        -- Tab 2: Combat & Secondary Glows (2 cols x 6 compact rows)
        combatOnly = CreateCheckbox(tab2, 14, -22, L("OPT_COMBAT_ONLY", "Combat-Only Mode"), 195, function(v)
            RG:EnsureDB().combatOnly = v
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        enemyTargetOnly = CreateCheckbox(tab2, 286, -22, L("OPT_ENEMY_TARGET_ONLY", "Only Show With Enemy Target"), 225, function(v)
            RG:EnsureDB().enemyTargetOnly = v
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        cdOnlyMode = CreateCheckbox(tab2, 14, -44, L("OPT_CD_ONLY", "CD-Only Mode (Hide Main Rota)"), 225, function(v)
            RG:EnsureDB().cdOnlyMode = v
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            RG:RefreshOptionsPanel()
        end),
        bossOnlyCooldowns = CreateCheckbox(tab2, 286, -44, L("OPT_BOSS_CD", "Boss/Elite-Only Major CDs (60s+)"), 230, function(v)
            RG:EnsureDB().bossOnlyCooldowns = v
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        showCooldowns = CreateCheckbox(tab2, 14, -66, L("OPT_SHOW_COOLDOWNS", "Offensive Cooldown Glows"), 220, function(v)
            local cfg = RG:EnsureDB()
            cfg.showCooldowns = v
            cfg.showSecondary = (cfg.showCooldowns or cfg.showDefensives) and true or false
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        showDefensives = CreateCheckbox(tab2, 286, -66, L("OPT_SHOW_DEFENSIVES", "Defensive Glows"), 195, function(v)
            local cfg = RG:EnsureDB()
            cfg.showDefensives = v
            cfg.showSecondary = (cfg.showCooldowns or cfg.showDefensives) and true or false
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        showInterrupts = CreateCheckbox(tab2, 14, -88, L("OPT_SHOW_INTERRUPTS", "Auto-Interrupt Highlights"), 220, function(v)
            RG:EnsureDB().showInterrupts = v
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        showTrinkets = CreateCheckbox(tab2, 286, -88, L("OPT_SHOW_TRINKETS", "On-Use Trinkets (Slots 13/14)"), 225, function(v)
            RG:EnsureDB().showTrinkets = v
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        showConsumables = CreateCheckbox(tab2, 14, -110, L("OPT_SHOW_CONSUMABLES", "Combat Consumables (Potions)"), 225, function(v)
            RG:EnsureDB().showConsumables = v
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        smartImmuneSkip = CreateCheckbox(tab2, 286, -110, L("OPT_IMMUNE_SKIP", "Smart Immune Skip"), 220, function(v)
            RG:EnsureDB().smartImmuneSkip = v
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        showDispels = CreateCheckbox(tab2, 14, -132, L("OPT_SHOW_DISPELS", "Auto-Dispel / Purge Highlights"), 225, function(v)
            RG:EnsureDB().showDispels = v
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        versionCheck = CreateCheckbox(tab2, 286, -132, L("OPT_VERSION_CHECK", "Version Update Alerts"), 220, function(v)
            RG:EnsureDB().versionCheck = v
            RG:RefreshOptionsPanel()
        end),

        -- Tab 2: Target Override & Thresholds
        forceSingleTarget = CreateCheckbox(tab2, 14, -186, L("OPT_FORCE_ST", "Force Single-Target (No AoE)"), 225, function(v)
            local cfg = RG:EnsureDB()
            cfg.forceSingleTarget = v
            if v and cfg.forceTargetCount > 0 then cfg.forceTargetCount = 0 end
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            RG:RefreshOptionsPanel()
        end),

        -- Tab 2: Floating Spell HUD & Minimap
        hudEnabled = CreateCheckbox(tab2, 14, -296, L("OPT_HUD_ENABLE", "Enable Floating Spell HUD"), 220, function(v)
            RG:EnsureDB().hudEnabled = v
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        hudLocked = CreateCheckbox(tab2, 286, -296, L("OPT_HUD_LOCK", "Lock HUD Position (Click-Through)"), 230, function(v)
            RG:EnsureDB().hudLocked = v
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            RG:RefreshOptionsPanel()
        end),
        hudShowSecondary = CreateCheckbox(tab2, 14, -318, L("OPT_HUD_SHOW_SEC", "Show Side Secondary Icons"), 225, function(v)
            RG:EnsureDB().hudShowSecondary = v
            if RG.RefreshHudLayout then RG:RefreshHudLayout() end
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        minimapShown = CreateCheckbox(tab2, 286, -318, L("OPT_MINIMAP_SHOW", "Show Minimap Button"), 220, function(v)
            RG:EnsureDB().minimapShown = v
            if RG.RefreshMinimapButton then RG:RefreshMinimapButton() end
            RG:RefreshOptionsPanel()
        end),
    }

    -- Tab 1: Glow Style (5x2 grid)
    local styleLbl = tab1:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    styleLbl:SetPoint("TOPLEFT", tab1, "TOPLEFT", 16, -118); styleLbl:SetText("|cffE5B842" .. L("OPT_GLOW_STYLE", "Glow Style") .. "|r")

    local styleLabels = {
        circling = "Circling", clean = "Clean", breathing = "Breathing", classic = "Classic", brackets = "Brackets",
        pixel = "Pixel", ring = "Ring", solid = "Solid", starburst = "Starburst", shimmer = "Shimmer",
    }
    panel.styleButtons = {}
    for i, id in ipairs(RG.STYLE_LIST) do
        local col = (i - 1) % 5
        local row = math.floor((i - 1) / 5)
        local b = CreateToggleBtn(tab1, 104, 24, styleLabels[id] or id, function()
            RG:EnsureDB().style = id
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            RG:RefreshOptionsPanel()
        end)
        b:SetPoint("TOPLEFT", tab1, "TOPLEFT", 16 + col * 112, -138 - row * 30)
        panel.styleButtons[id] = b
    end

    -- Tab 1: Color Mode + 4x2 Smart Color swatches (8 colors)
    local colorLbl = tab1:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    colorLbl:SetPoint("TOPLEFT", tab1, "TOPLEFT", 16, -208); colorLbl:SetText("|cffE5B842" .. L("OPT_COLOR_MODE", "Color Mode") .. "|r")

    panel.colorButtons = {}
    local colorDefs = {
        { id = "smart", label = L("OPT_COLOR_SMART", "Smart (Custom Palette)") },
        { id = "class", label = L("OPT_COLOR_CLASS", "Class Color") },
    }
    for i, def in ipairs(colorDefs) do
        local b = CreateToggleBtn(tab1, 180, 26, def.label, function()
            RG:EnsureDB().colorMode = def.id
            previewOverrideKey = nil
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            RG:RefreshOptionsPanel()
        end)
        b:SetPoint("TOPLEFT", tab1, "TOPLEFT", 16 + (i - 1) * 190, -228)
        panel.colorButtons[def.id] = b
    end

    local resetColorsBtn = CreateToggleBtn(tab1, 130, 26, L("OPT_RESET_COLORS", "Reset Colors"), function()
        RG:ResetSmartColors(); previewOverrideKey = nil
        if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
        RG:RefreshOptionsPanel()
        RG.Print("Smart colors reset to defaults.")
    end)
    resetColorsBtn:SetPoint("TOPLEFT", tab1, "TOPLEFT", 396, -228)

    panel.colorSwatches = {}
    for i, def in ipairs(SMART_COLOR_DEFS) do
        local col = (i - 1) % 4
        local row = math.floor((i - 1) / 4)
        local sb = CreateFrame("Button", nil, tab1, "BackdropTemplate")
        sb:SetSize(134, 22); sb:SetPoint("TOPLEFT", tab1, "TOPLEFT", 16 + col * 140, -262 - row * 28)
        sb:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
        sb:SetBackdropColor(0.08, 0.10, 0.15, 0.92); sb:SetBackdropBorderColor(0.28, 0.33, 0.42, 0.85)
        local hl = sb:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", 1, -1); hl:SetPoint("BOTTOMRIGHT", -1, 1)
        hl:SetColorTexture(0.95, 0.78, 0.28, 0.14)
        local border = sb:CreateTexture(nil, "ARTWORK")
        border:SetSize(16, 16); border:SetPoint("LEFT", sb, "LEFT", 4, 0); border:SetColorTexture(0, 0, 0, 0.95)
        local sw = sb:CreateTexture(nil, "OVERLAY")
        sw:SetSize(14, 14); sw:SetPoint("CENTER", border, "CENTER", 0, 0); sw:SetColorTexture(RG:GetSmartColor(def.key))
        sb.swatch = sw
        local slbl = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        slbl:SetPoint("LEFT", border, "RIGHT", 6, 0); slbl:SetText(def.label)
        local key = def.key
        sb:SetScript("OnClick", function() OpenSmartColorPicker(key) end)
        panel.colorSwatches[key] = sb
    end

    -- Tab 1: Glow Scale slider
    local scaleLbl = tab1:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    scaleLbl:SetPoint("TOPLEFT", tab1, "TOPLEFT", 16, -328); scaleLbl:SetText("|cffE5B842" .. L("OPT_GLOW_SCALE", "Glow Scale") .. "|r")
    local slScale = CreateStyledSlider(tab1, 16, -350, 175, 0.80, 2.00, 0.05)
    local scaleVal = tab1:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    scaleVal:SetPoint("LEFT", slScale, "RIGHT", 10, 0)
    slScale:SetScript("OnValueChanged", function(_, value)
        local v = math.max(0.80, math.min(2.00, math.floor(value * 20 + 0.5) / 20))
        scaleVal:SetText(string.format("%.2fx", v))
        if updatingUI then return end
        RG:EnsureDB().scale = v
        if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
        RefreshEmbeddedPreview()
    end)
    panel.scaleSlider = slScale; panel.scaleVal = scaleVal

    -- Tab 1: Update Interval slider
    local intLbl = tab1:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    intLbl:SetPoint("TOPLEFT", tab1, "TOPLEFT", 250, -328); intLbl:SetText("|cffE5B842" .. L("OPT_UPDATE_INTERVAL", "Update Interval") .. "|r")
    local slInt = CreateStyledSlider(tab1, 250, -350, 150, 0.05, 0.50, 0.05)
    local intVal = tab1:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    intVal:SetPoint("LEFT", slInt, "RIGHT", 10, 0)
    slInt:SetScript("OnValueChanged", function(_, value)
        local v = math.max(0.05, math.min(0.50, math.floor(value * 20 + 0.5) / 20))
        intVal:SetText(string.format("%.2fs", v))
        if updatingUI then return end
        RG:EnsureDB().interval = v
        if RG.RestartRotationLoop then RG:RestartRotationLoop() end
    end)
    panel.intervalSlider = slInt; panel.intervalVal = intVal

    -- Tab 1: Embedded Live Preview box
    local pBtn = CreateFrame("Button", nil, tab1, "BackdropTemplate")
    pBtn:SetSize(44, 44); pBtn:SetPoint("TOPLEFT", tab1, "TOPLEFT", 480, -324)
    pBtn:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
    pBtn:SetBackdropColor(0.05, 0.06, 0.09, 1); pBtn:SetBackdropBorderColor(0.32, 0.38, 0.48, 0.9)
    local pIcon = pBtn:CreateTexture(nil, "ARTWORK")
    pIcon:SetPoint("TOPLEFT", pBtn, "TOPLEFT", 2, -2); pIcon:SetPoint("BOTTOMRIGHT", pBtn, "BOTTOMRIGHT", -2, 2)
    pIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    pIcon:SetTexture((GetActionTexture and GetActionTexture(1)) or "Interface\\Icons\\Spell_Shadow_ShadowBolt")
    pBtn.iconTex = pIcon
    pBtn:SetScript("OnClick", function()
        previewOverrideKey = nil
        if RG:EnsureDB().colorMode == "smart" then
            previewCycleIndex = (previewCycleIndex % #SMART_COLOR_DEFS) + 1
        end
        RG:HideGlow(pBtn, "_rg_panel_preview")
        RefreshEmbeddedPreview()
    end)
    panel.previewBtn = pBtn

    local pHint = tab1:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    pHint:SetPoint("TOP", pBtn, "BOTTOM", 0, -6); pHint:SetJustifyH("CENTER"); pHint:SetText(L("OPT_LIVE_PREVIEW", "Live Preview"))
    panel.previewHint = pHint

    -- Tab 2: Section headers & dividers
    local secHdr = tab2:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    secHdr:SetPoint("TOPLEFT", tab2, "TOPLEFT", 16, -4); secHdr:SetText("|cffE5B842" .. L("OPT_SEC_COMBAT", "Combat & Secondary Glows") .. "|r")

    local d2a = tab2:CreateTexture(nil, "ARTWORK")
    d2a:SetHeight(1); d2a:SetPoint("TOPLEFT", tab2, "TOPLEFT", 16, -158); d2a:SetPoint("TOPRIGHT", tab2, "TOPRIGHT", -16, -158)
    d2a:SetColorTexture(0.28, 0.33, 0.42, 0.65)

    local tgtHdr = tab2:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    tgtHdr:SetPoint("TOPLEFT", tab2, "TOPLEFT", 16, -168); tgtHdr:SetText("|cffE5B842" .. L("OPT_SEC_TARGET_THRESH", "Target Override & Thresholds") .. "|r")

    local tcLbl = tab2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    tcLbl:SetPoint("TOPLEFT", tab2, "TOPLEFT", 288, -184); tcLbl:SetText(L("OPT_FORCE_TARGETS", "Force Target Count (0 = Auto)"))
    local slTc = CreateStyledSlider(tab2, 288, -200, 175, 0, 10, 1)
    local tcVal = tab2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    tcVal:SetPoint("LEFT", slTc, "RIGHT", 10, 0)
    slTc:SetScript("OnValueChanged", function(_, value)
        local v = math.max(0, math.min(10, math.floor(value + 0.5)))
        tcVal:SetText((v == 0) and L("OPT_AUTO", "Auto") or tostring(v))
        if updatingUI then return end
        local cfg = RG:EnsureDB()
        cfg.forceTargetCount = v
        if v > 0 and cfg.forceSingleTarget then
            cfg.forceSingleTarget = false
            if panel.checkboxes.forceSingleTarget then
                panel.checkboxes.forceSingleTarget:SetChecked(false)
            end
        end
        if RG.EvaluateRotation then RG:EvaluateRotation() end
        if RG.RefreshHudLayout then RG:RefreshHudLayout() end
    end)
    panel.targetCountSlider = slTc; panel.targetCountVal = tcVal

    local hpLbl = tab2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hpLbl:SetPoint("TOPLEFT", tab2, "TOPLEFT", 16, -214); hpLbl:SetText(L("OPT_HP_THRESHOLD", "Heal / Pot HP% Threshold"))
    local slHp = CreateStyledSlider(tab2, 16, -230, 175, 10, 80, 5)
    local hpVal = tab2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hpVal:SetPoint("LEFT", slHp, "RIGHT", 10, 0)
    slHp:SetScript("OnValueChanged", function(_, value)
        local v = math.max(10, math.min(80, math.floor(value / 5 + 0.5) * 5))
        hpVal:SetText(tostring(v) .. "%")
        if updatingUI then return end
        RG:EnsureDB().hpThreshold = v
        if RG.EvaluateRotation then RG:EvaluateRotation() end
    end)
    panel.hpThreshSlider = slHp; panel.hpThreshVal = hpVal

    local mnLbl = tab2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    mnLbl:SetPoint("TOPLEFT", tab2, "TOPLEFT", 288, -214); mnLbl:SetText(L("OPT_MANA_THRESHOLD", "Mana / Tap% Threshold"))
    local slMn = CreateStyledSlider(tab2, 288, -230, 175, 10, 80, 5)
    local mnVal = tab2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    mnVal:SetPoint("LEFT", slMn, "RIGHT", 10, 0)
    slMn:SetScript("OnValueChanged", function(_, value)
        local v = math.max(10, math.min(80, math.floor(value / 5 + 0.5) * 5))
        mnVal:SetText(tostring(v) .. "%")
        if updatingUI then return end
        RG:EnsureDB().manaThreshold = v
        if RG.EvaluateRotation then RG:EvaluateRotation() end
    end)
    panel.manaThreshSlider = slMn; panel.manaThreshVal = mnVal

    local kbHint = tab2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    kbHint:SetPoint("TOPLEFT", tab2, "TOPLEFT", 16, -248)
    kbHint:SetText("|cff94A3B8" .. L("OPT_KEYBIND_TIP", "Tip: Bind quick toggles in ESC -> Key Bindings -> RotaGlow (ST / Mode / Pause / CD-Only).") .. "|r")

    local d2b = tab2:CreateTexture(nil, "ARTWORK")
    d2b:SetHeight(1); d2b:SetPoint("TOPLEFT", tab2, "TOPLEFT", 16, -266); d2b:SetPoint("TOPRIGHT", tab2, "TOPRIGHT", -16, -266)
    d2b:SetColorTexture(0.28, 0.33, 0.42, 0.65)

    local hudHdr = tab2:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    hudHdr:SetPoint("TOPLEFT", tab2, "TOPLEFT", 16, -276); hudHdr:SetText("|cffE5B842" .. L("OPT_SEC_HUD", "Floating Spell HUD & Minimap") .. "|r")

    local resetHudBtn = CreateFrame("Button", nil, tab2, "UIPanelButtonTemplate")
    resetHudBtn:SetSize(165, 20); resetHudBtn:SetPoint("TOPLEFT", tab2, "TOPLEFT", 395, -274)
    resetHudBtn:SetText(L("OPT_HUD_RESET", "Reset HUD Position"))
    resetHudBtn:SetScript("OnClick", function()
        if RG.ResetHudPosition then RG:ResetHudPosition() end
        RG.Print("Floating Spell HUD position reset.")
    end)

    local hqLbl = tab2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hqLbl:SetPoint("TOPLEFT", tab2, "TOPLEFT", 16, -346); hqLbl:SetText(L("OPT_HUD_QUEUE", "HUD Queue Size (1–5 icons)"))
    local slHq = CreateStyledSlider(tab2, 16, -362, 175, 1, 5, 1)
    local hqVal = tab2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hqVal:SetPoint("LEFT", slHq, "RIGHT", 10, 0)
    slHq:SetScript("OnValueChanged", function(_, value)
        local v = math.max(1, math.min(5, math.floor(value + 0.5)))
        hqVal:SetText(tostring(v))
        if updatingUI then return end
        local cfg = RG:EnsureDB()
        cfg.hudQueueSize = v
        cfg.hudShowNext = (v >= 2)
        if RG.RefreshHudLayout then RG:RefreshHudLayout() end
        if RG.EvaluateRotation then RG:EvaluateRotation() end
    end)
    panel.hudQueueSlider = slHq; panel.hudQueueVal = hqVal

    local hsLbl = tab2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hsLbl:SetPoint("TOPLEFT", tab2, "TOPLEFT", 288, -346); hsLbl:SetText(L("OPT_HUD_SIZE", "HUD Icon Size (px)"))
    local slHs = CreateStyledSlider(tab2, 288, -362, 175, 32, 96, 2)
    local hsVal = tab2:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hsVal:SetPoint("LEFT", slHs, "RIGHT", 10, 0)
    slHs:SetScript("OnValueChanged", function(_, value)
        local v = math.max(32, math.min(96, math.floor(value + 0.5)))
        hsVal:SetText(tostring(v) .. "px")
        if updatingUI then return end
        RG:EnsureDB().hudSize = v
        if RG.RefreshHudLayout then RG:RefreshHudLayout() end
    end)
    panel.hudSizeSlider = slHs; panel.hudSizeVal = hsVal

    -- Always-visible bottom action buttons
    local resetBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    resetBtn:SetSize(155, 24); resetBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -514)
    resetBtn:SetText(L("OPT_RESET_DEFAULTS", "Reset to Defaults"))
    resetBtn:SetScript("OnClick", function()
        local cfg = RG:EnsureDB()
        for k, v in pairs(RG.DEFAULTS) do cfg[k] = v end
        cfg.specOverrideByClass = {}
        if RG.InvalidateSpecCache then RG:InvalidateSpecCache() end
        RG:ResetSmartColors(); previewOverrideKey = nil
        if RG.ResetHudPosition then RG:ResetHudPosition() end
        if RG.RefreshMinimapButton then RG:RefreshMinimapButton() end
        if RG.RestartRotationLoop then RG:RestartRotationLoop() end
        if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
        if RG.EvaluateRotation then RG:EvaluateRotation() end
        RG:RefreshOptionsPanel()
        RG.Print("Settings reset to defaults.")
    end)

    local previewBarsBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    previewBarsBtn:SetSize(155, 24); previewBarsBtn:SetPoint("LEFT", resetBtn, "RIGHT", 10, 0)
    previewBarsBtn:SetText(L("OPT_PREVIEW_BARS", "Preview on Bars (5s)"))
    previewBarsBtn:SetScript("OnClick", function() RG:TriggerBarPreview() end)

    local customBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    customBtn:SetSize(185, 24); customBtn:SetPoint("LEFT", previewBarsBtn, "RIGHT", 10, 0)
    customBtn:SetText(L("OPT_CUSTOM_EDITOR", "Custom Rotation Editor..."))
    customBtn:SetScript("OnClick", function()
        if RG.OpenCustomEditor then RG:OpenCustomEditor() end
    end)

    panel:SetScript("OnShow", function()
        SelectTab(activeTab)
        RG:RefreshOptionsPanel()
    end)
    panel:SetScript("OnHide", function()
        previewOverrideKey = nil
        if panel.previewBtn then RG:HideGlow(panel.previewBtn, "_rg_panel_preview") end
    end)
    optionsPanel = panel
    SelectTab(1)

    if _G.Settings and _G.Settings.RegisterCanvasLayoutCategory and _G.Settings.RegisterAddOnCategory then
        local category = _G.Settings.RegisterCanvasLayoutCategory(panel, "RotaGlow")
        category.ID = "RotaGlow"
        _G.Settings.RegisterAddOnCategory(category)
        blizzCategoryID = category:GetID()
    else
        local legacyAdd = rawget(_G, "InterfaceOptions_AddCategory")
        if type(legacyAdd) == "function" then
            legacyAdd(panel)
        end
    end
end
