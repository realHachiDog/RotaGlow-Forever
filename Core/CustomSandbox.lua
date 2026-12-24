-- RotaGlow - Core\CustomSandbox.lua
-- Clean-room sandboxed Custom Rotation editor with pure-Lua Import/Export (RG1:...)
-- Strict whitelist environment (no _G, no dangerous WoW APIs).
-- Zero external libraries - WoW: Forever (16001)

local _, RG = ...

local compiledCache = {} -- [code] = { fn = fn, err = err }
local editorFrame   = nil
local modalFrame    = nil

-- Pure-Lua hex encoding/decoding for safe chat/Discord sharing (RG1:<class>:<spec>:<nameHex>:<codeHex>:<chk>)
local function ToHex(str)
    if type(str) ~= "string" then return "" end
    return (string.gsub(str, ".", function(c)
        return string.format("%02x", string.byte(c))
    end))
end

local function FromHex(hex)
    if type(hex) ~= "string" or (#hex % 2) ~= 0 then return nil end
    local ok, out = pcall(string.gsub, hex, "%x%x", function(pair)
        return string.char(tonumber(pair, 16))
    end)
    return ok and out or nil
end

local function SimpleChecksum(str)
    local sum = 0
    for i = 1, #str do
        sum = (sum * 31 + string.byte(str, i)) % 65536
    end
    return string.format("%04x", sum)
end

-- Strict whitelist sandbox environment (no _G fallthrough!)
local function BuildSandboxEnv()
    local ctx = RG.FormulaContext or {}
    local safeSpell = {}
    if C_Spell then
        safeSpell.GetSpellName = C_Spell.GetSpellName
        safeSpell.GetSpellInfo = C_Spell.GetSpellInfo
        safeSpell.IsSpellUsable = C_Spell.IsSpellUsable
        safeSpell.IsSpellHelpful = C_Spell.IsSpellHelpful
        safeSpell.IsSpellHarmful = C_Spell.IsSpellHarmful
        safeSpell.GetSpellBaseCooldown = C_Spell.GetSpellBaseCooldown
    end
    return {
        -- Safe Lua standard helpers
        math     = math,
        string   = string,
        table    = table,
        tonumber = tonumber,
        tostring = tostring,
        type     = type,
        pairs    = pairs,
        ipairs   = ipairs,
        next     = next,
        select   = select,
        unpack   = unpack,
        max      = math.max,
        min      = math.min,
        floor    = math.floor,
        ceil     = math.ceil,
        abs      = math.abs,
        -- Safe read-only WoW combat queries
        GetTime             = GetTime,
        UnitExists          = UnitExists,
        UnitIsDead          = UnitIsDead,
        UnitCanAttack       = UnitCanAttack,
        UnitAffectingCombat = UnitAffectingCombat,
        UnitHealth          = UnitHealth,
        UnitHealthMax       = UnitHealthMax,
        UnitPower           = UnitPower,
        UnitPowerMax        = UnitPowerMax,
        GetShapeshiftForm   = GetShapeshiftForm,
        IsStealthed         = IsStealthed,
        IsMounted           = IsMounted,
        IsSwimming          = IsSwimming,
        C_Spell             = safeSpell,
        -- Rotation helper contexts (supports both RotaGlow & MaxDps-style formulas)
        ctx      = ctx,
        RotaGlow = ctx,
        MaxDps   = ctx,
    }
end

function RG:CompileCustomRotation(code)
    if type(code) ~= "string" then
        return nil, "Code must be a string."
    end
    local trimmed = string.gsub(code, "^%s+", "")
    if trimmed == "" then
        return nil, "Rotation code is empty."
    end
    local cached = compiledCache[code]
    if cached then return cached.fn, cached.err end

    local source
    if string.match(trimmed, "^function%s*%(") then
        source = "return " .. trimmed
    else
        source = "return function(ctx)\n" .. code .. "\nend"
    end

    local loader, compileErr = loadstring(source, "RotaGlowCustom")
    if not loader then
        compiledCache[code] = { fn = nil, err = compileErr }
        return nil, compileErr
    end

    local env = BuildSandboxEnv()
    if type(setfenv) == "function" then
        setfenv(loader, env)
    end
    local ok, fnOrErr = pcall(loader)
    if not ok or type(fnOrErr) ~= "function" then
        local msg = ok and "Rotation must return a function." or tostring(fnOrErr)
        compiledCache[code] = { fn = nil, err = msg }
        return nil, msg
    end
    if type(setfenv) == "function" then
        setfenv(fnOrErr, env)
    end
    compiledCache[code] = { fn = fnOrErr, err = nil }
    return fnOrErr, nil
end

local function EnsureCustomTable()
    local db = RG:EnsureDB()
    if type(db.customRotations) ~= "table" then
        db.customRotations = {}
    end
    return db.customRotations
end

function RG:GetCustomRotationEntry(classFile, specIdx)
    if not classFile or not specIdx then return nil end
    local root = EnsureCustomTable()
    local cls = root[classFile]
    return cls and cls[specIdx] or nil
end

function RG:SetCustomRotationEntry(classFile, specIdx, enabled, name, code)
    if not classFile or not specIdx then return false, "Unknown class/spec." end
    local fn, err = nil, nil
    if enabled or (type(code) == "string" and string.gsub(code, "%s+", "") ~= "") then
        fn, err = self:CompileCustomRotation(code or "")
        if enabled and not fn then
            return false, err
        end
    end
    local root = EnsureCustomTable()
    if type(root[classFile]) ~= "table" then root[classFile] = {} end
    root[classFile][specIdx] = {
        enabled = enabled and true or false,
        name    = (type(name) == "string" and name ~= "") and name or "Custom Rotation",
        code    = tostring(code or ""),
    }
    if self.EvaluateRotation then self:EvaluateRotation() end
    if self.RefreshOptionsPanel then self:RefreshOptionsPanel() end
    return true, err
end

function RG:GetActiveCustomRotation(classFile, specIdx)
    local entry = self:GetCustomRotationEntry(classFile, specIdx)
    if not entry or not entry.enabled or type(entry.code) ~= "string" then
        return nil
    end
    local fn = self:CompileCustomRotation(entry.code)
    return fn
end

function RG:ExportCustomRotation(classFile, specIdx)
    local entry = self:GetCustomRotationEntry(classFile, specIdx)
    if not entry or type(entry.code) ~= "string" or entry.code == "" then
        return nil, "No custom rotation saved for this spec."
    end
    local body = "RG1:" .. tostring(classFile) .. ":" .. tostring(specIdx) .. ":" .. ToHex(entry.name or "Custom") .. ":" .. ToHex(entry.code)
    return body .. ":" .. SimpleChecksum(body), nil
end

function RG:ImportCustomRotation(str)
    if type(str) ~= "string" then return false, "Paste a valid RG1:... string." end
    local clean = string.gsub(str, "%s+", "")
    local body, chk = string.match(clean, "^(RG1:[^:]+:%d+:%x*:%x+):(%x%x%x%x)$")
    if not body or not chk then
        return false, "Invalid import format (expected RG1:...)."
    end
    if SimpleChecksum(body) ~= string.lower(chk) then
        return false, "Checksum mismatch — string is incomplete or corrupted."
    end
    local cls, specStr, nameHex, codeHex = string.match(body, "^RG1:([^:]+):(%d+):(%x*):(%x+)$")
    local specIdx = tonumber(specStr)
    local name = (nameHex ~= "" and FromHex(nameHex)) or "Imported Rotation"
    local code = FromHex(codeHex)
    if not cls or not specIdx or not code then
        return false, "Failed to decode import payload."
    end
    local fn, err = self:CompileCustomRotation(code)
    if not fn then
        return false, "Compile error: " .. tostring(err)
    end
    local ok, saveErr = self:SetCustomRotationEntry(cls, specIdx, true, name, code)
    if not ok then
        return false, saveErr
    end
    return true, cls .. " / Spec " .. tostring(specIdx) .. " (" .. name .. ")"
end

local DEFAULT_TEMPLATE = [[function(ctx)
    -- Return a spell ID to highlight, or nil for no highlight.
    -- Both ctx.Method() and MaxDps.Method() work inside this sandbox!
    --
    -- Examples:
    --   if ctx.Power("mana", true) < 15 then ctx.GlowDefensive(1454, true) end
    --   if not ctx.IsTrackedAuraActive(172) and not ctx.IsSpellOnCooldown(172, true) then
    --       return 172 -- Corruption
    --   end
    --   if ctx.SmartAoe() > 2 and not ctx.IsSpellOnCooldown(5740, true) then
    --       return 5740 -- Rain of Fire
    --   end
    --   if not ctx.IsSpellOnCooldown(686, true) then
    --       return 686 -- Shadow Bolt
    --   end
    return nil
end]]

local WHITE_TEX = "Interface\\Buttons\\WHITE8x8"

local function OpenTransferModal(mode, initialText, onConfirm)
    if not modalFrame then
        local m = CreateFrame("Frame", "RotaGlowCustomModal", UIParent, "BackdropTemplate")
        m:SetSize(460, 220)
        m:SetPoint("CENTER")
        m:SetFrameStrata("FULLSCREEN_DIALOG")
        m:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
        m:SetBackdropColor(0.06, 0.08, 0.12, 0.98)
        m:SetBackdropBorderColor(0.90, 0.72, 0.26, 0.90)
        m:EnableMouse(true)

        local title = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 14, -12)
        m.title = title

        local closeBtn = CreateFrame("Button", nil, m, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)

        local scroll = CreateFrame("ScrollFrame", nil, m, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 14, -36)
        scroll:SetPoint("BOTTOMRIGHT", -34, 46)

        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(true)
        box:SetFontObject("ChatFontSmall")
        box:SetWidth(406)
        box:SetScript("OnEscapePressed", function() m:Hide() end)
        scroll:SetScrollChild(box)
        m.box = box

        local okBtn = CreateFrame("Button", nil, m, "UIPanelButtonTemplate")
        okBtn:SetSize(120, 24)
        okBtn:SetPoint("BOTTOMRIGHT", -14, 12)
        m.okBtn = okBtn

        local cancelBtn = CreateFrame("Button", nil, m, "UIPanelButtonTemplate")
        cancelBtn:SetSize(90, 24)
        cancelBtn:SetPoint("RIGHT", okBtn, "LEFT", -8, 0)
        cancelBtn:SetText("Close")
        cancelBtn:SetScript("OnClick", function() m:Hide() end)

        if UISpecialFrames then
            UISpecialFrames[#UISpecialFrames + 1] = "RotaGlowCustomModal"
        end
        modalFrame = m
    end

    if mode == "export" then
        modalFrame.title:SetText("|cffE5B842Export Rotation String|r  |cff94A3B8(Ctrl+C to copy)|r")
        modalFrame.okBtn:SetText("Select All")
        modalFrame.okBtn:SetScript("OnClick", function()
            modalFrame.box:SetFocus()
            modalFrame.box:HighlightText()
        end)
    else
        modalFrame.title:SetText("|cffE5B842Import Rotation String|r  |cff94A3B8(Paste RG1:... below)|r")
        modalFrame.okBtn:SetText("Import")
        modalFrame.okBtn:SetScript("OnClick", function()
            if onConfirm then onConfirm(modalFrame.box:GetText() or "") end
        end)
    end
    modalFrame.box:SetText(initialText or "")
    modalFrame:Show()
    modalFrame.box:SetFocus()
    if mode == "export" then
        modalFrame.box:HighlightText()
    end
end

local function RefreshEditor()
    if not editorFrame then return end
    local cf = RG.GetPlayerClassFile() or "UNKNOWN"
    local specIdx, specName = RG:GetActiveSpecInfo()
    editorFrame.classBadge:SetText("|cffE5B842" .. cf .. "|r  |cff94A3B8— " .. specName .. " (Spec " .. tostring(specIdx) .. ")|r")

    local entry = RG:GetCustomRotationEntry(cf, specIdx)
    editorFrame.enableCB:SetChecked(entry and entry.enabled and true or false)
    editorFrame.codeBox:SetText((entry and entry.code ~= "") and entry.code or DEFAULT_TEMPLATE)
    if entry and entry.enabled then
        local fn, err = RG:CompileCustomRotation(entry.code or "")
        if fn then
            editorFrame.status:SetText("|cff38D975Custom rotation active (Compiled OK).|r")
        else
            editorFrame.status:SetText("|cffF56565Error:|r " .. tostring(err))
        end
    else
        editorFrame.status:SetText("|cff94A3B8Using built-in class module.|r")
    end
end

function RG:OpenCustomEditor()
    if not editorFrame then
        local f = CreateFrame("Frame", "RotaGlowCustomEditor", UIParent, "BackdropTemplate")
        f:SetSize(580, 450)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
        f:SetBackdropColor(0.05, 0.07, 0.11, 0.97)
        f:SetBackdropBorderColor(0.90, 0.72, 0.26, 0.85)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -14)
        title:SetText("|cffE5B842RotaGlow|r — Custom Rotation Editor")

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)

        local badge = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        badge:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        f.classBadge = badge

        local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -56)
        local cbLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cbLbl:SetPoint("LEFT", cb, "RIGHT", 4, 0)
        cbLbl:SetText("Enable Custom Rotation for this Spec (sandboxed, MaxDps-compatible ctx)")
        f.enableCB = cb

        local bg = CreateFrame("Frame", nil, f, "BackdropTemplate")
        bg:SetPoint("TOPLEFT", 16, -86)
        bg:SetPoint("BOTTOMRIGHT", -16, 70)
        bg:SetBackdrop({ bgFile = WHITE_TEX, edgeFile = WHITE_TEX, edgeSize = 1 })
        bg:SetBackdropColor(0.03, 0.04, 0.07, 0.98)
        bg:SetBackdropBorderColor(0.28, 0.34, 0.44, 0.85)

        local scroll = CreateFrame("ScrollFrame", nil, bg, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 6, -6)
        scroll:SetPoint("BOTTOMRIGHT", -28, 6)

        local codeBox = CreateFrame("EditBox", nil, scroll)
        codeBox:SetMultiLine(true)
        codeBox:SetAutoFocus(false)
        codeBox:SetFontObject("ChatFontNormal")
        codeBox:SetWidth(506)
        codeBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        scroll:SetScrollChild(codeBox)
        f.codeBox = codeBox

        local status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 48)
        status:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 48)
        status:SetJustifyH("LEFT")
        f.status = status

        local saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        saveBtn:SetSize(112, 24)
        saveBtn:SetPoint("BOTTOMLEFT", 16, 16)
        saveBtn:SetText("Save & Apply")
        saveBtn:SetScript("OnClick", function()
            local cf = RG.GetPlayerClassFile() or "UNKNOWN"
            local specIdx = RG:GetActiveSpecInfo()
            local en = f.enableCB:GetChecked() and true or false
            local ok, err = RG:SetCustomRotationEntry(cf, specIdx, en, "Custom " .. cf, f.codeBox:GetText() or "")
            if ok then
                f.status:SetText(en and "|cff38D975Saved & active (Compiled OK).|r" or "|cff94A3B8Saved (disabled — using built-in module).|r")
            else
                f.status:SetText("|cffF56565Compile error:|r " .. tostring(err))
            end
        end)

        local tplBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tplBtn:SetSize(112, 24)
        tplBtn:SetPoint("LEFT", saveBtn, "RIGHT", 8, 0)
        tplBtn:SetText("Template")
        tplBtn:SetScript("OnClick", function()
            f.codeBox:SetText(DEFAULT_TEMPLATE)
            f.status:SetText("|cff94A3B8Template inserted — click Save & Apply.|r")
        end)

        local expBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        expBtn:SetSize(92, 24)
        expBtn:SetPoint("LEFT", tplBtn, "RIGHT", 8, 0)
        expBtn:SetText("Export")
        expBtn:SetScript("OnClick", function()
            local cf = RG.GetPlayerClassFile() or "UNKNOWN"
            local specIdx = RG:GetActiveSpecInfo()
            local str, err = RG:ExportCustomRotation(cf, specIdx)
            if str then
                OpenTransferModal("export", str)
            else
                f.status:SetText("|cffF56565" .. tostring(err) .. "|r")
            end
        end)

        local impBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        impBtn:SetSize(92, 24)
        impBtn:SetPoint("LEFT", expBtn, "RIGHT", 8, 0)
        impBtn:SetText("Import")
        impBtn:SetScript("OnClick", function()
            OpenTransferModal("import", "", function(raw)
                local ok, msg = RG:ImportCustomRotation(raw)
                if ok then
                    if modalFrame then modalFrame:Hide() end
                    RefreshEditor()
                    f.status:SetText("|cff38D975Imported:|r " .. tostring(msg))
                else
                    f.status:SetText("|cffF56565Import failed:|r " .. tostring(msg))
                end
            end)
        end)

        local builtInBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        builtInBtn:SetSize(102, 24)
        builtInBtn:SetPoint("LEFT", impBtn, "RIGHT", 8, 0)
        builtInBtn:SetText("Use Built-In")
        builtInBtn:SetScript("OnClick", function()
            local cf = RG.GetPlayerClassFile() or "UNKNOWN"
            local specIdx = RG:GetActiveSpecInfo()
            RG:SetCustomRotationEntry(cf, specIdx, false, "Custom " .. cf, f.codeBox:GetText() or "")
            f.enableCB:SetChecked(false)
            f.status:SetText("|cff94A3B8Switched back to built-in class module.|r")
        end)

        if UISpecialFrames then
            UISpecialFrames[#UISpecialFrames + 1] = "RotaGlowCustomEditor"
        end
        editorFrame = f
    end

    RefreshEditor()
    editorFrame:Show()
end
