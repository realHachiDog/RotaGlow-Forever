-- RotaGlow - Core bootstrap (Zero external libraries, WoW: Forever 16001)

local ADDON_NAME, RG = ...

RG.name    = ADDON_NAME
RG.version = "0.1.0"
RG.modules = RG.modules or {}

_G.RotaGlow = RG

local function Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffE5B842[RotaGlow]|r " .. tostring(msg))
    end
end
RG.Print = Print

local function HandleSlash()
    Print("v" .. RG.version .. " loaded (scaffold). Core engine & class modules coming soon.")
end

_G.SLASH_ROTAGLOW1 = "/rg"
_G.SLASH_ROTAGLOW2 = "/rotaglow"
_G.SlashCmdList["ROTAGLOW"] = HandleSlash
