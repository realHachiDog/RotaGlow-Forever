-- Copyright (c) 2026 Hachi (realHachiDog). All Rights Reserved.
-- RotaGlow - Core\VersionCheck.lua
-- Passive once-per-session peer version checker via C_ChatInfo addon messages
-- Pure Lua 5.1 / WoW: Forever (16001) - Zero external libraries

local _, RG = ...

local PREFIX           = "ROTAGLOW_VER"
local THROTTLE_SECONDS = 120

local IsSecretValue    = RG.IsSecretValue
local initialized      = false
local notifiedSession  = false
local lastBroadcastAt  = {}

RG.highestSeenVersion  = RG.version

local function ParseVersion(str)
    if type(str) ~= "string" then return nil end
    local maj, min, pat = string.match(str, "^(%d+)%.(%d+)%.(%d+)$")
    if not maj then return nil end
    return tonumber(maj), tonumber(min), tonumber(pat)
end

function RG.IsNewerVersion(remoteVer, localVer)
    local rMaj, rMin, rPat = ParseVersion(remoteVer)
    local lMaj, lMin, lPat = ParseVersion(localVer)
    if not rMaj or not lMaj then return false end
    if rMaj ~= lMaj then return rMaj > lMaj end
    if rMin ~= lMin then return rMin > lMin end
    return rPat > lPat
end

local function IsSamePlayer(sender)
    if type(sender) ~= "string" or not UnitName then return false end
    local ok, myName = pcall(UnitName, "player")
    if not ok or IsSecretValue(myName) or type(myName) ~= "string" then return false end
    local short = string.match(sender, "^([^%-]+)") or sender
    return string.lower(short) == string.lower(myName)
end

local function SendToChannel(channel)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    local now = GetTime()
    local prev = lastBroadcastAt[channel]
    if prev and (now - prev) < THROTTLE_SECONDS then return end
    lastBroadcastAt[channel] = now
    pcall(C_ChatInfo.SendAddonMessage, PREFIX, "V:" .. tostring(RG.version), channel)
end

function RG:BroadcastVersion(force)
    if force then
        for k in pairs(lastBroadcastAt) do lastBroadcastAt[k] = nil end
    end
    if IsInGuild and IsInGuild() then
        SendToChannel("GUILD")
    end
    if IsInGroup then
        local le = rawget(_G, "LE_PARTY_CATEGORY_INSTANCE")
        if le and IsInGroup(le) then
            SendToChannel("INSTANCE_CHAT")
        elseif IsInRaid and IsInRaid() then
            SendToChannel("RAID")
        elseif IsInGroup() then
            SendToChannel("PARTY")
        end
    end
end

function RG:InitVersionCheck()
    if initialized then return end
    initialized = true
    RG.highestSeenVersion = RG.version

    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    end

    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:SetScript("OnEvent", function(_, event, arg1, arg2, _, arg4)
        if event == "PLAYER_ENTERING_WORLD" then
            if C_Timer and C_Timer.After then
                C_Timer.After(4.0, function() RG:BroadcastVersion(false) end)
            end
        elseif event == "GROUP_ROSTER_UPDATE" then
            RG:BroadcastVersion(false)
        elseif event == "CHAT_MSG_ADDON" then
            if IsSecretValue(arg1) or arg1 ~= PREFIX then return end
            if IsSecretValue(arg2) or type(arg2) ~= "string" then return end
            if IsSecretValue(arg4) or IsSamePlayer(arg4) then return end
            local remoteVer = string.match(arg2, "^V:(%d+%.%d+%.%d+)$")
            if not remoteVer then return end
            if RG.IsNewerVersion(remoteVer, RG.highestSeenVersion) then
                RG.highestSeenVersion = remoteVer
            end
            local cfg = RG:EnsureDB()
            if cfg.versionCheck and (not notifiedSession) and RG.IsNewerVersion(remoteVer, RG.version) then
                notifiedSession = true
                local L = RG.L or {}
                local fmt = L["VER_UPDATE_MSG"] or "A newer version (|cff38D975v%s|r) is available! You are running |cff94A3B8v%s|r."
                RG.Print(string.format(fmt, remoteVer, RG.version))
            end
        end
    end)
end
