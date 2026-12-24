-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow - Core\GlowEngine.lua
-- GPU-accelerated glow renderer (10 styles + Shimmer mix), Smart/OOR colors,
-- Missing Self-Buff & Weapon Buff reminders, and public _G.RotaGlowAPI
-- Pure Lua 5.1 / WoW: Forever (16001) - Zero external libraries

local _, RG = ...

local IsSecretValue      = RG.IsSecretValue
local WipeTable          = RG.WipeTable
local GetSpellNameSafe   = RG.GetSpellNameSafe
local NormalizeSpellName = RG.NormalizeSpellName
local GetPlayerClassFile = RG.GetPlayerClassFile
local GetPlayerClassRGB  = RG.GetPlayerClassRGB

local GLOW_ALPHA         = 0.95
local LOOP_ATLAS         = "UI-HUD-ActionBar-Proc-Loop-Flipbook"
local CLEAN_ATLAS        = "rotationhelper_ants_flipbook"
local BREATHING_TEX      = "Interface\\TargetingFrame\\UI-TargetingFrame-Stealable"
local BORDER_TRIM        = 1 / 32
local BORDER_SCALE       = 24 / 21
local BORDER_OFFSET_X    = -1
local BORDER_OFFSET_Y    = 1
local CLASSIC_BORDER_TEX = "Interface\\SpellActivationOverlay\\IconAlert"
local CLASSIC_COORDS     = { 0.0078125, 0.5078125, 0.27734375, 0.52734375 }
local CLASSIC_ANTS_TEX   = "Interface\\SpellActivationOverlay\\IconAlertAnts"
local CLASSIC_ANTS_SHEET = 256
local CLASSIC_ANTS_CELL  = 48
local CLASSIC_ANTS_CNT   = 22
local CLASSIC_ANTS_STEP  = 0.017
local CLASSIC_ANTS_SCALE = 0.85
local CLASSIC_BASE_SCALE = 1.4
local RING_ATLAS         = "gamepad-actionbar-circleslot-border-hover"
local HALO_ATLAS         = "gamepad-hud-actionbar-casting-complete-glow"
local STAR_TEX           = "Interface\\Cooldown\\star4"
local WHITE_TEX          = "Interface\\Buttons\\WHITE8x8"
local RING_BASE_SCALE    = 1.2
local HALO_REL_SCALE     = 1.35
local WEAPON_REMAIN_WARN_SEC = 30

local BUFF_OVERLAY_ID        = "_rg_missing_buff"
local WEAPON_BUFF_OVERLAY_ID = "_rg_missing_weapon_buff"
local ROTATION_ID            = "next"

local legacyIsSpellOverlayed     = rawget(_G, "IsSpellOverlayed")
local legacyGetBaseCd            = rawget(_G, "GetSpellBaseCooldown")
local legacyIsHarmful            = rawget(_G, "IsHarmfulSpell")
local legacyIsHelpful            = rawget(_G, "IsHelpfulSpell")
local legacyIsActionInRange      = rawget(_G, "IsActionInRange")
local legacyIsSpellInRange       = rawget(_G, "IsSpellInRange")
local legacyGetWeaponEnchantInfo = rawget(_G, "GetWeaponEnchantInfo")

local allOverlays     = {}
local activeMap       = {} -- [overlay] = reusable metadata table
local texAlphaMult    = setmetatable({}, { __mode = "k" }) -- avoid injecting custom fields onto Blizzard Textures
local lastNextButton  = nil
local lastNextTime    = 0

local activeRotationButtons  = {} -- [button] = spellId
local activeSecondaryButtons = {} -- [button] = id
local activeBuffButtons      = {} -- [button] = sid
local activeWeaponButtons    = {} -- [button] = sid or true

local function PlayLayerAnims(layer)
    if not layer then return end
    if layer.groups then
        for i = 1, #layer.groups do
            local grp = layer.groups[i]
            if grp and not grp:IsPlaying() then grp:Play() end
        end
    elseif layer.group and not layer.group:IsPlaying() then
        layer.group:Play()
    end
end

local function IsLayerAnimPlaying(layer)
    if not layer then return false end
    if layer.groups then
        for i = 1, #layer.groups do
            local grp = layer.groups[i]
            if grp and grp:IsPlaying() then return true end
        end
        return false
    end
    return (layer.group and layer.group:IsPlaying()) and true or false
end

local function PauseAnimGroup(grp)
    if not grp then return end
    if grp.IsPlaying and grp:IsPlaying() then
        if grp.Pause then grp:Pause() else grp:Stop() end
    end
end

local function IsSpellProcced(spellId)
    if type(spellId) ~= "number" then return false end
    if C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed then
        local ok, res = pcall(C_SpellActivationOverlay.IsSpellOverlayed, spellId)
        if ok and res == true then return true end
    end
    if type(legacyIsSpellOverlayed) == "function" then
        local ok, res = pcall(legacyIsSpellOverlayed, spellId)
        if ok and res == true then return true end
    end
    return false
end

local function GetBaseCooldownMs(spellId)
    if type(spellId) ~= "number" then return 0 end
    if C_Spell and C_Spell.GetSpellBaseCooldown then
        local ok, ms = pcall(C_Spell.GetSpellBaseCooldown, spellId)
        if ok and type(ms) == "number" then return ms end
    end
    if type(legacyGetBaseCd) == "function" then
        local ok, ms = pcall(legacyGetBaseCd, spellId)
        if ok and type(ms) == "number" then return ms end
    end
    return 0
end

local function IsHarmful(spellId)
    if type(spellId) ~= "number" then return false end
    if C_Spell and C_Spell.IsSpellHarmful then
        local ok, res = pcall(C_Spell.IsSpellHarmful, spellId)
        if ok and res ~= nil then return res == true end
    end
    if type(legacyIsHarmful) == "function" then
        local ok, res = pcall(legacyIsHarmful, spellId)
        if ok and res ~= nil then return res == true end
    end
    return false
end

local function IsHelpful(spellId)
    if type(spellId) ~= "number" then return false end
    if C_Spell and C_Spell.IsSpellHelpful then
        local ok, res = pcall(C_Spell.IsSpellHelpful, spellId)
        if ok and res ~= nil then return res == true end
    end
    if type(legacyIsHelpful) == "function" then
        local ok, res = pcall(legacyIsHelpful, spellId)
        if ok and res ~= nil then return res == true end
    end
    return false
end

local function IsClassDot(spellId)
    local mod = RG.activeClass
    if not mod or type(spellId) ~= "number" then return false end
    if mod.dots and mod.dots[spellId] then return true end
    local key = NormalizeSpellName(GetSpellNameSafe(spellId))
    if key and RG.dotByName and RG.dotByName[key] then return true end
    local dur = (mod.durations and mod.durations[spellId]) or (key and RG.durationByName and RG.durationByName[key])
    if dur and dur >= 6 and IsHarmful(spellId) then
        return true
    end
    return false
end

local function ComputeSmartColor(spellId, overlayType)
    local key = "default"
    if IsSpellProcced(spellId) then
        key = "proc"
    elseif overlayType == "interrupt" or overlayType == "dispel" then
        key = "interrupt"
    elseif overlayType == "trinket" or overlayType == "cooldown" or GetBaseCooldownMs(spellId) >= 20000 then
        key = "cooldown"
    elseif overlayType == "consumable" then
        key = "buff"
    elseif IsClassDot(spellId) then
        key = "debuff"
    elseif overlayType == "defensive" or overlayType == "buff" then
        key = "buff"
    elseif spellId then
        local norm = NormalizeSpellName(GetSpellNameSafe(spellId))
        if (RG.activeClass and RG.activeClass.shortBuffs and RG.activeClass.shortBuffs[spellId])
            or (norm and RG.shortBuffByName and RG.shortBuffByName[norm])
            or (IsHelpful(spellId) and not IsHarmful(spellId))
        then
            key = "buff"
        end
    end
    local r, g, b = RG:GetSmartColor(key)
    return r, g, b, GLOW_ALPHA
end

local function ResolveColor(overlayType, spellId)
    local cfg = RG:EnsureDB()
    if cfg.colorMode == "smart" then
        return ComputeSmartColor(spellId, overlayType)
    end
    local r, g, b = GetPlayerClassRGB()
    return r, g, b, GLOW_ALPHA
end

local function ApplyStyleGeometry(overlay, button, style, scale)
    local bw = (button and button.GetWidth and button:GetWidth()) or 36
    local bh = (button and button.GetHeight and button:GetHeight()) or 36
    if bw <= 0 then bw = 36 end
    if bh <= 0 then bh = 36 end
    local relScale = scale / RG.DEFAULTS.scale

    overlay:ClearAllPoints()
    if style == "breathing" then
        local mult = BORDER_SCALE * relScale
        overlay:SetSize(bw * mult, bh * mult)
        local anchor = (button and button.icon) or button
        overlay:SetPoint("CENTER", anchor, "CENTER", BORDER_OFFSET_X, BORDER_OFFSET_Y)
    elseif style == "classic" then
        local mult = CLASSIC_BASE_SCALE * relScale
        overlay:SetSize(bw * mult, bh * mult)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
        local layer = overlay.layers and overlay.layers.classic
        if layer and layer.ants then
            layer.ants:SetSize(bw * mult * CLASSIC_ANTS_SCALE, bh * mult * CLASSIC_ANTS_SCALE)
        end
    elseif style == "ring" then
        local mult = RING_BASE_SCALE * relScale
        local rw, rh = bw * mult, bh * mult
        overlay:SetSize(rw, rh)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
        local layer = overlay.layers and overlay.layers.ring
        if layer and layer.halo then
            layer.halo:SetSize(rw * HALO_REL_SCALE, rh * HALO_REL_SCALE)
        end
    elseif style == "brackets" then
        local mult = 1.08 * relScale
        local w, h = bw * mult, bh * mult
        overlay:SetSize(w, h)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
        local layer = overlay.layers and overlay.layers.brackets
        if layer and layer.hBars and layer.vBars then
            local armW = math.max(6, math.floor(w * 0.28 + 0.5))
            local armH = math.max(6, math.floor(h * 0.28 + 0.5))
            for i = 1, #layer.hBars do layer.hBars[i]:SetSize(armW, 2) end
            for i = 1, #layer.vBars do layer.vBars[i]:SetSize(2, armH) end
        end
    elseif style == "pixel" then
        local mult = 1.04 * relScale
        local w, h = bw * mult, bh * mult
        overlay:SetSize(w, h)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
        local layer = overlay.layers and overlay.layers.pixel
        if layer then layer._w = w; layer._h = h end
    elseif style == "solid" or style == "shimmer" then
        local mult = 1.04 * relScale
        local w, h = bw * mult, bh * mult
        overlay:SetSize(w, h)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
        local layer = overlay.layers and overlay.layers[style]
        if layer and layer.sheen then
            layer.sheen:SetSize(w * 0.55, h * 2.2)
            if layer.sweepAnim then layer.sweepAnim:SetOffset(w * 1.9, 0) end
        end
    elseif style == "starburst" then
        local mult = 1.55 * relScale
        overlay:SetSize(bw * mult, bh * mult)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
    else
        overlay:SetSize(bw * scale, bh * scale)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
    end
end

-- Style builders
local function BuildCirclingLayer(overlay)
    local ok, alert = pcall(CreateFrame, "Frame", nil, overlay, "ActionButtonSpellAlertTemplate")
    if not ok or not alert or not alert.ProcStartAnim or not alert.ProcLoop then
        return nil
    end
    alert:SetAllPoints(overlay)
    if alert.ProcAltGlow then alert.ProcAltGlow:Hide() end
    alert:SetScript("OnHide", function(self)
        if self.ProcStartAnim then self.ProcStartAnim:Stop() end
        if self.ProcLoop then self.ProcLoop:Stop() end
    end)
    alert.isAlert = true
    alert.parts = { alert.ProcStartFlipbook, alert.ProcLoopFlipbook }
    alert:Hide()
    return alert
end

local function StartCirclingAlert(alert, playStartAnim)
    if not alert or not alert.isAlert then return end
    if playStartAnim and alert.ProcStartAnim then
        if alert.ProcLoop then alert.ProcLoop:Stop() end
        alert.ProcStartAnim:Stop()
        if alert.ProcStartFlipbook then alert.ProcStartFlipbook:SetShown(true) end
        if alert.ProcLoopFlipbook then
            if not alert._rgLoopAtlasSet then
                alert.ProcLoopFlipbook:SetAtlas(LOOP_ATLAS)
                alert._rgLoopAtlasSet = true
            end
            alert.ProcLoopFlipbook:SetAlpha(0)
        end
        alert.ProcStartAnim:Play()
    else
        if alert.ProcStartAnim then alert.ProcStartAnim:Stop() end
        if alert.ProcStartFlipbook then alert.ProcStartFlipbook:SetShown(false) end
        if alert.ProcLoopFlipbook then
            if not alert._rgLoopAtlasSet then
                alert.ProcLoopFlipbook:SetAtlas(LOOP_ATLAS)
                alert._rgLoopAtlasSet = true
            end
            alert.ProcLoopFlipbook:SetAlpha(1)
            alert.ProcLoopFlipbook:Show()
        end
        if alert.ProcLoop and not alert.ProcLoop:IsPlaying() then
            alert.ProcLoop:Play()
        end
    end
end

local function BuildCleanLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)
    local tex = f:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints(f)
    if tex.SetAtlas then tex:SetAtlas(CLEAN_ATLAS, false, nil, true) end
    tex:SetDesaturated(true)

    local group = f:CreateAnimationGroup()
    local fb = group and group:CreateAnimation("FlipBook")
    if group and fb then
        fb:SetTarget(tex)
        fb:SetFlipBookRows(6)
        fb:SetFlipBookColumns(5)
        fb:SetFlipBookFrames(30)
        fb:SetFlipBookFrameWidth(0)
        fb:SetFlipBookFrameHeight(0)
        fb:SetDuration(1.0)
        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end
    f.isFlipbook = true
    f.parts = { tex }
    f.group = group
    f:Hide()
    return f
end

local function BuildBreathingLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)
    local tex = f:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints(f)
    tex:SetTexture(BREATHING_TEX)
    tex:SetTexCoord(BORDER_TRIM, 1 - BORDER_TRIM, BORDER_TRIM, 1 - BORDER_TRIM)
    tex:SetBlendMode("ADD")
    tex:SetDesaturated(true)
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end

    local group = f:CreateAnimationGroup()
    if group then
        local outA = group:CreateAnimation("Alpha")
        outA:SetOrder(1); outA:SetTarget(tex); outA:SetFromAlpha(1.0); outA:SetToAlpha(0.45); outA:SetDuration(0.5); outA:SetSmoothing("IN_OUT")
        local inA = group:CreateAnimation("Alpha")
        inA:SetOrder(2); inA:SetTarget(tex); inA:SetFromAlpha(0.45); inA:SetToAlpha(1.0); inA:SetDuration(0.5); inA:SetSmoothing("IN_OUT")
        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end
    f.parts = { tex }
    f.group = group
    f:Hide()
    return f
end

local function BuildClassicLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)
    local border = f:CreateTexture(nil, "OVERLAY")
    border:SetTexture(CLASSIC_BORDER_TEX)
    border:SetTexCoord(unpack(CLASSIC_COORDS))
    border:SetBlendMode("ADD")
    border:SetDesaturated(true)
    border:SetAllPoints(f)

    local ants = f:CreateTexture(nil, "OVERLAY")
    ants:SetTexture(CLASSIC_ANTS_TEX)
    ants:SetBlendMode("ADD")
    ants:SetDesaturated(true)
    ants:SetPoint("CENTER", f, "CENTER", 0, 0)

    local columns = math.floor(CLASSIC_ANTS_SHEET / CLASSIC_ANTS_CELL)
    local cell = CLASSIC_ANTS_CELL / CLASSIC_ANTS_SHEET
    local step, carried = 0, 0
    local function draw()
        local left = (step % columns) * cell
        local top  = math.floor(step / columns) * cell
        ants:SetTexCoord(left, left + cell, top, top + cell)
    end
    draw()
    f:SetScript("OnUpdate", function(self, elapsed)
        if self._rgPaused then return end
        carried = carried + elapsed
        if carried < CLASSIC_ANTS_STEP then return end
        local advance = math.floor(carried / CLASSIC_ANTS_STEP)
        carried = carried - advance * CLASSIC_ANTS_STEP
        step = (step + advance) % CLASSIC_ANTS_CNT
        draw()
    end)
    f.ants = ants
    f.parts = { border, ants }
    f:Hide()
    return f
end

local function CreateEdgeBorder(parent, thickness, alphaMult)
    local top = parent:CreateTexture(nil, "OVERLAY")
    top:SetTexture(WHITE_TEX); top:SetHeight(thickness)
    top:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0); top:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    local bot = parent:CreateTexture(nil, "OVERLAY")
    bot:SetTexture(WHITE_TEX); bot:SetHeight(thickness)
    bot:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0); bot:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    local left = parent:CreateTexture(nil, "OVERLAY")
    left:SetTexture(WHITE_TEX); left:SetWidth(thickness)
    left:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0); left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
    local right = parent:CreateTexture(nil, "OVERLAY")
    right:SetTexture(WHITE_TEX); right:SetWidth(thickness)
    right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0); right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    if alphaMult then
        texAlphaMult[top] = alphaMult; texAlphaMult[bot] = alphaMult
        texAlphaMult[left] = alphaMult; texAlphaMult[right] = alphaMult
    end
    return top, bot, left, right
end

local function BuildBracketsLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)
    local hBars, vBars, parts = {}, {}, {}
    local corners = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
    for i = 1, 4 do
        local pt = corners[i]
        local h = f:CreateTexture(nil, "OVERLAY")
        h:SetTexture(WHITE_TEX); h:SetSize(10, 2); h:SetPoint(pt, f, pt, 0, 0)
        hBars[i] = h; parts[#parts + 1] = h
        local v = f:CreateTexture(nil, "OVERLAY")
        v:SetTexture(WHITE_TEX); v:SetSize(2, 10); v:SetPoint(pt, f, pt, 0, 0)
        vBars[i] = v; parts[#parts + 1] = v
    end
    local group = f:CreateAnimationGroup()
    if group then
        local sOut = group:CreateAnimation("Scale")
        sOut:SetOrder(1); sOut:SetDuration(0.55); sOut:SetSmoothing("IN_OUT")
        if sOut.SetScaleFrom then sOut:SetScaleFrom(1.0, 1.0); sOut:SetScaleTo(1.09, 1.09) else sOut:SetScale(1.09, 1.09) end
        local aOut = group:CreateAnimation("Alpha")
        aOut:SetOrder(1); aOut:SetFromAlpha(1.0); aOut:SetToAlpha(0.72); aOut:SetDuration(0.55); aOut:SetSmoothing("IN_OUT")
        local sIn = group:CreateAnimation("Scale")
        sIn:SetOrder(2); sIn:SetDuration(0.55); sIn:SetSmoothing("IN_OUT")
        if sIn.SetScaleFrom then sIn:SetScaleFrom(1.09, 1.09); sIn:SetScaleTo(1.0, 1.0) else sIn:SetScale(1 / 1.09, 1 / 1.09) end
        local aIn = group:CreateAnimation("Alpha")
        aIn:SetOrder(2); aIn:SetFromAlpha(0.72); aIn:SetToAlpha(1.0); aIn:SetDuration(0.55); aIn:SetSmoothing("IN_OUT")
        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end
    f.hBars = hBars; f.vBars = vBars; f.parts = parts; f.group = group
    f:Hide()
    return f
end

local function BuildPixelLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)
    local tB, bB, lB, rB = CreateEdgeBorder(f, 1, 0.28)
    local parts = { tB, bB, lB, rB }
    local segs = {}
    local segCount = 8
    for i = 1, segCount do
        local s = f:CreateTexture(nil, "OVERLAY")
        s:SetTexture(WHITE_TEX); s:SetSize(8, 2)
        segs[i] = s; parts[#parts + 1] = s
    end
    local phase, thick = 0, 2
    f._w = 38; f._h = 38
    f:SetScript("OnUpdate", function(self, elapsed)
        if self._rgPaused then return end
        phase = (phase + elapsed * 0.55) % 1
        local w, h = self._w or 38, self._h or 38
        local perim = 2 * (w + h)
        if perim <= 0 then return end
        local dashLen = math.max(5, math.floor(math.min(w, h) * 0.24 + 0.5))
        for i = 1, segCount do
            local d = ((phase + (i - 1) / segCount) % 1) * perim
            local seg = segs[i]
            seg:ClearAllPoints()
            if d < w then
                seg:SetSize(math.max(1, math.min(dashLen, w - d)), thick)
                seg:SetPoint("TOPLEFT", self, "TOPLEFT", d, 0)
            elseif d < w + h then
                local dy = d - w
                seg:SetSize(thick, math.max(1, math.min(dashLen, h - dy)))
                seg:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -dy)
            elseif d < 2 * w + h then
                local dx = d - (w + h)
                seg:SetSize(math.max(1, math.min(dashLen, w - dx)), thick)
                seg:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -dx, 0)
            else
                local dy = d - (2 * w + h)
                seg:SetSize(thick, math.max(1, math.min(dashLen, h - dy)))
                seg:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 0, dy)
            end
        end
    end)
    f.parts = parts
    f:Hide()
    return f
end

local function BuildRingLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)
    local halo = f:CreateTexture(nil, "ARTWORK")
    halo:SetPoint("CENTER", f, "CENTER", 0, 0); halo:SetSize(48, 48)
    if halo.SetAtlas then halo:SetAtlas(HALO_ATLAS, false, nil, true) else halo:SetTexture(STAR_TEX) end
    halo:SetBlendMode("ADD"); halo:SetDesaturated(true); texAlphaMult[halo] = 0.72
    local ring = f:CreateTexture(nil, "OVERLAY")
    ring:SetAllPoints(f)
    if ring.SetAtlas then ring:SetAtlas(RING_ATLAS, false, nil, true) else ring:SetTexture(BREATHING_TEX) end
    ring:SetBlendMode("ADD"); ring:SetDesaturated(true)
    local group = f:CreateAnimationGroup()
    if group then
        local outA = group:CreateAnimation("Alpha")
        outA:SetOrder(1); outA:SetFromAlpha(1.0); outA:SetToAlpha(0.45); outA:SetDuration(0.5); outA:SetSmoothing("IN_OUT")
        local inA = group:CreateAnimation("Alpha")
        inA:SetOrder(2); inA:SetFromAlpha(0.45); inA:SetToAlpha(1.0); inA:SetDuration(0.5); inA:SetSmoothing("IN_OUT")
        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end
    f.halo = halo; f.parts = { halo, ring }; f.group = group
    f:Hide()
    return f
end

local function BuildSolidLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)
    local tB, bB, lB, rB = CreateEdgeBorder(f, 2, 1.0)
    local group = f:CreateAnimationGroup()
    if group then
        local outA = group:CreateAnimation("Alpha")
        outA:SetOrder(1); outA:SetFromAlpha(1.0); outA:SetToAlpha(0.55); outA:SetDuration(0.75); outA:SetSmoothing("IN_OUT")
        local inA = group:CreateAnimation("Alpha")
        inA:SetOrder(2); inA:SetFromAlpha(0.55); inA:SetToAlpha(1.0); inA:SetDuration(0.75); inA:SetSmoothing("IN_OUT")
        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end
    f.parts = { tB, bB, lB, rB }; f.group = group
    f:Hide()
    return f
end

local function BuildStarburstLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)
    local s1 = f:CreateTexture(nil, "OVERLAY")
    s1:SetAllPoints(f); s1:SetTexture(STAR_TEX); s1:SetBlendMode("ADD"); s1:SetDesaturated(true); texAlphaMult[s1] = 0.85
    local s2 = f:CreateTexture(nil, "OVERLAY")
    s2:SetAllPoints(f); s2:SetTexture(STAR_TEX); s2:SetBlendMode("ADD"); s2:SetDesaturated(true); texAlphaMult[s2] = 0.65

    local groups = {}
    local gRot1 = f:CreateAnimationGroup()
    if gRot1 then
        local r1 = gRot1:CreateAnimation("Rotation")
        r1:SetTarget(s1); r1:SetDegrees(-360); r1:SetDuration(6.0)
        gRot1:SetLooping("REPEAT")
        groups[#groups + 1] = gRot1
    end
    local gRot2 = f:CreateAnimationGroup()
    if gRot2 then
        local r2 = gRot2:CreateAnimation("Rotation")
        r2:SetTarget(s2); r2:SetDegrees(360); r2:SetDuration(9.0)
        gRot2:SetLooping("REPEAT")
        groups[#groups + 1] = gRot2
    end
    local gPulse = f:CreateAnimationGroup()
    if gPulse then
        local aOut = gPulse:CreateAnimation("Alpha")
        aOut:SetOrder(1); aOut:SetFromAlpha(0.95); aOut:SetToAlpha(0.55); aOut:SetDuration(1.0); aOut:SetSmoothing("IN_OUT")
        local aIn = gPulse:CreateAnimation("Alpha")
        aIn:SetOrder(2); aIn:SetFromAlpha(0.55); aIn:SetToAlpha(0.95); aIn:SetDuration(1.0); aIn:SetSmoothing("IN_OUT")
        gPulse:SetLooping("REPEAT")
        groups[#groups + 1] = gPulse
    end
    if #groups > 0 then
        f:SetScript("OnShow", function() for i = 1, #groups do groups[i]:Play() end end)
        f:SetScript("OnHide", function() for i = 1, #groups do groups[i]:Stop() end end)
    end
    f.parts = { s1, s2 }; f.groups = groups
    f:Hide()
    return f
end

local function BuildShimmerLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)
    local tB, bB, lB, rB = CreateEdgeBorder(f, 1.5, 0.88)
    local clip = CreateFrame("Frame", nil, f)
    clip:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    clip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    local sheen = clip:CreateTexture(nil, "OVERLAY")
    sheen:SetTexture(STAR_TEX); sheen:SetBlendMode("ADD"); sheen:SetDesaturated(true)
    sheen:SetSize(22, 82); sheen:SetPoint("CENTER", clip, "LEFT", -18, 0)
    if sheen.SetRotation then sheen:SetRotation(-0.45) end
    texAlphaMult[sheen] = 0.85
    local group = clip:CreateAnimationGroup()
    local sweep = nil
    if group then
        sweep = group:CreateAnimation("Translation")
        sweep:SetTarget(sheen); sweep:SetOrder(1); sweep:SetOffset(76, 0); sweep:SetDuration(0.65); sweep:SetSmoothing("IN_OUT")
        local aIn = group:CreateAnimation("Alpha")
        aIn:SetTarget(sheen); aIn:SetOrder(1); aIn:SetFromAlpha(0.0); aIn:SetToAlpha(0.95); aIn:SetDuration(0.28)
        local aOut = group:CreateAnimation("Alpha")
        aOut:SetTarget(sheen); aOut:SetOrder(1); aOut:SetStartDelay(0.28); aOut:SetFromAlpha(0.95); aOut:SetToAlpha(0.0); aOut:SetDuration(0.37)
        local pause = group:CreateAnimation("Alpha")
        pause:SetTarget(sheen); pause:SetOrder(2); pause:SetFromAlpha(0.0); pause:SetToAlpha(0.0); pause:SetDuration(0.95)
        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end
    f.sheen = sheen; f.sweepAnim = sweep; f.parts = { tB, bB, lB, rB, sheen }; f.group = group
    f:Hide()
    return f
end

local STYLE_BUILDERS = {
    circling  = BuildCirclingLayer,
    clean     = BuildCleanLayer,
    breathing = BuildBreathingLayer,
    classic   = BuildClassicLayer,
    brackets  = BuildBracketsLayer,
    pixel     = BuildPixelLayer,
    ring      = BuildRingLayer,
    solid     = BuildSolidLayer,
    starburst = BuildStarburstLayer,
    shimmer   = BuildShimmerLayer,
}

local function ApplyLayerColor(layer, r, g, b, a)
    if layer.isAlert then
        for i = 1, #layer.parts do
            local tex = layer.parts[i]
            if tex then tex:SetDesaturated(true); tex:SetVertexColor(r, g, b) end
        end
    else
        local baseA = a or GLOW_ALPHA
        for i = 1, #layer.parts do
            local tex = layer.parts[i]
            if tex then
                tex:SetDesaturated(true)
                tex:SetVertexColor(r, g, b, baseA * (texAlphaMult[tex] or 1))
            end
        end
    end
end

local function GetOrCreateStyleLayer(overlay, style)
    if not overlay.layers then overlay.layers = {} end
    if overlay.layers[style] then return overlay.layers[style] end
    local builder = STYLE_BUILDERS[style] or BuildCleanLayer
    local layer = builder(overlay)
    if not layer and style == "circling" then
        layer = overlay.layers.clean or BuildCleanLayer(overlay)
        overlay.layers.clean = layer
    end
    overlay.layers[style] = layer
    return layer
end

local function GetOrCreateOverlay(button, id)
    if not button._rgOverlays then button._rgOverlays = {} end
    local key = (id ~= nil) and id or "_default"
    local overlay = button._rgOverlays[key]
    if overlay then return overlay end
    overlay = CreateFrame("Frame", nil, button)
    local strata = (button.GetFrameStrata and button:GetFrameStrata()) or "HIGH"
    overlay:SetFrameStrata(strata)
    overlay:SetFrameLevel(((button.GetFrameLevel and button:GetFrameLevel()) or 1) + 8)
    overlay.layers = {}
    overlay:Hide()
    button._rgOverlays[key] = overlay
    allOverlays[#allOverlays + 1] = overlay
    return overlay
end

local function BuildShimmerFx(overlay, button)
    local clip = CreateFrame("Frame", nil, overlay)
    clip:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
    clip:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
    clip:SetFrameLevel(((overlay.GetFrameLevel and overlay:GetFrameLevel()) or 1) + 1)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    local sheen = clip:CreateTexture(nil, "OVERLAY")
    sheen:SetTexture(STAR_TEX); sheen:SetBlendMode("ADD"); sheen:SetDesaturated(true)
    sheen:SetSize(22, 82); sheen:SetPoint("CENTER", clip, "LEFT", -18, 0)
    if sheen.SetRotation then sheen:SetRotation(-0.45) end
    local group = clip:CreateAnimationGroup()
    local sweep = nil
    if group then
        sweep = group:CreateAnimation("Translation")
        sweep:SetTarget(sheen); sweep:SetOrder(1); sweep:SetOffset(76, 0); sweep:SetDuration(0.65); sweep:SetSmoothing("IN_OUT")
        local aIn = group:CreateAnimation("Alpha")
        aIn:SetTarget(sheen); aIn:SetOrder(1); aIn:SetFromAlpha(0.0); aIn:SetToAlpha(0.95); aIn:SetDuration(0.28)
        local aOut = group:CreateAnimation("Alpha")
        aOut:SetTarget(sheen); aOut:SetOrder(1); aOut:SetStartDelay(0.28); aOut:SetFromAlpha(0.95); aOut:SetToAlpha(0.0); aOut:SetDuration(0.37)
        local pause = group:CreateAnimation("Alpha")
        pause:SetTarget(sheen); pause:SetOrder(2); pause:SetFromAlpha(0.0); pause:SetToAlpha(0.0); pause:SetDuration(0.95)
        group:SetLooping("REPEAT")
        clip:SetScript("OnShow", function() group:Play() end)
        clip:SetScript("OnHide", function() group:Stop() end)
    end
    clip.sheen = sheen; clip.sweepAnim = sweep; clip.group = group
    clip:Hide()
    return clip
end

local function EnsureOorAnim(overlay)
    if overlay.oorAnim then return overlay.oorAnim end
    local grp = overlay:CreateAnimationGroup()
    if grp then
        local outA = grp:CreateAnimation("Alpha")
        outA:SetOrder(1); outA:SetFromAlpha(0.90); outA:SetToAlpha(0.28); outA:SetDuration(0.38); outA:SetSmoothing("IN_OUT")
        local inA = grp:CreateAnimation("Alpha")
        inA:SetOrder(2); inA:SetFromAlpha(0.28); inA:SetToAlpha(0.90); inA:SetDuration(0.38); inA:SetSmoothing("IN_OUT")
        grp:SetLooping("REPEAT")
    end
    overlay.oorAnim = grp
    return grp
end

local function IsOverlayOutOfRange(button, spellId, id)
    local cfg = RG:EnsureDB()
    if not cfg.rangeIndicator then return false end
    if id == BUFF_OVERLAY_ID or id == WEAPON_BUFF_OVERLAY_ID or id == "_rg_panel_preview" or id == "_rg_bar_preview" then
        return false
    end
    if not (UnitExists and UnitExists("target")) then return false end
    if UnitIsDead and UnitIsDead("target") then return false end
    if UnitCanAttack then
        local okA, canAtk = pcall(UnitCanAttack, "player", "target")
        if not okA or IsSecretValue(canAtk) or not canAtk then return false end
    end
    local action = RG.GetButtonActionSlot and RG.GetButtonActionSlot(button) or nil
    if action then
        if C_ActionBar and C_ActionBar.IsActionInRange then
            local ok, inRange = pcall(C_ActionBar.IsActionInRange, action)
            if ok and not IsSecretValue(inRange) and inRange ~= nil then
                return (inRange == false or inRange == 0)
            end
        end
        if type(legacyIsActionInRange) == "function" then
            local ok, inRange = pcall(legacyIsActionInRange, action)
            if ok and not IsSecretValue(inRange) and inRange ~= nil then
                return (inRange == false or inRange == 0)
            end
        end
    end
    if type(spellId) == "number" then
        local checkId = (RG.ResolveHighestRank and RG:ResolveHighestRank(spellId)) or spellId
        if C_Spell and C_Spell.IsSpellInRange then
            local ok, inRange = pcall(C_Spell.IsSpellInRange, checkId, "target")
            if ok and not IsSecretValue(inRange) and inRange ~= nil then
                return (inRange == false or inRange == 0)
            end
        end
        local nm = GetSpellNameSafe(checkId)
        if nm and type(legacyIsSpellInRange) == "function" then
            local ok, inRange = pcall(legacyIsSpellInRange, nm, "target")
            if ok and not IsSecretValue(inRange) and inRange ~= nil then
                return (inRange == false or inRange == 0)
            end
        end
    end
    return false
end

function RG:ApplyOutOfRangeVisual(overlay, layer, isOor, r, g, b, a)
    if not overlay or not layer then return end
    layer._rgPauseToken = (layer._rgPauseToken or 0) + 1
    local tok = layer._rgPauseToken
    if isOor then
        local wasPaused = (layer._rgPaused == true)
        local orR, orG, orB = RG:GetSmartColor("oor")
        ApplyLayerColor(layer, orR, orG, orB, a or GLOW_ALPHA)
        if overlay.shimmerFx and overlay.shimmerFx.sheen then
            overlay.shimmerFx.sheen:SetVertexColor(orR, orG, orB, (a or GLOW_ALPHA) * 0.85)
            if overlay.shimmerFx:IsShown() and overlay.shimmerFx.group and not overlay.shimmerFx.group:IsPlaying() then
                overlay.shimmerFx.group:Play()
            end
        end
        layer._rgPaused = true
        if layer.isAlert then
            local sp = layer.ProcStartAnim and layer.ProcStartAnim:IsPlaying()
            local ss = layer.ProcStartFlipbook and layer.ProcStartFlipbook:IsShown()
            local lp = layer.ProcLoop and layer.ProcLoop:IsPlaying()
            if sp or ss then
                StartCirclingAlert(layer, false)
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function()
                        if layer._rgPauseToken == tok and layer._rgPaused and layer:IsShown() then
                            PauseAnimGroup(layer.ProcLoop)
                        end
                    end)
                end
            elseif not (wasPaused and not lp) then
                if layer:IsShown() and not lp then StartCirclingAlert(layer, false) end
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function()
                        if layer._rgPauseToken == tok and layer._rgPaused and layer:IsShown() then
                            PauseAnimGroup(layer.ProcLoop)
                        end
                    end)
                end
            end
        elseif layer.isFlipbook then
            if not (wasPaused and layer.group and not layer.group:IsPlaying()) then
                if layer:IsShown() and layer.group and not layer.group:IsPlaying() then layer.group:Play() end
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function()
                        if layer._rgPauseToken == tok and layer._rgPaused and layer:IsShown() then
                            PauseAnimGroup(layer.group)
                        end
                    end)
                end
            end
        elseif layer.sheen then
            if layer:IsShown() then PlayLayerAnims(layer) end
        else
            if layer.groups then
                for i = 1, #layer.groups do PauseAnimGroup(layer.groups[i]) end
            else
                PauseAnimGroup(layer.group)
            end
        end
        local oor = EnsureOorAnim(overlay)
        if oor and not oor:IsPlaying() then oor:Play() end
    else
        if overlay.oorAnim and overlay.oorAnim:IsPlaying() then overlay.oorAnim:Stop() end
        overlay:SetAlpha(layer.isAlert and GLOW_ALPHA or 1)
        layer._rgPaused = false
        ApplyLayerColor(layer, r, g, b, a or GLOW_ALPHA)
        if layer.isAlert then
            if layer:IsShown() then
                local sp = layer.ProcStartAnim and layer.ProcStartAnim:IsPlaying()
                local lp = layer.ProcLoop and layer.ProcLoop:IsPlaying()
                if not sp and not lp then StartCirclingAlert(layer, false) end
            end
        elseif layer:IsShown() then
            PlayLayerAnims(layer)
        end
        if overlay.shimmerFx and overlay.shimmerFx:IsShown() then
            overlay.shimmerFx.sheen:SetVertexColor(r, g, b, (a or GLOW_ALPHA) * 0.85)
            if overlay.shimmerFx.group and not overlay.shimmerFx.group:IsPlaying() then
                overlay.shimmerFx.group:Play()
            end
        end
    end
end

function RG:ShowGlow(button, id, overlayType, spellId, forceColor, overrides)
    if type(button) ~= "table" then return end
    local cfg = RG:EnsureDB()
    local overlay = GetOrCreateOverlay(button, id)
    local style = (overrides and overrides.style and RG.VALID_STYLES[overrides.style]) and overrides.style or cfg.style
    local scale = cfg.scale
    if overrides and overrides.scale ~= nil then
        local ovScale = tonumber(overrides.scale)
        if ovScale then scale = math.max(0.8, math.min(2.0, ovScale)) end
    end
    local useShimmer = cfg.shimmerOverlay
    if overrides and overrides.shimmer ~= nil then useShimmer = overrides.shimmer and true or false end
    local allowFlash = cfg.startAnim
    if overrides and overrides.startFlash ~= nil then allowFlash = overrides.startFlash and true or false end
    local checkRange = not (overrides and overrides.rangeCheck == false)

    local targetLayer = GetOrCreateStyleLayer(overlay, style)
    local r, g, b, a
    if type(forceColor) == "table" then
        r, g, b, a = forceColor[1] or 1, forceColor[2] or 0.85, forceColor[3] or 0.2, forceColor[4] or GLOW_ALPHA
    else
        r, g, b, a = ResolveColor(overlayType, spellId)
    end

    local isOor = checkRange and IsOverlayOutOfRange(button, spellId, id) or false
    ApplyStyleGeometry(overlay, button, style, scale)
    if not (isOor and overlay.oorAnim and overlay.oorAnim:IsPlaying()) then
        overlay:SetAlpha(targetLayer.isAlert and GLOW_ALPHA or 1)
    end
    overlay:Show()

    local now = GetTime()
    for _, layer in pairs(overlay.layers) do
        if layer == targetLayer then
            if not isOor then ApplyLayerColor(layer, r, g, b, a) end
            if layer.isAlert then
                if not layer:IsShown() then
                    local sameNext = (id == ROTATION_ID and button == lastNextButton and (now - lastNextTime) < 4.0)
                    local recentBlink = (overlay._lastHiddenAt ~= nil and (now - overlay._lastHiddenAt) < 1.2)
                    local shouldFlash = allowFlash and (not isOor) and (id ~= BUFF_OVERLAY_ID) and (id ~= WEAPON_BUFF_OVERLAY_ID) and (not sameNext) and (not recentBlink)
                    layer:Show()
                    StartCirclingAlert(layer, shouldFlash)
                elseif not (isOor and layer._rgPaused) then
                    local sp = layer.ProcStartAnim and layer.ProcStartAnim:IsPlaying()
                    local lp = layer.ProcLoop and layer.ProcLoop:IsPlaying()
                    if not sp and not lp then StartCirclingAlert(layer, false) end
                end
            else
                if not layer:IsShown() then
                    layer:Show()
                elseif (not (isOor and layer._rgPaused)) and not IsLayerAnimPlaying(layer) then
                    PlayLayerAnims(layer)
                end
            end
        else
            layer._rgPaused = false
            if layer:IsShown() then layer:Hide() end
        end
    end

    if useShimmer and style ~= "shimmer" then
        local fx = overlay.shimmerFx
        if not fx then
            fx = BuildShimmerFx(overlay, button)
            overlay.shimmerFx = fx
        end
        local bw = (button.GetWidth and button:GetWidth()) or 36
        local bh = (button.GetHeight and button:GetHeight()) or 36
        if bw <= 0 then bw = 36 end
        if bh <= 0 then bh = 36 end
        if fx._bw ~= bw or fx._bh ~= bh then
            fx._bw = bw; fx._bh = bh
            fx.sheen:SetSize(bw * 0.55, bh * 2.2)
            fx.sheen:ClearAllPoints()
            fx.sheen:SetPoint("CENTER", fx, "LEFT", -bw * 0.5, 0)
            if fx.sweepAnim then fx.sweepAnim:SetOffset(bw * 1.9, 0) end
        end
        fx.sheen:SetVertexColor(r, g, b, (a or GLOW_ALPHA) * 0.85)
        if not fx:IsShown() then
            fx:Show()
        elseif fx.group and not fx.group:IsPlaying() then
            fx.group:Play()
        end
    elseif overlay.shimmerFx and overlay.shimmerFx:IsShown() then
        overlay.shimmerFx:Hide()
    end

    if id == ROTATION_ID then
        lastNextButton = button
        lastNextTime = now
    end

    RG:ApplyOutOfRangeVisual(overlay, targetLayer, isOor, r, g, b, a)

    local entry = activeMap[overlay]
    if not entry then
        entry = {}
        activeMap[overlay] = entry
    end
    entry.button      = button
    entry.id          = id
    entry.overlayType = overlayType
    entry.spellId     = spellId
    entry.forceColor  = forceColor
    entry.overrides   = overrides
    entry.layer       = targetLayer
    entry.r           = r
    entry.g           = g
    entry.b           = b
    entry.a           = a
    entry.isOor       = isOor
end

function RG:HideGlow(button, id)
    if not button or not button._rgOverlays then return end
    local key = (id ~= nil) and id or "_default"
    local overlay = button._rgOverlays[key]
    if not overlay then return end
    overlay._lastHiddenAt = GetTime()
    if overlay.oorAnim and overlay.oorAnim:IsPlaying() then overlay.oorAnim:Stop() end
    for _, layer in pairs(overlay.layers) do
        layer._rgPaused = false
        layer:Hide()
    end
    if overlay.shimmerFx then overlay.shimmerFx:Hide() end
    overlay:Hide()
    activeMap[overlay] = nil
end

function RG:HideAllGlows(includeBuffs, includeExternal)
    local now = GetTime()
    local nextActive = {}
    for i = 1, #allOverlays do
        local ov = allOverlays[i]
        local info = activeMap[ov]
        local isExt = info and type(info.id) == "string" and string.sub(info.id, 1, 4) == "ext:"
        local keepBuff = (not includeBuffs) and info and (info.id == BUFF_OVERLAY_ID or info.id == WEAPON_BUFF_OVERLAY_ID)
        local keepExt  = (not includeExternal) and isExt
        if keepBuff or keepExt then
            nextActive[ov] = info
        else
            ov._lastHiddenAt = now
            if ov.oorAnim and ov.oorAnim:IsPlaying() then ov.oorAnim:Stop() end
            for _, layer in pairs(ov.layers) do
                layer._rgPaused = false
                layer:Hide()
            end
            if ov.shimmerFx then ov.shimmerFx:Hide() end
            ov:Hide()
        end
    end
    activeMap = nextActive
    WipeTable(activeRotationButtons)
    WipeTable(activeSecondaryButtons)
    if includeBuffs then
        WipeTable(activeBuffButtons)
        WipeTable(activeWeaponButtons)
    end
    if self.UpdateHudDisplay and not RG:EnsureDB().enabled then
        self:UpdateHudDisplay(nil, nil, nil, nil, false)
    end
end

function RG:ClearRotationGlows()
    if next(activeRotationButtons) == nil then return end
    for btn in pairs(activeRotationButtons) do
        self:HideGlow(btn, ROTATION_ID)
    end
    WipeTable(activeRotationButtons)
end

function RG:ClearSecondaryGlows()
    if next(activeSecondaryButtons) == nil then return end
    for btn, ovId in pairs(activeSecondaryButtons) do
        self:HideGlow(btn, ovId)
    end
    WipeTable(activeSecondaryButtons)
end

local function ButtonHasActiveRotationGlow(btn)
    if not btn or not btn._rgOverlays then return false end
    for k, ov in pairs(btn._rgOverlays) do
        if k ~= BUFF_OVERLAY_ID and k ~= WEAPON_BUFF_OVERLAY_ID and k ~= "_rg_panel_preview" and k ~= "_rg_bar_preview" then
            if not (type(k) == "string" and string.sub(k, 1, 4) == "ext:") then
                if ov and ov:IsShown() then return true end
            end
        end
    end
    return false
end

-- Diff-based rotation & secondary highlight update (zero flicker!)
local desiredRotScratch = {}
local desiredSecScratch = {}
local filteredSecScratch = {}
function RG:ApplyRotationGlows(nextSpellId, secondaryList, secondSpellId, thirdSpellId, isPooling)
    local cfg = RG:EnsureDB()

    -- Short (<60s) vs Long (>=60s) cooldown distinction for Boss-Only CD filter
    local isMajorFight = (not cfg.bossOnlyCooldowns)
        or (RG.IsTargetBossOrElite and RG:IsTargetBossOrElite())
        or (RG.GetTargetTTD and RG:GetTargetTTD() >= 25)
    WipeTable(filteredSecScratch)
    if type(secondaryList) == "table" then
        for i = 1, #secondaryList do
            local req = secondaryList[i]
            if req and req.kind then
                local allow = false
                if req.kind == "cooldown" then
                    if cfg.showCooldowns then
                        if isMajorFight then
                            allow = true
                        else
                            local cdMs = GetBaseCooldownMs(req.spellId)
                            allow = (cdMs > 0 and cdMs < 60000)
                        end
                    end
                elseif req.kind == "defensive" then
                    allow = cfg.showDefensives and true or false
                elseif req.kind == "interrupt" then
                    allow = cfg.showInterrupts and true or false
                elseif req.kind == "dispel" then
                    allow = cfg.showDispels and true or false
                elseif req.kind == "trinket" then
                    allow = cfg.showTrinkets and true or false
                elseif req.kind == "consumable" then
                    allow = cfg.showConsumables and true or false
                end
                if allow then
                    filteredSecScratch[#filteredSecScratch + 1] = req
                end
            end
        end
    end

    local primarySpellId = (not cfg.cdOnlyMode and type(nextSpellId) == "number") and nextSpellId or nil
    local nextUpId = (not cfg.cdOnlyMode and type(secondSpellId) == "number") and secondSpellId or nil
    local afterId = (not cfg.cdOnlyMode and type(thirdSpellId) == "number") and thirdSpellId or nil

    -- Always update the Floating Spell HUD (even when bar glows are disabled!)
    if self.UpdateHudDisplay then
        self:UpdateHudDisplay(primarySpellId, filteredSecScratch, nextUpId, afterId, isPooling and true or false)
    end

    if cfg.disableBarGlow then
        self:ClearRotationGlows()
        self:ClearSecondaryGlows()
        return
    end

    WipeTable(desiredRotScratch)
    if primarySpellId then
        local btns = self:GetButtonsForSpell(primarySpellId)
        for i = 1, #btns do
            desiredRotScratch[btns[i]] = primarySpellId
        end
    end

    for btn in pairs(activeRotationButtons) do
        if not desiredRotScratch[btn] then
            self:HideGlow(btn, ROTATION_ID)
            activeRotationButtons[btn] = nil
        end
    end
    for btn, sid in pairs(desiredRotScratch) do
        if activeBuffButtons[btn] then
            self:HideGlow(btn, BUFF_OVERLAY_ID)
            activeBuffButtons[btn] = nil
        end
        if activeWeaponButtons[btn] then
            self:HideGlow(btn, WEAPON_BUFF_OVERLAY_ID)
            activeWeaponButtons[btn] = nil
        end
        local ov = btn._rgOverlays and btn._rgOverlays[ROTATION_ID]
        if activeRotationButtons[btn] ~= sid or not (ov and ov:IsShown()) then
            self:ShowGlow(btn, ROTATION_ID, "normal", sid)
            activeRotationButtons[btn] = sid
        end
    end

    -- Secondary glows (offensive cooldowns / defensives / interrupts / trinkets / consumables)
    WipeTable(desiredSecScratch)
    for i = 1, #filteredSecScratch do
        local req = filteredSecScratch[i]
        local btns = nil
        if (req.itemId or req.slotId) and self.GetButtonsForItem then
            btns = self:GetButtonsForItem(req.itemId, req.slotId, req.spellId)
        elseif type(req.spellId) == "number" then
            btns = self:GetButtonsForSpell(req.spellId)
        end
        if btns then
            for b = 1, #btns do
                local btn = btns[b]
                if not desiredRotScratch[btn] then
                    desiredSecScratch[btn] = req
                end
            end
        end
    end

    for btn, oldId in pairs(activeSecondaryButtons) do
        local req = desiredSecScratch[btn]
        if not req or ("sec:" .. req.kind) ~= oldId then
            self:HideGlow(btn, oldId)
            activeSecondaryButtons[btn] = nil
        end
    end
    for btn, req in pairs(desiredSecScratch) do
        local ovId = "sec:" .. req.kind
        local ov = btn._rgOverlays and btn._rgOverlays[ovId]
        if activeSecondaryButtons[btn] ~= ovId or not (ov and ov:IsShown()) then
            if activeBuffButtons[btn] then
                self:HideGlow(btn, BUFF_OVERLAY_ID)
                activeBuffButtons[btn] = nil
            end
            self:ShowGlow(btn, ovId, req.kind, req.spellId)
            activeSecondaryButtons[btn] = ovId
        end
    end
end

function RG:RefreshActiveGlows()
    local cfg = RG:EnsureDB()
    if not cfg.enabled then
        self:HideAllGlows(true, false)
        return
    end
    local snapshot = {}
    for _, info in pairs(activeMap) do
        if info.id ~= BUFF_OVERLAY_ID and info.id ~= WEAPON_BUFF_OVERLAY_ID then
            snapshot[#snapshot + 1] = info
        end
    end
    for i = 1, #snapshot do
        local info = snapshot[i]
        self:ShowGlow(info.button, info.id, info.overlayType, info.spellId, info.forceColor, info.overrides)
    end
    self:UpdateMissingBuffGlows(true)
    self:UpdateMissingWeaponBuffGlows(true)
end

function RG:UpdateOutOfRangeStates()
    local cfg = RG:EnsureDB()
    if next(activeMap) == nil then return end
    for ov, info in pairs(activeMap) do
        local isExt = type(info.id) == "string" and string.sub(info.id, 1, 4) == "ext:"
        if cfg.enabled or isExt then
            local skipRange = info.overrides and info.overrides.rangeCheck == false
            if (not skipRange) and info.id ~= BUFF_OVERLAY_ID and info.id ~= WEAPON_BUFF_OVERLAY_ID and info.id ~= "_rg_panel_preview" and info.id ~= "_rg_bar_preview" then
                local oor = IsOverlayOutOfRange(info.button, info.spellId, info.id)
                if oor ~= info.isOor then
                    info.isOor = oor
                    self:ApplyOutOfRangeVisual(ov, info.layer, oor, info.r, info.g, info.b, info.a)
                end
            end
        end
    end
end

-- ============================================================================
-- Missing Self-Buff & Weapon Buff Reminders (all 9 classes, Forever safe)
-- ============================================================================
local CLASS_BUFF_GROUPS = {
    WARLOCK = {
        { ids = { 706, 687 }, dur = 1800 },
        { ids = { 19028 }, petOnly = true, dur = 0 },
        { ids = { 5697 }, swimOnly = true, dur = 600 },
    },
    MAGE = {
        { ids = { 1459, 23028 }, dur = 1800 },
        { ids = { 6117, 7302, 168 }, dur = 1800 },
    },
    PRIEST = {
        { ids = { 1243, 21562 }, dur = 1800 },
        { ids = { 588 }, dur = 600 },
        { ids = { 14752, 27681 }, dur = 1800 },
        { ids = { 976, 27683 }, dur = 600 },
        { ids = { 15473 }, dur = 0 },
    },
    DRUID = {
        { ids = { 1126, 21849 }, dur = 1800 },
        { ids = { 467 }, dur = 600 },
    },
    PALADIN = {
        { ids = { 465, 7294, 19746, 20218, 19891, 19888, 19876 }, dur = 0 },
        { ids = { 20217, 19740, 19742, 1038, 19977, 25898, 25782, 25894, 25895, 25890 }, dur = 300 },
    },
    SHAMAN = { { ids = { 324, 408510 }, dur = 600 } },
    HUNTER = {
        { ids = { 13165, 13163, 20043, 5118, 13159, 13161, 415423 }, dur = 0 },
        { ids = { 19506, 1299346 }, dur = 1800 },
    },
    WARRIOR = { { ids = { 6673 }, dur = 120 } },
    ROGUE = {},
}

local CLASS_WEAPON_BUFFS = {
    WARLOCK = {
        { key = "Spellstone", dur = 1800, spells = { 2362, 1237152, 1237156, 1237159 }, items = { 5522, 13602, 13603 }, match = { "spellstone" } },
        { key = "Firestone",  dur = 1800, spells = { 6366, 758, 17945, 17947, 17949 },  items = { 1254, 13699, 13700, 13701 }, match = { "firestone" } },
    },
    SHAMAN = {
        { key = "Flametongue", dur = 1800, spells = { 8024, 8027, 8030, 16339, 16341, 16342, 461634 }, items = {}, match = { "flametongue" } },
        { key = "Rockbiter",   dur = 1800, spells = { 8017, 8018, 8019, 10399, 16314, 16315, 16316, 461635 }, items = {}, match = { "rockbiter" } },
        { key = "Frostbrand",  dur = 1800, spells = { 8033, 8038, 10456, 16355, 16356, 461633 }, items = {}, match = { "frostbrand" } },
        { key = "Windfury",    dur = 1800, spells = { 8232, 8235, 10486, 16362, 439431, 461636 }, items = {}, match = { "windfury" } },
    },
    ROGUE = {
        { key = "InstantPoison",     dur = 1800, spells = { 8679, 8686, 8688, 11338, 11339, 11340 }, items = { 6947, 6949, 6950, 8926, 8927, 8928 }, match = { "instant poison" } },
        { key = "DeadlyPoison",      dur = 1800, spells = { 2823, 2824, 11355, 11356, 25351 },       items = { 2892, 2893, 8984, 8985, 20844 },      match = { "deadly poison" } },
        { key = "WoundPoison",       dur = 1800, spells = { 13219, 13225, 13226, 13227 },            items = { 10918, 10920, 10921, 10922 },       match = { "wound poison" } },
        { key = "CripplingPoison",   dur = 1800, spells = { 3408, 11202 },                           items = { 3775, 3776 },                       match = { "crippling" } },
        { key = "MindNumbingPoison", dur = 1800, spells = { 5761, 8693, 11399 },                     items = { 5237, 6951, 9186 },                 match = { "mind-numbing", "mind numbing" } },
    },
}

local WEAPON_CREATE_SPELL_IDS = {
    [2362] = true, [17727] = true, [17728] = true, [28172] = true,
    [6366] = true, [17951] = true, [17952] = true, [17953] = true, [27250] = true,
}

local buffExpiryByGroup = {}
local buffCacheReady    = false
local weaponExpiryMH    = 0
local weaponExpiryOH    = 0
local weaponCacheReady  = false

local auraNamesScratch, auraIdsScratch, auraExpByIdScratch, auraExpByNameScratch = {}, {}, {}, {}
local auraScanResult = { names = auraNamesScratch, ids = auraIdsScratch, expById = auraExpByIdScratch, expByName = auraExpByNameScratch, count = 0 }

local function ScanPlayerAurasSafe()
    WipeTable(auraNamesScratch); WipeTable(auraIdsScratch); WipeTable(auraExpByIdScratch); WipeTable(auraExpByNameScratch)
    local hasHidden, readable = false, 0
    local function recExp(sid, key, rawExp)
        if not IsSecretValue(rawExp) and type(rawExp) == "number" then
            local exp = (rawExp == 0) and math.huge or rawExp
            if sid and (not auraExpByIdScratch[sid] or exp > auraExpByIdScratch[sid]) then auraExpByIdScratch[sid] = exp end
            if key and (not auraExpByNameScratch[key] or exp > auraExpByNameScratch[key]) then auraExpByNameScratch[key] = exp end
        end
    end
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 60 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok then hasHidden = true; break end
            if not aura then break end
            if IsSecretValue(aura) or type(aura) ~= "table" then
                hasHidden = true
            else
                local sidSec, nmSec = IsSecretValue(aura.spellId), IsSecretValue(aura.name)
                if sidSec or nmSec then hasHidden = true end
                local safeSid = (not sidSec and type(aura.spellId) == "number") and aura.spellId or nil
                if safeSid then
                    readable = readable + 1
                    auraIdsScratch[safeSid] = true
                    local key = NormalizeSpellName(GetSpellNameSafe(safeSid))
                    if key then auraNamesScratch[key] = true end
                    recExp(safeSid, key, aura.expirationTime)
                end
                if not nmSec and type(aura.name) == "string" and aura.name ~= "" then
                    local nKey = NormalizeSpellName(aura.name)
                    if nKey then auraNamesScratch[nKey] = true; recExp(safeSid, nKey, aura.expirationTime) end
                end
            end
        end
    end
    auraScanResult.count = readable
    return auraScanResult, hasHidden
end

local function GetGroupBuffExpiry(grp, auras)
    local now = GetTime()
    local fallback = (grp.dur == 0) and math.huge or (now + (grp.dur or 600))
    for i = 1, #grp.ids do
        local sid = grp.ids[i]
        if auras.ids[sid] then return true, auras.expById[sid] or fallback end
        local key = NormalizeSpellName(GetSpellNameSafe(sid))
        if key and auras.names[key] then return true, auras.expByName[key] or fallback end
        if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
            local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, sid)
            if ok and aura ~= nil and not IsSecretValue(aura) and type(aura) == "table" then
                local rawExp = aura.expirationTime
                if not IsSecretValue(rawExp) and type(rawExp) == "number" then
                    return true, (rawExp == 0) and math.huge or rawExp
                end
                return true, fallback
            end
        end
    end
    return false, 0
end

local function ClearMissingBuffGlows()
    if next(activeBuffButtons) == nil then return end
    for btn in pairs(activeBuffButtons) do RG:HideGlow(btn, BUFF_OVERLAY_ID) end
    WipeTable(activeBuffButtons)
end

local function ClearMissingWeaponGlows()
    if next(activeWeaponButtons) == nil then return end
    for btn in pairs(activeWeaponButtons) do RG:HideGlow(btn, WEAPON_BUFF_OVERLAY_ID) end
    WipeTable(activeWeaponButtons)
end

function RG:UpdateMissingBuffGlows(forceRedraw)
    local cfg = RG:EnsureDB()
    if (not cfg.enabled) or (not cfg.missingBuffs) then ClearMissingBuffGlows(); return end
    if (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) or (UnitOnTaxi and UnitOnTaxi("player")) or (IsMounted and IsMounted()) or (UnitInVehicle and UnitInVehicle("player")) then
        ClearMissingBuffGlows(); return
    end
    local classFile = GetPlayerClassFile()
    local groups = classFile and CLASS_BUFF_GROUPS[classFile]
    if not groups or #groups == 0 then ClearMissingBuffGlows(); return end

    local now = GetTime()
    local inCombat = (UnitAffectingCombat and UnitAffectingCombat("player")) or false
    local auras, hasHidden = ScanPlayerAurasSafe()
    local trustLive = (auras ~= nil) and (not inCombat) and (not hasHidden)
    if trustLive then
        buffCacheReady = true
        for g = 1, #groups do
            local isUp, exp = GetGroupBuffExpiry(groups[g], auras)
            buffExpiryByGroup[g] = isUp and exp or 0
        end
    elseif not buffCacheReady then
        ClearMissingBuffGlows(); return
    end

    local missing = nil
    for g = 1, #groups do
        local grp = groups[g]
        local condOk = true
        if grp.petOnly then condOk = (UnitExists and UnitExists("pet")) and (not (UnitIsDead and UnitIsDead("pet"))) or false
        elseif grp.swimOnly then condOk = (IsSwimming and IsSwimming()) or false end
        local isUp = false
        if trustLive then
            isUp = (buffExpiryByGroup[g] or 0) > now
        elseif auras and GetGroupBuffExpiry(grp, auras) then
            isUp = true
        else
            isUp = (buffExpiryByGroup[g] or 0) > now
        end
        if condOk and not isUp then
            if not missing then missing = {} end
            missing[#missing + 1] = grp
        end
    end
    if not missing then ClearMissingBuffGlows(); return end

    local desired = {}
    for m = 1, #missing do
        local grp = missing[m]
        for i = 1, #grp.ids do
            local sid = grp.ids[i]
            local btns = self:GetButtonsForSpell(sid)
            if btns and #btns > 0 then
                for b = 1, #btns do
                    local btn = btns[b]
                    if not ButtonHasActiveRotationGlow(btn) then desired[btn] = sid end
                end
                break
            end
        end
    end
    for btn in pairs(activeBuffButtons) do
        if not desired[btn] then self:HideGlow(btn, BUFF_OVERLAY_ID); activeBuffButtons[btn] = nil end
    end
    if next(desired) == nil then return end
    local br, bg, bb = RG:GetSmartColor("buff")
    local col = { br, bg, bb, GLOW_ALPHA }
    for btn, sid in pairs(desired) do
        local ov = btn._rgOverlays and btn._rgOverlays[BUFF_OVERLAY_ID]
        if forceRedraw or activeBuffButtons[btn] ~= sid or not (ov and ov:IsShown()) then
            self:ShowGlow(btn, BUFF_OVERLAY_ID, "buff", sid, col)
            activeBuffButtons[btn] = sid
        end
    end
end

local function IsWeaponEquipped(slotId)
    if not GetInventoryItemID then return false end
    local ok, itemId = pcall(GetInventoryItemID, "player", slotId)
    if not ok or IsSecretValue(itemId) or not itemId then return false end
    if slotId == 17 and C_Item and C_Item.GetItemInfoInstant then
        local okI, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, itemId)
        if okI and not IsSecretValue(classID) and type(classID) == "number" then return classID == 2 end
        return false
    end
    return true
end

local function ReadWeaponImbueState(isOffhand)
    local slotId = isOffhand and 17 or 16
    if not IsWeaponEquipped(slotId) then return false, true, 0 end
    if C_Item and C_Item.GetWeaponEnchantInfo and Enum and Enum.WeaponSlot and Enum.ItemEnchantType then
        local wSlot = isOffhand and Enum.WeaponSlot.OffHand or Enum.WeaponSlot.MainHand
        local ok, list = pcall(C_Item.GetWeaponEnchantInfo, wSlot)
        if ok and not IsSecretValue(list) and type(list) == "table" then
            local wanted = Enum.ItemEnchantType.Imbue
            for i = 1, #list do
                local e = list[i]
                if type(e) == "table" then
                    if IsSecretValue(e.enchantType) or IsSecretValue(e.hasEnchant) then return true, nil, 0 end
                    if e.enchantType == wanted and e.hasEnchant == true then
                        local rem = (not IsSecretValue(e.timeLeft) and type(e.timeLeft) == "number" and e.timeLeft > 0) and (e.timeLeft / 1000) or 999999
                        return true, true, rem
                    end
                end
            end
            return true, false, 0
        end
    end
    if type(legacyGetWeaponEnchantInfo) == "function" then
        local ok, hasMH, mhExp, _, _, hasOH, ohExp = pcall(legacyGetWeaponEnchantInfo)
        if ok then
            local has = isOffhand and hasOH or hasMH
            local exp = isOffhand and ohExp or mhExp
            if IsSecretValue(has) then return true, nil, 0 end
            if has then
                local rem = (not IsSecretValue(exp) and type(exp) == "number" and exp > 0) and (exp / 1000) or 999999
                return true, true, rem
            end
            return true, false, 0
        end
    end
    return true, nil, 0
end

local function MatchEntryTokens(text, entry)
    if type(text) ~= "string" or text == "" or not entry or not entry.match then return false end
    local low = string.lower(text)
    for j = 1, #entry.match do
        if string.find(low, entry.match[j], 1, true) then return true end
    end
    return false
end

function RG:UpdateMissingWeaponBuffGlows(forceRedraw)
    local cfg = RG:EnsureDB()
    if (not cfg.enabled) or (not cfg.weaponBuffs) then ClearMissingWeaponGlows(); return end
    if (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) or (UnitOnTaxi and UnitOnTaxi("player")) or (IsMounted and IsMounted()) or (UnitInVehicle and UnitInVehicle("player")) then
        ClearMissingWeaponGlows(); return
    end
    local classFile = GetPlayerClassFile()
    local entries = classFile and CLASS_WEAPON_BUFFS[classFile]
    if not entries or #entries == 0 then ClearMissingWeaponGlows(); return end

    local now = GetTime()
    local eqMH, hasMH, remMH = ReadWeaponImbueState(false)
    local needMH = false
    if not eqMH then weaponExpiryMH = 0
    elseif hasMH ~= nil then weaponCacheReady = true; weaponExpiryMH = hasMH and (now + remMH) or 0; needMH = (not hasMH) or (remMH <= WEAPON_REMAIN_WARN_SEC)
    elseif weaponCacheReady then needMH = (weaponExpiryMH <= now + WEAPON_REMAIN_WARN_SEC) end

    local needOH = false
    if classFile == "ROGUE" then
        local eqOH, hasOH, remOH = ReadWeaponImbueState(true)
        if not eqOH then weaponExpiryOH = 0
        elseif hasOH ~= nil then weaponCacheReady = true; weaponExpiryOH = hasOH and (now + remOH) or 0; needOH = (not hasOH) or (remOH <= WEAPON_REMAIN_WARN_SEC)
        elseif weaponCacheReady then needOH = (weaponExpiryOH <= now + WEAPON_REMAIN_WARN_SEC) end
    end
    if (not needMH) and (not needOH) then ClearMissingWeaponGlows(); return end

    local desired = {}
    for i = 1, #entries do
        local e = entries[i]
        if e.spells then
            for j = 1, #e.spells do
                local btns = self:GetButtonsForSpell(e.spells[j])
                for b = 1, #btns do
                    if not ButtonHasActiveRotationGlow(btns[b]) then desired[btns[b]] = e.spells[1] or true end
                end
            end
        end
        if e.items then
            for j = 1, #e.items do
                local btns = self.buttonsByItemId[e.items[j]]
                if btns then
                    for b = 1, #btns do
                        if not ButtonHasActiveRotationGlow(btns[b]) then desired[btns[b]] = (e.spells and e.spells[1]) or true end
                    end
                end
            end
        end
        if e.match and self.GetButtonsMatchingTokens then
            local btns = self:GetButtonsMatchingTokens(e.match, true)
            for b = 1, #btns do
                if not ButtonHasActiveRotationGlow(btns[b]) then desired[btns[b]] = (e.spells and e.spells[1]) or true end
            end
        end
    end

    for btn in pairs(activeWeaponButtons) do
        if not desired[btn] then self:HideGlow(btn, WEAPON_BUFF_OVERLAY_ID); activeWeaponButtons[btn] = nil end
    end
    if next(desired) == nil then return end
    local wr, wg, wb = RG:GetSmartColor("weapon")
    local col = { wr, wg, wb, GLOW_ALPHA }
    for btn, val in pairs(desired) do
        local sid = (type(val) == "number") and val or nil
        local ov = btn._rgOverlays and btn._rgOverlays[WEAPON_BUFF_OVERLAY_ID]
        if forceRedraw or activeWeaponButtons[btn] ~= val or not (ov and ov:IsShown()) then
            self:ShowGlow(btn, WEAPON_BUFF_OVERLAY_ID, "normal", sid, col)
            activeWeaponButtons[btn] = val
        end
    end
end

-- ============================================================================
-- Glow Engine Event Loop & Public API (_G.RotaGlowAPI)
-- ============================================================================
local auraTimer, buffTicker, rangeTicker = nil, nil, nil
function RG:InitGlowEngine()
    self:UpdateMissingBuffGlows()
    self:UpdateMissingWeaponBuffGlows()
    if not buffTicker and C_Timer and C_Timer.NewTicker then
        buffTicker = C_Timer.NewTicker(2.0, function()
            RG:UpdateMissingBuffGlows()
            RG:UpdateMissingWeaponBuffGlows()
        end)
    end
    if not rangeTicker and C_Timer and C_Timer.NewTicker then
        rangeTicker = C_Timer.NewTicker(0.20, function()
            RG:UpdateOutOfRangeStates()
        end)
    end
end

local geEv = CreateFrame("Frame")
if geEv.RegisterUnitEvent then
    geEv:RegisterUnitEvent("UNIT_AURA", "player")
    geEv:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    geEv:RegisterUnitEvent("UNIT_PET", "player")
    geEv:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
else
    geEv:RegisterEvent("UNIT_AURA")
    geEv:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    geEv:RegisterEvent("UNIT_PET")
    geEv:RegisterEvent("UNIT_INVENTORY_CHANGED")
end
geEv:RegisterEvent("PLAYER_DEAD")
geEv:RegisterEvent("PLAYER_ALIVE")
geEv:RegisterEvent("PLAYER_UNGHOST")
geEv:SetScript("OnEvent", function(_, event, arg1, _, arg3)
    if event == "UNIT_AURA" then
        if not auraTimer and C_Timer and C_Timer.NewTimer then
            auraTimer = C_Timer.NewTimer(0.15, function()
                auraTimer = nil
                RG:UpdateMissingBuffGlows()
            end)
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if arg1 == "player" and not IsSecretValue(arg3) and type(arg3) == "number" then
            local classFile = GetPlayerClassFile()
            local now = GetTime()
            local castName = NormalizeSpellName(GetSpellNameSafe(arg3))
            local groups = classFile and CLASS_BUFF_GROUPS[classFile]
            if groups then
                local hitAny = false
                for g = 1, #groups do
                    local grp = groups[g]
                    for i = 1, #grp.ids do
                        local sid = grp.ids[i]
                        if sid == arg3 or (castName and NormalizeSpellName(GetSpellNameSafe(sid)) == castName) then
                            buffExpiryByGroup[g] = (grp.dur == 0) and math.huge or (now + (grp.dur or 600))
                            buffCacheReady = true; hitAny = true; break
                        end
                    end
                end
                if hitAny then RG:UpdateMissingBuffGlows() end
            end
            local wEntries = classFile and CLASS_WEAPON_BUFFS[classFile]
            if wEntries and not WEAPON_CREATE_SPELL_IDS[arg3] then
                for i = 1, #wEntries do
                    local e = wEntries[i]
                    local hit = false
                    if e.spells then
                        for j = 1, #e.spells do if e.spells[j] == arg3 then hit = true; break end end
                    end
                    if (not hit) and castName and (not string.find(castName, "^create ")) and MatchEntryTokens(castName, e) then hit = true end
                    if hit then
                        local dur = e.dur or 1800
                        if classFile == "ROGUE" and IsWeaponEquipped(17) and weaponExpiryMH > now + WEAPON_REMAIN_WARN_SEC and weaponExpiryOH <= weaponExpiryMH then
                            weaponExpiryOH = now + dur
                        else
                            weaponExpiryMH = now + dur
                        end
                        weaponCacheReady = true
                        RG:UpdateMissingWeaponBuffGlows()
                        break
                    end
                end
            end
        end
    elseif event == "PLAYER_DEAD" then
        WipeTable(buffExpiryByGroup); buffCacheReady = false
        weaponExpiryMH = 0; weaponExpiryOH = 0; weaponCacheReady = false
        ClearMissingBuffGlows(); ClearMissingWeaponGlows()
    elseif event == "UNIT_INVENTORY_CHANGED" then
        RG:UpdateMissingWeaponBuffGlows()
    elseif event == "UNIT_PET" then
        RG:UpdateMissingBuffGlows()
    else
        RG:UpdateMissingBuffGlows()
        RG:UpdateMissingWeaponBuffGlows()
    end
end)

-- Public Developer API (_G.RotaGlowAPI)
local API_VERSION = 1
local PublicAPI = { version = API_VERSION, addonVersion = RG.version }

function PublicAPI:GetVersion() return API_VERSION, RG.version end
function PublicAPI:GetStyles()
    local out = {}
    for i = 1, #RG.STYLE_LIST do out[i] = RG.STYLE_LIST[i] end
    return out
end
function PublicAPI:GetSettings()
    local cfg = RG:EnsureDB()
    local colors = {}
    for k in pairs(RG.DEFAULT_SMART_COLORS) do
        local r, g, b = RG:GetSmartColor(k)
        colors[k] = { r, g, b }
    end
    return {
        enabled = cfg.enabled, style = cfg.style, scale = cfg.scale,
        colorMode = cfg.colorMode, smartColors = colors, startAnim = cfg.startAnim,
        shimmerOverlay = cfg.shimmerOverlay, enemyTargetOnly = cfg.enemyTargetOnly,
        missingBuffs = cfg.missingBuffs, weaponBuffs = cfg.weaponBuffs,
        rangeIndicator = cfg.rangeIndicator, showSecondary = cfg.showSecondary,
        interval = cfg.interval,
        disableBarGlow = cfg.disableBarGlow,
        combatOnly = cfg.combatOnly,
        cdOnlyMode = cfg.cdOnlyMode,
        showCooldowns = cfg.showCooldowns,
        showDefensives = cfg.showDefensives,
        showInterrupts = cfg.showInterrupts,
        showDispels = cfg.showDispels,
        showTrinkets = cfg.showTrinkets,
        showConsumables = cfg.showConsumables,
        forceSingleTarget = cfg.forceSingleTarget,
        forceTargetCount = cfg.forceTargetCount,
        hudEnabled = cfg.hudEnabled,
        hudLocked = cfg.hudLocked,
        hudSize = cfg.hudSize,
        hudShowNext = cfg.hudShowNext,
        hudQueueSize = cfg.hudQueueSize,
        bossOnlyCooldowns = cfg.bossOnlyCooldowns,
        hpThreshold = cfg.hpThreshold,
        manaThreshold = cfg.manaThreshold,
        paused = RG.paused and true or false,
        smartImmuneSkip = cfg.smartImmuneSkip,
        minimapShown = cfg.minimapShown,
        versionCheck = cfg.versionCheck,
        showSpellIdTooltip = cfg.showSpellIdTooltip,
    }
end
function PublicAPI:ResolveSmartColor(spellId, overlayType) return ComputeSmartColor(spellId, overlayType) end
function PublicAPI:RegisterActionButton(btn) return RG:RegisterActionButton(btn) end
function PublicAPI:ShowGlow(button, key, opts)
    if type(button) ~= "table" then return false end
    local extId = (key ~= nil and key ~= "") and ("ext:" .. tostring(key)) or "ext:default"
    local o = (type(opts) == "table") and opts or nil
    local spellId = o and tonumber(o.spellId) or nil
    local overlayType = o and o.overlayType or "normal"
    local forceColor = nil
    if o and type(o.color) == "table" then
        local c = o.color
        forceColor = { c.r or c[1] or 1, c.g or c[2] or 0.85, c.b or c[3] or 0.2, c.a or c[4] or GLOW_ALPHA }
    else
        local r, g, b, a = ComputeSmartColor(spellId, overlayType)
        forceColor = { r, g, b, a }
    end
    local overrides = nil
    if o and (o.style ~= nil or o.scale ~= nil or o.shimmer ~= nil or o.startFlash ~= nil or o.rangeCheck ~= nil) then
        overrides = { style = o.style, scale = o.scale, shimmer = o.shimmer, startFlash = o.startFlash, rangeCheck = o.rangeCheck }
    end
    RG:ShowGlow(button, extId, overlayType, spellId, forceColor, overrides)
    return true
end
function PublicAPI:HideGlow(button, key)
    if type(button) ~= "table" then return end
    local extId = (key ~= nil and key ~= "") and ("ext:" .. tostring(key)) or "ext:default"
    RG:HideGlow(button, extId)
end
function PublicAPI:HideAll(key)
    local targetId = (key ~= nil and key ~= "") and ("ext:" .. tostring(key)) or nil
    local toHide = {}
    for _, info in pairs(activeMap) do
        if type(info.id) == "string" and ((targetId and info.id == targetId) or (not targetId and string.sub(info.id, 1, 4) == "ext:")) then
            toHide[#toHide + 1] = info
        end
    end
    for i = 1, #toHide do RG:HideGlow(toHide[i].button, toHide[i].id) end
end
function PublicAPI:IsGlowing(button, key)
    if type(button) ~= "table" or not button._rgOverlays then return false end
    local extId = (key ~= nil and key ~= "") and ("ext:" .. tostring(key)) or "ext:default"
    local ov = button._rgOverlays[extId]
    return (ov and ov.IsShown and ov:IsShown()) and true or false
end
function PublicAPI:OpenOptions() if RG.OpenOptionsPanel then RG:OpenOptionsPanel() end end

_G.RotaGlowAPI = PublicAPI
