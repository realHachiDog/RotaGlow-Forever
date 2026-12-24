-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow - Core\HudFrame.lua
-- Clean-room floating single-icon rotation HUD with secondary side slots
-- Pure Lua 5.1 / WoW: Forever (16001) - Zero external libraries

local _, RG = ...

local IsSecretValue = RG.IsSecretValue
local WipeTable     = RG.WipeTable

local WHITE_TEX       = "Interface\\Buttons\\WHITE8x8"
local PLACEHOLDER_TEX = "Interface\\Icons\\INV_Misc_QuestionMark"
local HUD_OVERLAY_ID  = "_rg_hud_main"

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

local hudFrame          = nil
local lastMainSpellId   = nil
local lastNextUpSpellId = nil
local lastAfterSpellId  = nil
local lastModeBadge     = nil
local lastSideSig       = ""
local sortedScratch     = {}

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
        if okC and type(info) == "table" and not IsSecretValue(info.startTime) and not IsSecretValue(info.duration) then
            local st, dur = info.startTime or 0, info.duration or 0
            if dur > 0 then
                cdWidget:SetCooldown(st, dur)
                return
            end
        end
    elseif type(rawget(_G, "GetSpellCooldown")) == "function" then
        local okC, st, dur = pcall(rawget(_G, "GetSpellCooldown"), rankId)
        if okC and not IsSecretValue(st) and not IsSecretValue(dur) and (dur or 0) > 0 then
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

local function EnsureHudFrame()
    if hudFrame then return hudFrame end

    local f = CreateFrame("Frame", "RotaGlowHudFrame", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        local cfg = RG:EnsureDB()
        if not cfg.hudLocked then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local cfg = RG:EnsureDB()
        local point, _, _, x, y = self:GetPoint(1)
        if point then cfg.hudPoint = point end
        if type(x) == "number" then cfg.hudX = math.floor(x + 0.5) end
        if type(y) == "number" then cfg.hudY = math.floor(y + 0.5) end
    end)

    -- Drag header label (only shown while unlocked & idle or dragging)
    local L = RG.L or {}
    local dragLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dragLbl:SetPoint("BOTTOM", f, "TOP", 0, 6)
    dragLbl:SetText(L["HUD_DRAG_HINT"] or "|cffE5B842RotaGlow HUD|r |cff94A3B8(Drag)|r")
    dragLbl:Hide()
    f.dragLbl = dragLbl

    -- Main icon container (Frame, not Button, so locked HUD never intercepts clicks)
    local mainBtn = CreateFrame("Frame", nil, f, "BackdropTemplate")
    mainBtn:SetPoint("LEFT", f, "LEFT", 0, 0)
    mainBtn:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
    mainBtn:SetBackdropColor(0.05, 0.06, 0.09, 0.92)
    mainBtn:SetBackdropBorderColor(0.90, 0.72, 0.26, 0.85)

    local icon = mainBtn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", mainBtn, "TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", mainBtn, "BOTTOMRIGHT", -2, 2)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetTexture(PLACEHOLDER_TEX)
    mainBtn.icon = icon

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

    local poolBg = mainBtn:CreateTexture(nil, "OVERLAY", nil, 6)
    poolBg:SetPoint("LEFT", mainBtn, "LEFT", 2, 0)
    poolBg:SetPoint("RIGHT", mainBtn, "RIGHT", -2, 0)
    poolBg:SetHeight(16)
    poolBg:SetColorTexture(0.04, 0.06, 0.10, 0.86)
    poolBg:Hide()
    mainBtn.poolBg = poolBg

    local poolLbl = mainBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    poolLbl:SetPoint("CENTER", poolBg, "CENTER", 0, 0)
    poolLbl:SetTextColor(1.0, 0.82, 0.20)
    poolLbl:SetText(L["HUD_POOL_TAG"] or "POOL")
    poolLbl:Hide()
    mainBtn.poolLbl = poolLbl

    f.mainBtn = mainBtn

    -- 1+1 "Next Up" lookahead icon
    local nextBtn = CreateFrame("Frame", nil, f, "BackdropTemplate")
    nextBtn:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
    nextBtn:SetBackdropColor(0.05, 0.06, 0.09, 0.88)
    nextBtn:SetBackdropBorderColor(0.85, 0.68, 0.24, 0.85)
    local nIcon = nextBtn:CreateTexture(nil, "ARTWORK")
    nIcon:SetPoint("TOPLEFT", nextBtn, "TOPLEFT", 2, -2)
    nIcon:SetPoint("BOTTOMRIGHT", nextBtn, "BOTTOMRIGHT", -2, 2)
    nIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    nIcon:SetAlpha(0.90)
    nextBtn.icon = nIcon

    local nTag = nextBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nTag:SetPoint("BOTTOM", nextBtn, "BOTTOM", 0, 2)
    nTag:SetJustifyH("CENTER")
    if nTag.GetFont then
        local fp, _, ff = nTag:GetFont()
        if fp then nTag:SetFont(fp, 8, ff or "OUTLINE") end
    end
    nTag:SetTextColor(1.0, 0.85, 0.28)
    nTag:SetText(L["HUD_NEXT_TAG"] or "NEXT")
    nextBtn.tag = nTag
    nextBtn:Hide()
    f.nextBtn = nextBtn

    -- 1+2 "After" lookahead icon
    local afterBtn = CreateFrame("Frame", nil, f, "BackdropTemplate")
    afterBtn:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
    afterBtn:SetBackdropColor(0.05, 0.06, 0.09, 0.80)
    afterBtn:SetBackdropBorderColor(0.78, 0.62, 0.22, 0.78)
    local aIcon = afterBtn:CreateTexture(nil, "ARTWORK")
    aIcon:SetPoint("TOPLEFT", afterBtn, "TOPLEFT", 2, -2)
    aIcon:SetPoint("BOTTOMRIGHT", afterBtn, "BOTTOMRIGHT", -2, 2)
    aIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    aIcon:SetAlpha(0.78)
    afterBtn.icon = aIcon

    local aTag = afterBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    aTag:SetPoint("BOTTOM", afterBtn, "BOTTOM", 0, 2)
    aTag:SetJustifyH("CENTER")
    if aTag.GetFont then
        local fp, _, ff = aTag:GetFont()
        if fp then aTag:SetFont(fp, 8, ff or "OUTLINE") end
    end
    aTag:SetTextColor(0.92, 0.76, 0.30)
    aTag:SetText("+2")
    afterBtn.tag = aTag
    afterBtn:Hide()
    f.afterBtn = afterBtn

    -- Side secondary slots (interrupt -> defensive -> cooldown -> trinket -> consumable)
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
                if pcall(grp.AddButton, grp, nextBtn, { Icon = nextBtn.icon }) then
                    nextBtn:SetBackdrop(nil)
                end
                if pcall(grp.AddButton, grp, afterBtn, { Icon = afterBtn.icon }) then
                    afterBtn:SetBackdrop(nil)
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

function RG:RefreshHudLayout()
    local cfg = RG:EnsureDB()
    local f = EnsureHudFrame()
    local size = cfg.hudSize or 54
    local qSize = cfg.hudQueueSize or (cfg.hudShowNext == false and 1 or 2)
    local nextSize = math.max(24, math.floor(size * 0.72 + 0.5))
    local afterSize = math.max(20, math.floor(size * 0.60 + 0.5))
    local sideSize = math.max(22, math.floor(size * 0.65 + 0.5))
    local gap = 6
    local queueW = 0
    if qSize >= 2 then queueW = queueW + gap + nextSize end
    if qSize >= 3 then queueW = queueW + 5 + afterSize end
    local sideGap = (qSize >= 2) and 10 or gap
    local totalW = size + queueW + (cfg.hudShowSecondary and (sideGap + 3 * (sideSize + gap)) or 0)

    f:SetSize(totalW, size)
    f:ClearAllPoints()
    f:SetPoint(cfg.hudPoint or "CENTER", UIParent, cfg.hudPoint or "CENTER", cfg.hudX or 0, cfg.hudY or -140)
    f:EnableMouse(not cfg.hudLocked)

    f.mainBtn:SetSize(size, size)
    f.nextBtn:SetSize(nextSize, nextSize)
    f.nextBtn:ClearAllPoints()
    f.nextBtn:SetPoint("LEFT", f.mainBtn, "RIGHT", gap, 0)
    if qSize < 2 then
        f.nextBtn:Hide()
        lastNextUpSpellId = nil
    end

    f.afterBtn:SetSize(afterSize, afterSize)
    f.afterBtn:ClearAllPoints()
    f.afterBtn:SetPoint("LEFT", f.nextBtn, "RIGHT", 5, 0)
    if qSize < 3 then
        f.afterBtn:Hide()
        lastAfterSpellId = nil
    end

    for i = 1, 3 do
        local s = f.sideSlots[i]
        s:SetSize(sideSize, sideSize)
        s:ClearAllPoints()
        if i == 1 then
            if qSize >= 3 then
                s:SetPoint("LEFT", f.afterBtn, "RIGHT", 10, 0)
            elseif qSize >= 2 then
                s:SetPoint("LEFT", f.nextBtn, "RIGHT", 10, 0)
            else
                s:SetPoint("LEFT", f.mainBtn, "RIGHT", gap, 0)
            end
        else
            s:SetPoint("LEFT", f.sideSlots[i - 1], "RIGHT", gap, 0)
        end
        if not cfg.hudShowSecondary then
            s:Hide()
        end
    end

    local badgeTxt = ComputeModeBadge(cfg)
    f.mainBtn.badge:SetText(badgeTxt)
    lastModeBadge = badgeTxt

    if not cfg.enabled or not cfg.hudEnabled then
        RG:HideGlow(f.mainBtn, HUD_OVERLAY_ID)
        f.nextBtn:Hide()
        f.afterBtn:Hide()
        f.dragLbl:Hide()
        f:Hide()
        lastMainSpellId = nil
        lastNextUpSpellId = nil
        lastAfterSpellId = nil
        lastSideSig = ""
        return
    end

    if not cfg.hudLocked and not lastMainSpellId and lastSideSig == "" then
        f.mainBtn.icon:SetTexture(PLACEHOLDER_TEX)
        f.mainBtn.icon:SetAlpha(0.55)
        f.mainBtn.hotkey:SetText("")
        f.mainBtn.cd:Hide()
        f.dragLbl:Show()
        f:Show()
    elseif cfg.hudLocked then
        f.dragLbl:Hide()
        if not lastMainSpellId and lastSideSig == "" then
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

function RG:UpdateHudDisplay(nextSpellId, secondaryList, nextUpSpellId, afterSpellId, isPooling)
    local cfg = RG:EnsureDB()
    if not hudFrame and not cfg.hudEnabled then return end
    local created = (hudFrame == nil)
    local f = EnsureHudFrame()
    if created then self:RefreshHudLayout() end
    if not cfg.enabled or not cfg.hudEnabled then
        if f:IsShown() then
            self:HideGlow(f.mainBtn, HUD_OVERLAY_ID)
            f.mainBtn.poolBg:Hide()
            f.mainBtn.poolLbl:Hide()
            f.nextBtn:Hide()
            f.afterBtn:Hide()
            f.dragLbl:Hide()
            f:Hide()
            lastMainSpellId = nil
            lastNextUpSpellId = nil
            lastAfterSpellId = nil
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
    local hasMain  = (type(nextSpellId) == "number")
    local hasPool  = (isPooling == true) and (not cfg.cdOnlyMode)
    local hasNext  = (qSize >= 2) and (not cfg.cdOnlyMode) and (type(nextUpSpellId) == "number")
    local hasAfter = (qSize >= 3) and (not cfg.cdOnlyMode) and (type(afterSpellId) == "number")
    local hasAny   = hasMain or hasPool or (sideCount > 0)

    if not hasAny then
        if lastMainSpellId ~= nil then
            self:HideGlow(f.mainBtn, HUD_OVERLAY_ID)
            f.mainBtn.cd:Hide()
            f.mainBtn.hotkey:SetText("")
            lastMainSpellId = nil
        end
        f.mainBtn.poolBg:Hide()
        f.mainBtn.poolLbl:Hide()
        if lastNextUpSpellId ~= nil then
            f.nextBtn:Hide()
            lastNextUpSpellId = nil
        end
        if lastAfterSpellId ~= nil then
            f.afterBtn:Hide()
            lastAfterSpellId = nil
        end
        if lastSideSig ~= "" then
            for i = 1, 3 do f.sideSlots[i]:Hide() end
            lastSideSig = ""
        end
        if not cfg.hudLocked then
            f.mainBtn.icon:SetTexture(PLACEHOLDER_TEX)
            f.mainBtn.icon:SetAlpha(0.55)
            f.dragLbl:Show()
            f:Show()
        else
            f.dragLbl:Hide()
            f:Hide()
        end
        return
    end

    f:Show()
    f.dragLbl:SetShown(not cfg.hudLocked)

    if hasMain then
        local tex = RG.GetSpellTextureSafe(nextSpellId)
        f.mainBtn.icon:SetTexture(tex or PLACEHOLDER_TEX)
        f.mainBtn.icon:SetAlpha(hasPool and 0.72 or 1.0)
        local hk = RG.GetHotkeyForSpell and RG:GetHotkeyForSpell(nextSpellId) or nil
        f.mainBtn.hotkey:SetText(hk or "")
        ApplySpellCooldownToWidget(f.mainBtn.cd, nextSpellId)

        local ov = f.mainBtn._rgOverlays and f.mainBtn._rgOverlays[HUD_OVERLAY_ID]
        if lastMainSpellId ~= nextSpellId or not (ov and ov:IsShown()) then
            self:ShowGlow(f.mainBtn, HUD_OVERLAY_ID, "normal", nextSpellId)
            lastMainSpellId = nextSpellId
        end
    else
        if lastMainSpellId ~= nil then
            self:HideGlow(f.mainBtn, HUD_OVERLAY_ID)
            lastMainSpellId = nil
        end
        local poolTex = hasPool and RG.activeClass and RG.activeClass.starvedSpell and RG.GetSpellTextureSafe(RG.activeClass.starvedSpell) or nil
        f.mainBtn.icon:SetTexture(poolTex or PLACEHOLDER_TEX)
        f.mainBtn.icon:SetAlpha(hasPool and 0.62 or (cfg.cdOnlyMode and 0.35 or 0.50))
        f.mainBtn.hotkey:SetText("")
        f.mainBtn.cd:Hide()
    end

    f.mainBtn.poolBg:SetShown(hasPool)
    f.mainBtn.poolLbl:SetShown(hasPool)

    -- 1+1 Next Up slot
    if hasNext then
        if lastNextUpSpellId ~= nextUpSpellId or not f.nextBtn:IsShown() then
            local nTex = RG.GetSpellTextureSafe(nextUpSpellId)
            f.nextBtn.icon:SetTexture(nTex or PLACEHOLDER_TEX)
            f.nextBtn:Show()
            lastNextUpSpellId = nextUpSpellId
        end
    elseif lastNextUpSpellId ~= nil or f.nextBtn:IsShown() then
        f.nextBtn:Hide()
        lastNextUpSpellId = nil
    end

    -- 1+2 After slot
    if hasAfter then
        if lastAfterSpellId ~= afterSpellId or not f.afterBtn:IsShown() then
            local aTex = RG.GetSpellTextureSafe(afterSpellId)
            f.afterBtn.icon:SetTexture(aTex or PLACEHOLDER_TEX)
            f.afterBtn:Show()
            lastAfterSpellId = afterSpellId
        end
    elseif lastAfterSpellId ~= nil or f.afterBtn:IsShown() then
        f.afterBtn:Hide()
        lastAfterSpellId = nil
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
                slot.icon:SetTexture(tex or PLACEHOLDER_TEX)

                local cKey = KIND_COLOR_KEYS[req.kind] or "default"
                local r, g, b = RG:GetSmartColor(cKey)
                slot:SetBackdropBorderColor(r, g, b, 0.98)
                slot.tag:SetText(KIND_TAGS[req.kind] or "")
                slot.tag:SetTextColor(r, g, b)
                slot:Show()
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
