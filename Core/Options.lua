-- RotaGlow - Core\Options.lua
-- Native Blizzard Options panel (ESC -> Options -> AddOns -> RotaGlow)
-- Pure Lua 5.1 - Zero external libraries

local _, RG = ...

local WHITE_TEX = "Interface\\Buttons\\WHITE8x8"
local optionsPanel = nil
local blizzCategoryID = nil
local updatingUI = false

local SMART_COLOR_DEFS = {
    { key = "default",  label = "Rotation" },
    { key = "proc",     label = "Proc" },
    { key = "cooldown", label = "Cooldown" },
    { key = "debuff",   label = "Debuff / DoT" },
    { key = "buff",     label = "Buff" },
    { key = "weapon",   label = "Weapon" },
    { key = "oor",      label = "Out of Range" },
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
    if not optionsPanel:IsShown() then
        RG:HideGlow(btn, "_rg_panel_preview")
        return
    end
    local cfg = RG:EnsureDB()
    if btn.iconTex then
        local actTex = (GetActionTexture and GetActionTexture(1)) or nil
        btn.iconTex:SetTexture(actTex or "Interface\\Icons\\Spell_Shadow_ShadowBolt")
    end
    local col, capText, previewKey
    if previewOverrideKey and RG.DEFAULT_SMART_COLORS[previewOverrideKey] then
        previewKey = previewOverrideKey
        local r, g, b = RG:GetSmartColor(previewOverrideKey)
        local lbl = previewOverrideKey
        for i = 1, #SMART_COLOR_DEFS do
            if SMART_COLOR_DEFS[i].key == previewOverrideKey then lbl = SMART_COLOR_DEFS[i].label; break end
        end
        col = { r, g, b, 0.95 }
        capText = "Live Preview\n|cff94A3B8(" .. lbl .. " - click)|r"
    elseif cfg.colorMode == "smart" then
        local p = SMART_COLOR_DEFS[previewCycleIndex] or SMART_COLOR_DEFS[1]
        previewKey = p.key
        local r, g, b = RG:GetSmartColor(p.key)
        col = { r, g, b, 0.95 }
        capText = "Live Preview\n|cff94A3B8(" .. p.label .. " - click)|r"
    else
        local r, g, b = RG.GetPlayerClassRGB()
        col = { r, g, b, 0.95 }
        capText = "Live Preview\n|cff94A3B8(Class Color)|r"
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
        ColorPickerFrame:SetColorRGB(prevR, prevG, prevB)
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
    cb:SetSize(26, 26); cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    lbl:SetPoint("LEFT", cb, "RIGHT", 6, 0); lbl:SetText(labelText)
    local hit = CreateFrame("Button", nil, parent)
    hit:SetPoint("LEFT", cb, "RIGHT", 0, 0); hit:SetSize(width or 210, 26)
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
    if _G.Settings and _G.Settings.OpenToCategory and blizzCategoryID then
        pcall(_G.Settings.OpenToCategory, blizzCategoryID)
    elseif _G.InterfaceOptionsFrame_OpenToCategory and optionsPanel then
        pcall(_G.InterfaceOptionsFrame_OpenToCategory, optionsPanel)
        pcall(_G.InterfaceOptionsFrame_OpenToCategory, optionsPanel)
    end
end

function RG:RegisterOptionsPanel()
    if optionsPanel then return end
    local panel = CreateFrame("Frame", "RotaGlowOptionsPanel")
    panel.name = "RotaGlow"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("|cffE5B842RotaGlow|r  |cff94A3B8v" .. RG.version .. "|r")

    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    sub:SetText("|cffA0AEC0Zero-library modular rotation helper & GPU-accelerated glow engine for WoW: Forever.|r")

    local statusText = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -6)
    panel.statusText = statusText

    local div = panel:CreateTexture(nil, "ARTWORK")
    div:SetHeight(1); div:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -78); div:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -78)
    div:SetColorTexture(0.90, 0.72, 0.26, 0.55)

    panel.checkboxes = {
        enabled = CreateCheckbox(panel, 14, -92, "Enable RotaGlow", 180, function(v)
            local cfg = RG:EnsureDB(); cfg.enabled = v
            if v then if RG.StartRotationLoop then RG:StartRotationLoop() end; if RG.UpdateMissingBuffGlows then RG:UpdateMissingBuffGlows(true) end; if RG.UpdateMissingWeaponBuffGlows then RG:UpdateMissingWeaponBuffGlows(true) end
            else if RG.StopRotationLoop then RG:StopRotationLoop() end; if RG.HideAllGlows then RG:HideAllGlows(true, false) end end
            RG:RefreshOptionsPanel()
        end),
        rangeIndicator = CreateCheckbox(panel, 280, -92, "Out-of-Range Indicator", 200, function(v)
            RG:EnsureDB().rangeIndicator = v
            if RG.UpdateOutOfRangeStates then RG:UpdateOutOfRangeStates() end
            RG:RefreshOptionsPanel()
        end),
        startAnim = CreateCheckbox(panel, 14, -120, "Play Start Flash (Circling)", 200, function(v)
            RG:EnsureDB().startAnim = v
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            RG:RefreshOptionsPanel()
        end),
        shimmerOverlay = CreateCheckbox(panel, 280, -120, "Mix Shimmer Sweep Overlay", 210, function(v)
            RG:EnsureDB().shimmerOverlay = v
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            RG:RefreshOptionsPanel()
        end),
        enemyTargetOnly = CreateCheckbox(panel, 14, -148, "Only Show With Enemy Target", 210, function(v)
            RG:EnsureDB().enemyTargetOnly = v
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
        missingBuffs = CreateCheckbox(panel, 280, -148, "Missing Self-Buff Reminders", 210, function(v)
            RG:EnsureDB().missingBuffs = v
            if RG.UpdateMissingBuffGlows then RG:UpdateMissingBuffGlows(true) end
            RG:RefreshOptionsPanel()
        end),
        weaponBuffs = CreateCheckbox(panel, 14, -176, "Missing Weapon Buff Reminders", 220, function(v)
            RG:EnsureDB().weaponBuffs = v
            if RG.UpdateMissingWeaponBuffGlows then RG:UpdateMissingWeaponBuffGlows(true) end
            RG:RefreshOptionsPanel()
        end),
        showSecondary = CreateCheckbox(panel, 280, -176, "Cooldown & Defensive Glows", 220, function(v)
            RG:EnsureDB().showSecondary = v
            if not v and RG.ClearSecondaryGlows then RG:ClearSecondaryGlows() end
            if RG.EvaluateRotation then RG:EvaluateRotation() end
            RG:RefreshOptionsPanel()
        end),
    }

    local styleLbl = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    styleLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -218); styleLbl:SetText("|cffE5B842Glow Style|r")

    local styleLabels = {
        circling = "Circling", clean = "Clean", breathing = "Breathing", classic = "Classic", brackets = "Brackets",
        pixel = "Pixel", ring = "Ring", solid = "Solid", starburst = "Starburst", shimmer = "Shimmer",
    }
    panel.styleButtons = {}
    for i, id in ipairs(RG.STYLE_LIST) do
        local col = (i - 1) % 5
        local row = math.floor((i - 1) / 5)
        local b = CreateToggleBtn(panel, 104, 24, styleLabels[id] or id, function()
            RG:EnsureDB().style = id
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            RG:RefreshOptionsPanel()
        end)
        b:SetPoint("TOPLEFT", panel, "TOPLEFT", 16 + col * 112, -242 - row * 30)
        panel.styleButtons[id] = b
    end

    local colorLbl = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    colorLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -318); colorLbl:SetText("|cffE5B842Color Mode|r")

    panel.colorButtons = {}
    local colorDefs = { { id = "smart", label = "Smart (Custom Palette)" }, { id = "class", label = "Class Color" } }
    for i, def in ipairs(colorDefs) do
        local b = CreateToggleBtn(panel, 180, 26, def.label, function()
            RG:EnsureDB().colorMode = def.id
            previewOverrideKey = nil
            if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
            RG:RefreshOptionsPanel()
        end)
        b:SetPoint("TOPLEFT", panel, "TOPLEFT", 16 + (i - 1) * 190, -342)
        panel.colorButtons[def.id] = b
    end

    local resetColorsBtn = CreateToggleBtn(panel, 120, 26, "Reset Colors", function()
        RG:ResetSmartColors(); previewOverrideKey = nil
        if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
        RG:RefreshOptionsPanel()
        RG.Print("Smart colors reset to defaults.")
    end)
    resetColorsBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 396, -342)

    panel.colorSwatches = {}
    for i, def in ipairs(SMART_COLOR_DEFS) do
        local col = (i - 1) % 4
        local row = math.floor((i - 1) / 4)
        local sb = CreateFrame("Button", nil, panel, "BackdropTemplate")
        sb:SetSize(134, 22); sb:SetPoint("TOPLEFT", panel, "TOPLEFT", 16 + col * 140, -376 - row * 28)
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

    -- Glow Scale slider
    local scaleLbl = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    scaleLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -440); scaleLbl:SetText("|cffE5B842Glow Scale|r")
    local slScale = CreateStyledSlider(panel, 16, -462, 175, 0.80, 2.00, 0.05)
    local scaleVal = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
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

    -- Update Interval slider
    local intLbl = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    intLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 250, -440); intLbl:SetText("|cffE5B842Update Interval|r")
    local slInt = CreateStyledSlider(panel, 250, -462, 150, 0.05, 0.50, 0.05)
    local intVal = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    intVal:SetPoint("LEFT", slInt, "RIGHT", 10, 0)
    slInt:SetScript("OnValueChanged", function(_, value)
        local v = math.max(0.05, math.min(0.50, math.floor(value * 20 + 0.5) / 20))
        intVal:SetText(string.format("%.2fs", v))
        if updatingUI then return end
        RG:EnsureDB().interval = v
        if RG.RestartRotationLoop then RG:RestartRotationLoop() end
    end)
    panel.intervalSlider = slInt; panel.intervalVal = intVal

    -- Embedded Live Preview box
    local pBtn = CreateFrame("Button", nil, panel, "BackdropTemplate")
    pBtn:SetSize(44, 44); pBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 460, -438)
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

    local pHint = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    pHint:SetPoint("TOP", pBtn, "BOTTOM", 0, -6); pHint:SetJustifyH("CENTER"); pHint:SetText("Live Preview")
    panel.previewHint = pHint

    -- Bottom action buttons
    local resetBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    resetBtn:SetSize(150, 24); resetBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -514)
    resetBtn:SetText("Reset to Defaults")
    resetBtn:SetScript("OnClick", function()
        local cfg = RG:EnsureDB()
        for k, v in pairs(RG.DEFAULTS) do cfg[k] = v end
        RG:ResetSmartColors(); previewOverrideKey = nil
        if RG.RestartRotationLoop then RG:RestartRotationLoop() end
        if RG.RefreshActiveGlows then RG:RefreshActiveGlows() end
        RG:RefreshOptionsPanel()
        RG.Print("Settings reset to defaults.")
    end)

    local previewBarsBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    previewBarsBtn:SetSize(150, 24); previewBarsBtn:SetPoint("LEFT", resetBtn, "RIGHT", 10, 0)
    previewBarsBtn:SetText("Preview on Bars (5s)")
    previewBarsBtn:SetScript("OnClick", function() RG:TriggerBarPreview() end)

    local customBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    customBtn:SetSize(180, 24); customBtn:SetPoint("LEFT", previewBarsBtn, "RIGHT", 10, 0)
    customBtn:SetText("Custom Rotation Editor...")
    customBtn:SetScript("OnClick", function()
        if RG.OpenCustomEditor then RG:OpenCustomEditor() end
    end)

    panel:SetScript("OnShow", function() RG:RefreshOptionsPanel() end)
    panel:SetScript("OnHide", function()
        previewOverrideKey = nil
        if panel.previewBtn then RG:HideGlow(panel.previewBtn, "_rg_panel_preview") end
    end)
    optionsPanel = panel

    if _G.Settings and _G.Settings.RegisterCanvasLayoutCategory and _G.Settings.RegisterAddOnCategory then
        local category = _G.Settings.RegisterCanvasLayoutCategory(panel, "RotaGlow")
        category.ID = "RotaGlow"
        _G.Settings.RegisterAddOnCategory(category)
        blizzCategoryID = category:GetID()
    elseif _G.InterfaceOptions_AddCategory then
        _G.InterfaceOptions_AddCategory(panel)
    end
end
