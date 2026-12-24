-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow - Core\HudFrame.lua
-- Clean-room floating rotation HUD: zero question marks, smooth GPU Fade-In/Out,
-- conveyor-belt Slide-In transitions, 1-5 icon queue, animated POOL bar & passive Masque
-- Pure Lua 5.1 / WoW: Forever (16001) - Zero bundled external libraries

local _, RG = ...

local WipeTable = RG.WipeTable

local WHITE_TEX      = "Interface\\Buttons\\WHITE8x8"
local STAR_TEX       = "Interface\\Cooldown\\star4"
local HUD_OVERLAY_ID = "_rg_hud_main"

local QUEUE_SCALES = { 0.74, 0.64, 0.56, 0.50 }
local QUEUE_ALPHAS = { 0.92, 0.82, 0.74, 0.66 }
local QUEUE_TAGS   = { "NEXT", "+2", "+3", "+4" }

local PRIORITY_ORDER = {
    interrupt  = 1,
    dispel     = 1.5,
    defensive  = 2,
    cooldown   = 3,
    trinket    = 4,
    consumable = 5,
}

local KIND_TAGS = {
    interrupt  = "INT",
    dispel     = "PURGE",
    defensive  = "DEF",
    cooldown   = "CD",
    trinket    = "TRK",
    consumable = "USE",
}

local KIND_COLOR_KEYS = {
    interrupt  = "interrupt",
    dispel     = "interrupt",
    defensive  = "buff",
    cooldown   = "cooldown",
    trinket    = "cooldown",
    consumable = "default",
}

local hudFrame        = nil
local isDraggingHud   = false
local lastDisplayId   = nil
local lastQueueIds    = {}
local lastModeBadge   = nil
local lastSideSig     = ""
local sortedScratch   = {}

local function PlayOneShot(grp)
    if not grp then return end
    if grp:IsPlaying() then grp:Stop() end
    grp:Play()
end

local function CreatePopAnim(frame, scalePeak, duration)
    local grp = frame:CreateAnimationGroup()
    if not grp then return nil end
    local s = grp:CreateAnimation("Scale")
    s:SetOrder(1)
    s:SetDuration(duration or 0.14)
    s:SetSmoothing("OUT")
    if s.SetScaleFrom then
        s:SetScaleFrom(scalePeak or 1.07, scalePeak or 1.07)
        s:SetScaleTo(1.0, 1.0)
    else
        s:SetScale(1.0, 1.0)
    end
    grp:SetLooping("NONE")
    return grp
end

local function CreateSlideInAnim(target, offsetX, offsetY, duration, fromAlpha, toAlpha)
    local grp = target:CreateAnimationGroup()
    if not grp then return nil end
    local dur = duration or 0.16
    local fa = fromAlpha or 0.35
    local ta = toAlpha or 1.0

    local t1 = grp:CreateAnimation("Translation")
    t1:SetOrder(1); t1:SetOffset(offsetX or 0, offsetY or 0); t1:SetDuration(0.001)
    local a1 = grp:CreateAnimation("Alpha")
    a1:SetOrder(1); a1:SetFromAlpha(fa); a1:SetToAlpha(fa); a1:SetDuration(0.001)

    local t2 = grp:CreateAnimation("Translation")
    t2:SetOrder(2); t2:SetOffset(-(offsetX or 0), -(offsetY or 0)); t2:SetDuration(dur); t2:SetSmoothing("OUT")
    local a2 = grp:CreateAnimation("Alpha")
    a2:SetOrder(2); a2:SetFromAlpha(fa); a2:SetToAlpha(ta); a2:SetDuration(dur); a2:SetSmoothing("OUT")

    grp:SetLooping("NONE")
    grp:SetScript("OnFinished", function() target:SetAlpha(ta) end)
    return grp
end

local function CreateFlashAnim(parent)
    local tex = parent:CreateTexture(nil, "OVERLAY", nil, 5)
    tex:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, -2)
    tex:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -2, 2)
    tex:SetTexture(WHITE_TEX)
    tex:SetBlendMode("ADD")
    tex:SetVertexColor(1.0, 0.90, 0.45, 0.0)
    tex:SetAlpha(0)

    local grp = tex:CreateAnimationGroup()
    if grp then
        local a = grp:CreateAnimation("Alpha")
        a:SetFromAlpha(0.42)
        a:SetToAlpha(0.0)
        a:SetDuration(0.18)
        a:SetSmoothing("OUT")
        grp:SetLooping("NONE")
        grp:SetScript("OnFinished", function() tex:SetAlpha(0) end)
    end
    return tex, grp
end

local function CreateUrgentPulse(frame, lowAlpha, highAlpha, halfDur)
    local grp = frame:CreateAnimationGroup()
    if not grp then return nil end
    local aOut = grp:CreateAnimation("Alpha")
    aOut:SetOrder(1); aOut:SetFromAlpha(highAlpha); aOut:SetToAlpha(lowAlpha); aOut:SetDuration(halfDur); aOut:SetSmoothing("IN_OUT")
    local aIn = grp:CreateAnimation("Alpha")
    aIn:SetOrder(2); aIn:SetFromAlpha(lowAlpha); aIn:SetToAlpha(highAlpha); aIn:SetDuration(halfDur); aIn:SetSmoothing("IN_OUT")
    grp:SetLooping("REPEAT")
    return grp
end

local function ShowHudSmooth(f)
    if f.hudHideAnim and f.hudHideAnim:IsPlaying() then
        f.hudHideAnim:Stop()
    end
    f._rgFadingOut = false
    if not f:IsShown() then
        f:SetAlpha(1.0)
        f:Show()
        PlayOneShot(f.hudShowAnim)
    elseif f:GetAlpha() < 0.99 and (not f.hudShowAnim or not f.hudShowAnim:IsPlaying()) then
        f:SetAlpha(1.0)
    end
end

local function HideHudSmooth(f)
    if f.hudShowAnim and f.hudShowAnim:IsPlaying() then
        f.hudShowAnim:Stop()
    end
    if not f:IsShown() or f._rgFadingOut then return end
    if f.hudHideAnim then
        f._rgFadingOut = true
        f.hudHideAnim:Play()
    else
        f:Hide()
    end
end

local function ApplySpellCooldownToWidget(cdWidget, spellId)
    if not cdWidget then return end
    if type(spellId) ~= "number" then
        cdWidget:Hide()
        return
    end
    local rankId = (RG.ResolveHighestRank and RG:ResolveHighestRank(spellId)) or spellId
    if C_Spell and C_Spell.GetSpellCooldownDuration and cdWidget.SetCooldownFromDurationObject then
        local okD, durObj = pcall(C_Spell.GetSpellCooldownDuration, rankId, false)
        if okD and durObj ~= nil then
            local okS = pcall(cdWidget.SetCooldownFromDurationObject, cdWidget, durObj)
            if okS then return end
        end
    end
    if C_Spell and C_Spell.GetSpellCooldown then
        local okC, info = pcall(C_Spell.GetSpellCooldown, rankId)
        if okC and type(info) == "table" and not RG.IsSecretValue(info.startTime) and not RG.IsSecretValue(info.duration) then
            local st, dur = info.startTime or 0, info.duration or 0
            if dur > 0 then
                cdWidget:SetCooldown(st, dur)
                return
            end
        end
    elseif type(rawget(_G, "GetSpellCooldown")) == "function" then
        local okC, st, dur = pcall(rawget(_G, "GetSpellCooldown"), rankId)
        if okC and not RG.IsSecretValue(st) and not RG.IsSecretValue(dur) and (dur or 0) > 0 then
            cdWidget:SetCooldown(st, dur)
            return
        end
    end
    cdWidget:Hide()
end

local function ComputeModeBadge(cfg)
    if RG.paused then return "PAUSED" end
    if cfg.cdOnlyMode then return "CD-ONLY" end
    if cfg.forceSingleTarget then return "ST" end
    if cfg.forceTargetCount and cfg.forceTargetCount > 0 then
        return "x" .. tostring(cfg.forceTargetCount)
    end
    return ""
end

local function CreateQueueSlot(parent, idx, labelText, targetAlpha)
    local slot = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    slot:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
    slot:SetBackdropColor(0.05, 0.06, 0.09, 0.88)
    slot:SetBackdropBorderColor(0.85, 0.68, 0.24, 0.72 + (idx == 1 and 0.14 or 0))

    local wrap = CreateFrame("Frame", nil, slot)
    wrap:SetPoint("TOPLEFT", slot, "TOPLEFT", 2, -2)
    wrap:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
    if wrap.SetClipsChildren then wrap:SetClipsChildren(true) end

    local icon = wrap:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    slot.icon = icon
    slot.iconWrap = wrap
    wrap:SetAlpha(targetAlpha)
    slot.targetAlpha = targetAlpha
    slot.slideAnim = CreateSlideInAnim(wrap, 12, 0, 0.16, 0.28, targetAlpha)

    local tag = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tag:SetPoint("BOTTOM", slot, "BOTTOM", 0, 2)
    tag:SetJustifyH("CENTER")
    if tag.GetFont then
        local fp, _, ff = tag:GetFont()
        if fp then tag:SetFont(fp, (idx == 1) and 8 or 7, ff or "OUTLINE") end
    end
    tag:SetTextColor(1.0, 0.85, 0.28)
    tag:SetText(labelText)
    slot.tag = tag

    slot:Hide()
    return slot
end

local function EnsureHudFrame()
    if hudFrame then return hudFrame end

    local L = RG.L or {}
    local f = CreateFrame("Frame", "RotaGlowHudFrame", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")

    -- Smooth GPU Fade-In (with gentle upward glide) & Fade-Out
    f.hudShowAnim = CreateSlideInAnim(f, 0, -6, 0.18, 0.0, 1.0)
    local hideGrp = f:CreateAnimationGroup()
    if hideGrp then
        local a = hideGrp:CreateAnimation("Alpha")
        a:SetFromAlpha(1.0); a:SetToAlpha(0.0); a:SetDuration(0.22); a:SetSmoothing("IN")
        hideGrp:SetLooping("NONE")
        hideGrp:SetScript("OnFinished", function()
            f._rgFadingOut = false
            f:Hide()
            f:SetAlpha(1.0)
        end)
    end
    f.hudHideAnim = hideGrp

    -- Drag header label (hidden nonstop; appears ONLY on hover/drag when unlocked)
    local dragLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dragLbl:SetPoint("BOTTOM", f, "TOP", 0, 6)
    dragLbl:SetText(L["HUD_DRAG_HINT"] or "|cffE5B842RotaGlow HUD|r |cff94A3B8(Drag)|r")
    dragLbl:Hide()
    f.dragLbl = dragLbl

    f:SetScript("OnEnter", function()
        if not RG:EnsureDB().hudLocked then
            dragLbl:Show()
            if f.mainBtn and f.mainBtn.idleLbl and f.mainBtn.idleLbl:IsShown() then
                f.mainBtn:SetAlpha(0.88)
            end
        end
    end)
    f:SetScript("OnLeave", function()
        if not isDraggingHud then
            dragLbl:Hide()
            if f.mainBtn and f.mainBtn.idleLbl and f.mainBtn.idleLbl:IsShown() then
                f.mainBtn:SetAlpha(0.45)
            end
        end
    end)
    f:SetScript("OnDragStart", function(self)
        local cfg = RG:EnsureDB()
        if not cfg.hudLocked then
            isDraggingHud = true
            dragLbl:Show()
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        isDraggingHud = false
        self:StopMovingOrSizing()
        dragLbl:Hide()
        local cfg = RG:EnsureDB()
        local point, _, _, x, y = self:GetPoint(1)
        if point then cfg.hudPoint = point end
        if type(x) == "number" then cfg.hudX = math.floor(x + 0.5) end
        if type(y) == "number" then cfg.hudY = math.floor(y + 0.5) end
    end)

    -- Main icon container (Frame, not Button, so locked HUD never intercepts clicks)
    local mainBtn = CreateFrame("Frame", nil, f, "BackdropTemplate")
    mainBtn:SetPoint("LEFT", f, "LEFT", 0, 0)
    mainBtn:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
    mainBtn:SetBackdropColor(0.05, 0.06, 0.09, 0.92)
    mainBtn:SetBackdropBorderColor(0.90, 0.72, 0.26, 0.85)

    -- Clipped icon wrapper for conveyor Slide-In transition
    local iconWrap = CreateFrame("Frame", nil, mainBtn)
    iconWrap:SetPoint("TOPLEFT", mainBtn, "TOPLEFT", 2, -2)
    iconWrap:SetPoint("BOTTOMRIGHT", mainBtn, "BOTTOMRIGHT", -2, 2)
    if iconWrap.SetClipsChildren then iconWrap:SetClipsChildren(true) end
    mainBtn.iconWrap = iconWrap

    local icon = iconWrap:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:Hide()
    mainBtn.icon = icon

    -- Clean obsidian/gold "RG" anchor monogram (replaces ugly question mark when unlocked & idle)
    local idleLbl = mainBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    idleLbl:SetPoint("CENTER", mainBtn, "CENTER", 0, 0)
    idleLbl:SetTextColor(0.95, 0.78, 0.28, 0.90)
    idleLbl:SetText("RG")
    idleLbl:Hide()
    mainBtn.idleLbl = idleLbl

    -- Gentle breathing alpha on main icon while pooling resources
    local iconPoolAnim = icon:CreateAnimationGroup()
    if iconPoolAnim then
        local a1 = iconPoolAnim:CreateAnimation("Alpha")
        a1:SetOrder(1); a1:SetFromAlpha(0.84); a1:SetToAlpha(0.50); a1:SetDuration(0.60); a1:SetSmoothing("IN_OUT")
        local a2 = iconPoolAnim:CreateAnimation("Alpha")
        a2:SetOrder(2); a2:SetFromAlpha(0.50); a2:SetToAlpha(0.84); a2:SetDuration(0.60); a2:SetSmoothing("IN_OUT")
        iconPoolAnim:SetLooping("REPEAT")
    end
    mainBtn.iconPoolAnim = iconPoolAnim

    mainBtn.slideAnim = CreateSlideInAnim(iconWrap, 16, 0, 0.16, 0.55, 1.0)
    local flashTex, flashAnim = CreateFlashAnim(mainBtn)
    mainBtn.flashTex = flashTex
    mainBtn.flashAnim = flashAnim
    mainBtn.popAnim = CreatePopAnim(mainBtn, 1.07, 0.14)

    local cd = CreateFrame("Cooldown", nil, mainBtn, "CooldownFrameTemplate")
    cd:SetPoint("TOPLEFT", mainBtn, "TOPLEFT", 2, -2)
    cd:SetPoint("BOTTOMRIGHT", mainBtn, "BOTTOMRIGHT", -2, 2)
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    cd:Hide()
    mainBtn.cd = cd

    local hk = mainBtn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    hk:SetPoint("TOPRIGHT", mainBtn, "TOPRIGHT", -3, -3)
    hk:SetJustifyH("RIGHT")
    hk:SetText("")
    mainBtn.hotkey = hk

    local badge = mainBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badge:SetPoint("TOP", mainBtn, "BOTTOM", 0, -3)
    badge:SetJustifyH("CENTER")
    badge:SetTextColor(1.0, 0.86, 0.28)
    badge:SetText("")
    mainBtn.badge = badge

    -- Upgraded animated POOL banner with live filling amber resource bar
    local poolFrame = CreateFrame("Frame", nil, mainBtn)
    poolFrame:SetPoint("BOTTOMLEFT", mainBtn, "BOTTOMLEFT", 2, 2)
    poolFrame:SetPoint("BOTTOMRIGHT", mainBtn, "BOTTOMRIGHT", -2, 2)
    poolFrame:SetHeight(19)
    poolFrame:SetFrameLevel(((mainBtn.GetFrameLevel and mainBtn:GetFrameLevel()) or 1) + 4)

    local pBg = poolFrame:CreateTexture(nil, "BACKGROUND")
    pBg:SetAllPoints()
    pBg:SetColorTexture(0.04, 0.06, 0.11, 0.92)

    local pGlow = poolFrame:CreateTexture(nil, "ARTWORK")
    pGlow:SetPoint("CENTER", poolFrame, "CENTER", 0, 1)
    pGlow:SetSize(60, 22)
    pGlow:SetTexture(STAR_TEX)
    pGlow:SetBlendMode("ADD")
    pGlow:SetVertexColor(1.0, 0.78, 0.20, 0.32)

    local pTop = poolFrame:CreateTexture(nil, "OVERLAY")
    pTop:SetPoint("TOPLEFT", poolFrame, "TOPLEFT", 0, 0)
    pTop:SetPoint("TOPRIGHT", poolFrame, "TOPRIGHT", 0, 0)
    pTop:SetHeight(1)
    pTop:SetColorTexture(1.00, 0.78, 0.22, 0.92)

    local pBarBg = poolFrame:CreateTexture(nil, "ARTWORK")
    pBarBg:SetPoint("BOTTOMLEFT", poolFrame, "BOTTOMLEFT", 0, 0)
    pBarBg:SetPoint("BOTTOMRIGHT", poolFrame, "BOTTOMRIGHT", 0, 0)
    pBarBg:SetHeight(3)
    pBarBg:SetColorTexture(0.18, 0.14, 0.06, 0.95)

    local poolFill = poolFrame:CreateTexture(nil, "OVERLAY")
    poolFill:SetPoint("BOTTOMLEFT", poolFrame, "BOTTOMLEFT", 0, 0)
    poolFill:SetHeight(3)
    poolFill:SetWidth(1)
    poolFill:SetColorTexture(1.00, 0.78, 0.18, 0.98)
    poolFrame.poolFill = poolFill

    local pLbl = poolFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pLbl:SetPoint("CENTER", poolFrame, "CENTER", 0, 1)
    pLbl:SetTextColor(1.00, 0.88, 0.34)
    pLbl:SetText(L["HUD_POOL_TAG"] or "POOL")

    local poolPulse = poolFrame:CreateAnimationGroup()
    if poolPulse then
        local a1 = poolPulse:CreateAnimation("Alpha")
        a1:SetOrder(1); a1:SetFromAlpha(1.0); a1:SetToAlpha(0.70); a1:SetDuration(0.55); a1:SetSmoothing("IN_OUT")
        local a2 = poolPulse:CreateAnimation("Alpha")
        a2:SetOrder(2); a2:SetFromAlpha(0.70); a2:SetToAlpha(1.0); a2:SetDuration(0.55); a2:SetSmoothing("IN_OUT")
        poolPulse:SetLooping("REPEAT")
        poolFrame:SetScript("OnShow", function() poolPulse:Play() end)
        poolFrame:SetScript("OnHide", function() poolPulse:Stop() end)
    end
    poolFrame:Hide()
    mainBtn.poolFrame = poolFrame

    f.mainBtn = mainBtn

    -- Unified 1..4 lookahead queue slots (total HUD queue 1..5 including main icon)
    f.queueSlots = {}
    for i = 1, 4 do
        local lbl = (i == 1) and (L["HUD_NEXT_TAG"] or "NEXT") or QUEUE_TAGS[i]
        f.queueSlots[i] = CreateQueueSlot(f, i, lbl, QUEUE_ALPHAS[i])
    end

    -- Side secondary slots (interrupt -> dispel -> defensive -> cooldown -> trinket -> consumable)
    f.sideSlots = {}
    for i = 1, 3 do
        local slot = CreateFrame("Frame", nil, f, "BackdropTemplate")
        slot:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 2 })
        slot:SetBackdropColor(0.05, 0.06, 0.09, 0.90)
        slot:SetBackdropBorderColor(1, 1, 1, 0.95)

        local stex = slot:CreateTexture(nil, "ARTWORK")
        stex:SetPoint("TOPLEFT", slot, "TOPLEFT", 2, -2)
        stex:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
        stex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        slot.icon = stex

        local tag = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tag:SetPoint("BOTTOM", slot, "BOTTOM", 0, 2)
        tag:SetJustifyH("CENTER")
        if tag.GetFont then
            local fontPath, _, fontFlags = tag:GetFont()
            if fontPath then tag:SetFont(fontPath, 9, fontFlags or "OUTLINE") end
        end
        tag:SetText("")
        slot.tag = tag

        slot.slideAnim = CreateSlideInAnim(slot, 0, -10, 0.16, 0.0, 1.0)
        slot.urgentAnim = CreateUrgentPulse(slot, 0.55, 1.0, 0.38)
        slot:SetScript("OnHide", function(self)
            if self.urgentAnim and self.urgentAnim:IsPlaying() then self.urgentAnim:Stop() end
            self:SetAlpha(1.0)
        end)

        slot:Hide()
        f.sideSlots[i] = slot
    end

    f:Hide()
    hudFrame = f

    -- Passive zero-library Masque skinning (auto-detects if user has Masque installed)
    local ls = rawget(_G, "LibStub")
    if type(ls) == "table" and type(ls.GetLibrary) == "function" then
        local okM, msq = pcall(ls.GetLibrary, ls, "Masque", true)
        if okM and type(msq) == "table" and type(msq.Group) == "function" then
            local okG, grp = pcall(msq.Group, msq, "RotaGlow", "Floating Spell HUD")
            if okG and type(grp) == "table" and type(grp.AddButton) == "function" then
                local skinned = false
                if pcall(grp.AddButton, grp, mainBtn, { Icon = mainBtn.icon, Cooldown = mainBtn.cd }) then
                    mainBtn:SetBackdrop(nil)
                    skinned = true
                end
                for i = 1, 4 do
                    if pcall(grp.AddButton, grp, f.queueSlots[i], { Icon = f.queueSlots[i].icon }) then
                        f.queueSlots[i]:SetBackdrop(nil)
                    end
                end
                for i = 1, 3 do
                    pcall(grp.AddButton, grp, f.sideSlots[i], { Icon = f.sideSlots[i].icon })
                end
                f.masqueGroup = skinned and grp or nil
            end
        end
    end

    return f
end

local function AnchorSideSlots(f, anchorFrame, gap)
    for i = 1, 3 do
        local s = f.sideSlots[i]
        s:ClearAllPoints()
        if i == 1 then
            if anchorFrame then
                s:SetPoint("LEFT", anchorFrame, "RIGHT", gap, 0)
            else
                s:SetPoint("LEFT", f, "LEFT", 0, 0)
            end
        else
            s:SetPoint("LEFT", f.sideSlots[i - 1], "RIGHT", 6, 0)
        end
    end
end

function RG:RefreshHudLayout()
    local cfg = RG:EnsureDB()
    local f = EnsureHudFrame()
    local size = cfg.hudSize or 54
    local qSize = cfg.hudQueueSize or 2
    local lookCount = math.max(0, math.min(4, qSize - 1))
    local sideSize = math.max(22, math.floor(size * 0.65 + 0.5))
    local gap = 6

    local queueW = 0
    local prevAnchor = f.mainBtn
    for i = 1, 4 do
        local qSlot = f.queueSlots[i]
        local qs = math.max(20, math.floor(size * QUEUE_SCALES[i] + 0.5))
        qSlot:SetSize(qs, qs)
        qSlot:ClearAllPoints()
        qSlot:SetPoint("LEFT", prevAnchor, "RIGHT", (i == 1) and gap or 5, 0)
        if i <= lookCount then
            queueW = queueW + ((i == 1) and gap or 5) + qs
            prevAnchor = qSlot
        else
            qSlot:Hide()
            lastQueueIds[i] = nil
        end
    end

    local sideGap = (lookCount > 0) and 10 or gap
    local totalW = size + queueW + (cfg.hudShowSecondary and (sideGap + 3 * (sideSize + gap)) or 0)

    f:SetSize(totalW, size)
    f:ClearAllPoints()
    f:SetPoint(cfg.hudPoint or "CENTER", UIParent, cfg.hudPoint or "CENTER", cfg.hudX or 0, cfg.hudY or -140)
    f:EnableMouse(not cfg.hudLocked)

    f.mainBtn:SetSize(size, size)
    for i = 1, 3 do
        f.sideSlots[i]:SetSize(sideSize, sideSize)
        if not cfg.hudShowSecondary then
            f.sideSlots[i]:Hide()
        end
    end
    AnchorSideSlots(f, prevAnchor, sideGap)

    local badgeTxt = ComputeModeBadge(cfg)
    f.mainBtn.badge:SetText(badgeTxt)
    lastModeBadge = badgeTxt
    f.dragLbl:Hide()

    if not cfg.enabled or not cfg.hudEnabled then
        RG:HideGlow(f.mainBtn, HUD_OVERLAY_ID)
        f.mainBtn.poolFrame:Hide()
        if f.mainBtn.iconPoolAnim and f.mainBtn.iconPoolAnim:IsPlaying() then f.mainBtn.iconPoolAnim:Stop() end
        for i = 1, 4 do f.queueSlots[i]:Hide() end
        f:Hide()
        f:SetAlpha(1.0)
        lastDisplayId = nil
        WipeTable(lastQueueIds)
        lastSideSig = ""
        return
    end

    if not cfg.hudLocked and not lastDisplayId and lastSideSig == "" then
        f.mainBtn:Show()
        f.mainBtn.icon:Hide()
        f.mainBtn.idleLbl:Show()
        f.mainBtn:SetAlpha(0.45)
        f.mainBtn.hotkey:SetText("")
        f.mainBtn.cd:Hide()
        f:SetAlpha(1.0)
        f:Show()
    elseif cfg.hudLocked then
        if not lastDisplayId and lastSideSig == "" then
            f:Hide()
        end
    end
end

function RG:ResetHudPosition()
    local cfg = RG:EnsureDB()
    cfg.hudPoint = RG.DEFAULTS.hudPoint
    cfg.hudX = RG.DEFAULTS.hudX
    cfg.hudY = RG.DEFAULTS.hudY
    self:RefreshHudLayout()
end

local function CompareSidePriority(a, b)
    local pa = PRIORITY_ORDER[a.kind] or 99
    local pb = PRIORITY_ORDER[b.kind] or 99
    return pa < pb
end

function RG:UpdateHudDisplay(nextSpellId, secondaryList, queueList, isPooling, poolSpellId, poolPct)
    local cfg = RG:EnsureDB()
    if not hudFrame and not cfg.hudEnabled then return end
    local created = (hudFrame == nil)
    local f = EnsureHudFrame()
    if created then self:RefreshHudLayout() end

    if not cfg.enabled or not cfg.hudEnabled then
        if f:IsShown() then
            self:HideGlow(f.mainBtn, HUD_OVERLAY_ID)
            f.mainBtn.poolFrame:Hide()
            if f.mainBtn.iconPoolAnim and f.mainBtn.iconPoolAnim:IsPlaying() then f.mainBtn.iconPoolAnim:Stop() end
            for i = 1, 4 do f.queueSlots[i]:Hide() end
            f.dragLbl:Hide()
            HideHudSmooth(f)
            lastDisplayId = nil
            WipeTable(lastQueueIds)
            lastSideSig = ""
        end
        return
    end

    local badgeTxt = ComputeModeBadge(cfg)
    if badgeTxt ~= lastModeBadge then
        f.mainBtn.badge:SetText(badgeTxt)
        lastModeBadge = badgeTxt
    end

    -- Collect & prioritize secondary icons (up to 3)
    WipeTable(sortedScratch)
    local sideCount = 0
    if cfg.hudShowSecondary and type(secondaryList) == "table" and #secondaryList > 0 then
        for i = 1, #secondaryList do
            local req = secondaryList[i]
            if req and (type(req.spellId) == "number" or type(req.itemId) == "number") then
                if not (nextSpellId and req.spellId == nextSpellId) then
                    sortedScratch[#sortedScratch + 1] = req
                end
            end
        end
        if #sortedScratch > 1 then
            table.sort(sortedScratch, CompareSidePriority)
        end
        sideCount = math.min(3, #sortedScratch)
    end

    local sig = ""
    for i = 1, sideCount do
        local req = sortedScratch[i]
        sig = sig .. req.kind .. ":" .. tostring(req.itemId or req.spellId or 0) .. ","
    end

    local qSize = cfg.hudQueueSize or 2
    local lookCount = (not cfg.cdOnlyMode) and math.max(0, math.min(4, qSize - 1)) or 0
    local hasMain = (type(nextSpellId) == "number")
    local hasPool = (isPooling == true) and (not cfg.cdOnlyMode)
    local displaySpellId = hasMain and nextSpellId or (hasPool and poolSpellId or nil)
    local hasDisplay = (type(displaySpellId) == "number")
    local hasAny = hasDisplay or hasPool or (sideCount > 0)

    if not hasAny then
        if lastDisplayId ~= nil then
            self:HideGlow(f.mainBtn, HUD_OVERLAY_ID)
            f.mainBtn.cd:Hide()
            f.mainBtn.hotkey:SetText("")
            lastDisplayId = nil
        end
        f.mainBtn.poolFrame:Hide()
        if f.mainBtn.iconPoolAnim and f.mainBtn.iconPoolAnim:IsPlaying() then f.mainBtn.iconPoolAnim:Stop() end
        for i = 1, 4 do
            f.queueSlots[i]:Hide()
            lastQueueIds[i] = nil
        end
        if lastSideSig ~= "" then
            for i = 1, 3 do f.sideSlots[i]:Hide() end
            lastSideSig = ""
        end
        if not cfg.hudLocked then
            f.mainBtn:Show()
            f.mainBtn.icon:Hide()
            f.mainBtn.idleLbl:Show()
            f.mainBtn:SetAlpha(isDraggingHud and 0.88 or 0.45)
            ShowHudSmooth(f)
        else
            f.dragLbl:Hide()
            HideHudSmooth(f)
        end
        return
    end

    ShowHudSmooth(f)

    -- In CD-Only mode with active side alerts and no main spell, collapse mainBtn completely
    local collapseMain = cfg.cdOnlyMode and (not hasDisplay) and (sideCount > 0)
    if collapseMain then
        f.mainBtn:Hide()
        self:HideGlow(f.mainBtn, HUD_OVERLAY_ID)
        AnchorSideSlots(f, nil, 6)
    else
        f.mainBtn:Show()
        f.mainBtn:SetAlpha(1.0)
        local lastAnchor = f.mainBtn
        for i = 1, lookCount do
            if queueList and type(queueList[i]) == "number" then
                lastAnchor = f.queueSlots[i]
            end
        end
        AnchorSideSlots(f, lastAnchor, (lastAnchor == f.mainBtn) and 6 or 10)
    end

    if hasDisplay and not collapseMain then
        local changed = (lastDisplayId ~= displaySpellId)
        local tex = RG.GetSpellTextureSafe(displaySpellId)
        if tex then
            f.mainBtn.icon:SetTexture(tex)
            f.mainBtn.icon:Show()
            f.mainBtn.idleLbl:Hide()
        else
            f.mainBtn.icon:Hide()
            f.mainBtn.idleLbl:Show()
        end
        if not hasPool then
            f.mainBtn.icon:SetAlpha(1.0)
        end

        local hk = hasMain and RG.GetHotkeyForSpell and RG:GetHotkeyForSpell(displaySpellId) or nil
        f.mainBtn.hotkey:SetText(hk or "")
        if hasMain then
            ApplySpellCooldownToWidget(f.mainBtn.cd, displaySpellId)
            local ov = f.mainBtn._rgOverlays and f.mainBtn._rgOverlays[HUD_OVERLAY_ID]
            if changed or not (ov and ov:IsShown()) then
                self:ShowGlow(f.mainBtn, HUD_OVERLAY_ID, "normal", displaySpellId)
            end
        else
            self:HideGlow(f.mainBtn, HUD_OVERLAY_ID)
            f.mainBtn.cd:Hide()
        end

        if changed then
            PlayOneShot(f.mainBtn.slideAnim)
            PlayOneShot(f.mainBtn.popAnim)
            if hasMain then PlayOneShot(f.mainBtn.flashAnim) end
            lastDisplayId = displaySpellId
        end
    elseif not collapseMain then
        if lastDisplayId ~= nil then
            self:HideGlow(f.mainBtn, HUD_OVERLAY_ID)
            lastDisplayId = nil
        end
        f.mainBtn.icon:Hide()
        f.mainBtn.idleLbl:Show()
        f.mainBtn:SetAlpha(hasPool and 0.85 or 0.45)
        f.mainBtn.hotkey:SetText("")
        f.mainBtn.cd:Hide()
    end

    -- Animated POOL banner + live filling amber resource bar
    if hasPool and not collapseMain then
        if not f.mainBtn.poolFrame:IsShown() then f.mainBtn.poolFrame:Show() end
        if f.mainBtn.iconPoolAnim and not f.mainBtn.iconPoolAnim:IsPlaying() then f.mainBtn.iconPoolAnim:Play() end
        local innerW = math.max(10, (cfg.hudSize or 54) - 4)
        local pct = math.max(0.05, math.min(1.0, tonumber(poolPct) or 0))
        f.mainBtn.poolFrame.poolFill:SetWidth(math.max(1, innerW * pct))
    else
        if f.mainBtn.poolFrame:IsShown() then f.mainBtn.poolFrame:Hide() end
        if f.mainBtn.iconPoolAnim and f.mainBtn.iconPoolAnim:IsPlaying() then f.mainBtn.iconPoolAnim:Stop() end
    end

    -- Unified 1..4 conveyor queue slots
    for i = 1, 4 do
        local qSlot = f.queueSlots[i]
        local qId = (i <= lookCount and type(queueList) == "table" and type(queueList[i]) == "number") and queueList[i] or nil
        if qId then
            if lastQueueIds[i] ~= qId or not qSlot:IsShown() then
                local qTex = RG.GetSpellTextureSafe(qId)
                if qTex then
                    qSlot.icon:SetTexture(qTex)
                    qSlot:Show()
                    PlayOneShot(qSlot.slideAnim)
                    lastQueueIds[i] = qId
                else
                    qSlot:Hide()
                    lastQueueIds[i] = nil
                end
            end
        elseif lastQueueIds[i] ~= nil or qSlot:IsShown() then
            qSlot:Hide()
            lastQueueIds[i] = nil
        end
    end

    if sig ~= lastSideSig then
        lastSideSig = sig
        for i = 1, 3 do
            local slot = f.sideSlots[i]
            if i <= sideCount then
                local req = sortedScratch[i]
                local tex = nil
                if req.itemId then tex = RG.GetItemTextureSafe(req.itemId) end
                if not tex and req.spellId then tex = RG.GetSpellTextureSafe(req.spellId) end
                if tex then slot.icon:SetTexture(tex) end

                local cKey = KIND_COLOR_KEYS[req.kind] or "default"
                local r, g, b = RG:GetSmartColor(cKey)
                slot:SetBackdropBorderColor(r, g, b, 0.98)
                slot.tag:SetText(KIND_TAGS[req.kind] or "")
                slot.tag:SetTextColor(r, g, b)

                local wasShown = slot:IsShown()
                slot:Show()
                if not wasShown then
                    PlayOneShot(slot.slideAnim)
                end

                if req.kind == "interrupt" or req.kind == "dispel" then
                    if slot.urgentAnim and not slot.urgentAnim:IsPlaying() then
                        slot.urgentAnim:Play()
                    end
                else
                    if slot.urgentAnim and slot.urgentAnim:IsPlaying() then
                        slot.urgentAnim:Stop()
                    end
                    slot:SetAlpha(1.0)
                end
            else
                slot:Hide()
            end
        end
    end
end

function RG:InitHudFrame()
    EnsureHudFrame()
    self:RefreshHudLayout()
end
