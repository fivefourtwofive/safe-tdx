local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

repeat wait() until game:IsLoaded() and Players.LocalPlayer
local player = Players.LocalPlayer

local currentPlaceId = game.PlaceId
local shouldSkipFeatures = (currentPlaceId == 9503261072)

-- VIP attribute check
local isVIP = false
do
    local attr = player:GetAttribute("VIP")
    if attr ~= nil then
        isVIP = (attr == true)
    else
        -- Wait up to 10 seconds for the attribute to load
        for i = 1, 20 do
            task.wait(0.5)
            attr = player:GetAttribute("VIP")
            if attr ~= nil then
                isVIP = (attr == true)
                break
            end
        end
    end
end

-- ============================================================
-- Local JSON Strategy System
-- Drop .json files into tdx/strategies/ to define configs.
-- Set TDX_Config["Strategy"] = "my_strategy" to load it.
-- ============================================================

local STRATEGY_FOLDER = "tdx/strategies"

local function ensureFolders()
    if makefolder then
        pcall(makefolder, "tdx")
        pcall(makefolder, "tdx/macros")
        pcall(makefolder, STRATEGY_FOLDER)
    end
end

local function listStrategies()
    local strategies = {}
    if listfiles then
        local ok, files = pcall(listfiles, STRATEGY_FOLDER)
        if ok and files then
            for _, path in ipairs(files) do
                local name = path:match("([^/\\]+)%.json$")
                if name then
                    table.insert(strategies, name)
                end
            end
        end
    end
    return strategies
end

local function loadStrategy(name)
    if not name or name == "" then return nil end
    local path = STRATEGY_FOLDER .. "/" .. name .. ".json"
    if isfile and isfile(path) then
        local ok, content = pcall(readfile, path)
        if ok and content then
            local decodeOk, data = pcall(function()
                return HttpService:JSONDecode(content)
            end)
            if decodeOk and type(data) == "table" then
                return data
            else
                warn("[Loader] Failed to parse strategy JSON: " .. name)
            end
        end
    else
        warn("[Loader] Strategy file not found: " .. path)
    end
    return nil
end

local function createDefaultStrategy()
    local path = STRATEGY_FOLDER .. "/example.json"
    if isfile and isfile(path) then return end
    local template = {
        ["Macro Name"] = "example",
        ["mapvoting"] = "MILITARY BASE",
        ["Return Lobby"] = true,
        ["x1.5 Speed"] = true,
        ["loadout"] = 2,
        ["Auto Skill"] = true,
        ["Macros"] = "run",
    }
    if writefile then
        pcall(writefile, path, HttpService:JSONEncode(template))
    end
end

ensureFolders()
createDefaultStrategy()

-- Initialize config
getgenv().TDX_Config = getgenv().TDX_Config or {}

-- Load and merge strategy if specified
local strategyName = getgenv().TDX_Config["Strategy"]
if strategyName then
    local strategyData = loadStrategy(strategyName)
    if strategyData then
        for key, value in pairs(strategyData) do
            if getgenv().TDX_Config[key] == nil then
                getgenv().TDX_Config[key] = value
            end
        end
        print("[Loader] Strategy loaded: " .. strategyName)
    end
end

-- List available strategies on startup
local available = listStrategies()
if #available > 0 then
    print("[Loader] Available strategies: " .. table.concat(available, ", "))
end

-- ============================================================
-- Script Loading
-- ============================================================

local function tryRun(name, enabled, url)
    if not (enabled and typeof(url) == "string" and url ~= "" and url:match("^https?://")) then return end

    local ok, result = pcall(function()
        return loadstring(game:HttpGet(url))()
    end)

    if not ok then
        warn("[Loader] Failed to load " .. name .. ": " .. tostring(result))
    end
end

if getgenv().TDX_Config["mapvoting"] ~= nil then getgenv().TDX_Config["Voter"] = true end
if getgenv().TDX_Config["loadout"] ~= nil then getgenv().TDX_Config["Loadout"] = true end

-- ============================================================
-- URL Table — fill in your own URLs here
-- ============================================================
local base = "https://raw.githubusercontent.com/fivefourtwofive/safe-tdx/main/"
local links = {
    ["x1.5 Speed"]      = base .. "speed.lua",
    ["Auto Skill"]       = base .. "auto_skill.lua",
    ["Run Macro"]        = base .. "run_macro.lua",
    ["Record Macro"]     = base .. "record.lua",
    ["Join Map"]         = base .. "auto_join.lua",
    ["Auto Difficulty"]  = base .. "difficulty.lua",
    ["Return Lobby"]     = base .. "return_lobby.lua",
    ["Heal"]             = base .. "heal.lua",
    ["Loadout"]          = base .. "loadout.lua",
    ["Voter"]            = base .. "voter.lua",
    ["DOKf"]             = base .. "DOKf.lua",
}

-- Load Join Map if Map, mapvoting, or Auto Difficulty is set
spawn(function() tryRun("Join Map",
    getgenv().TDX_Config["Map"] ~= nil or getgenv().TDX_Config["mapvoting"] ~= nil or getgenv().TDX_Config["Auto Difficulty"] ~= nil,
    links["Join Map"]) end)

if not shouldSkipFeatures then
    spawn(function() tryRun("Return Lobby",     getgenv().TDX_Config["Return Lobby"],    links["Return Lobby"]) end)
    spawn(function() tryRun("x1.5 Speed",       getgenv().TDX_Config["x1.5 Speed"],      links["x1.5 Speed"]) end)
    spawn(function() tryRun("Auto Difficulty",   getgenv().TDX_Config["Auto Difficulty"] ~= nil, links["Auto Difficulty"]) end)
    spawn(function() tryRun("Heal",             getgenv().TDX_Config["Heal"],            links["Heal"]) end)
    spawn(function() tryRun("Loadout",          getgenv().TDX_Config["Loadout"],         links["Loadout"]) end)
    spawn(function() tryRun("Voter",            getgenv().TDX_Config["Voter"],           links["Voter"]) end)
    spawn(function() tryRun("Auto Skill",       getgenv().TDX_Config["Auto Skill"],      links["Auto Skill"]) end)
end

local macro_type = getgenv().TDX_Config["Macros"]
if macro_type == "run" or macro_type == "record" then
    local macroName = (macro_type == "run") and "Run Macro" or "Record Macro"
    spawn(function() tryRun(macroName, true, links[macroName]) end)
end

spawn(function() tryRun("DOKf", getgenv().TDX_Config["DOKf"], links["DOKf"]) end)
