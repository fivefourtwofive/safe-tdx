local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PlayerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local RunService = game:GetService("RunService")

-- Universal compatibility functions
local function getGlobalEnv()
    if getgenv then return getgenv() end
    if getfenv then return getfenv() end
    return _G
end

local function safeReadFile(path)
    if readfile and typeof(readfile) == "function" then
        local success, result = pcall(readfile, path)
        return success and result or nil
    end
    return nil
end

local function safeIsFile(path)
    if isfile and typeof(isfile) == "function" then
        local success, result = pcall(isfile, path)
        return success and result or false
    end
    return false
end

-- System configuration
local Config = {
    CheckDelay = 0.05,     -- Time between checks (seconds)
    DebugMode = true,      -- Show console messages
    AutoVoteSkip = true    -- Automatically vote skip when vote screen appears
}

-- Debug print function
local function debugPrint(...)
    if Config.DebugMode then
        print("[AUTO-SKIP]", ...)
    end
end

-- Read config from TDX_Config
local function readFromTDXConfig()
    local globalEnv = getGlobalEnv()
    if globalEnv.TDX_Config and globalEnv.TDX_Config.WaveSkipConfig then
        debugPrint("Found WaveSkipConfig in TDX_Config")
        return globalEnv.TDX_Config.WaveSkipConfig
    end
    return nil
end

-- Read config from macro file
local function readFromMacroFile()
    local globalEnv = getGlobalEnv()
    local macroName = globalEnv.TDX_Config and globalEnv.TDX_Config["Macro Name"] or "i"
    local macroPath = "tdx/macros/" .. macroName .. ".json"

    -- Check if tdx/macros directory exists
    local macroFolderExists = pcall(function()
        return safeIsFile("tdx/macros/dummy") or safeIsFile(macroPath)
    end)

    if not macroFolderExists then
        debugPrint("tdx/macros directory does not exist - Skipping macro config")
        return nil
    end

    if not safeIsFile(macroPath) then 
        debugPrint("Macro file not found:", macroPath, "- Skipping macro config")
        return nil
    end

    local macroContent = safeReadFile(macroPath)
    if not macroContent then
        debugPrint("Could not read macro file - Skipping macro config")
        return nil
    end

    local ok, macro = pcall(function() 
        return HttpService:JSONDecode(macroContent) 
    end)

    if not ok or type(macro) ~= "table" then 
        debugPrint("Failed to parse macro file - Skipping macro config")
        return nil
    end

    -- Search for WaveSkipConfig in macro
    for _, entry in ipairs(macro) do
        if entry.WaveSkipConfig and type(entry.WaveSkipConfig) == "table" then
            debugPrint("Found WaveSkipConfig in macro file")
            return entry.WaveSkipConfig
        end
    end

    debugPrint("WaveSkipConfig not found in macro file - Skipping macro config")
    return nil
end

-- Read config from _G.WaveConfig (legacy)
local function readFromLegacyConfig()
    if _G.WaveConfig and type(_G.WaveConfig) == "table" then
        debugPrint("Found _G.WaveConfig (legacy)")
        return _G.WaveConfig
    end
    return nil
end

-- Load all config sources
local function loadAllWaveConfigs()
    local configs = {}
    
    -- Load from TDX_Config
    local tdxConfig = readFromTDXConfig()
    if tdxConfig then
        table.insert(configs, {source = "TDX_Config", config = tdxConfig})
    end
    
    -- Load from Macro File (with better error handling)
    local macroConfig = readFromMacroFile()
    if macroConfig then
        table.insert(configs, {source = "Macro", config = macroConfig})
    end
    
    -- Load from Legacy
    local legacyConfig = readFromLegacyConfig()
    if legacyConfig then
        table.insert(configs, {source = "Legacy", config = legacyConfig})
    end
    
    if #configs == 0 then
        -- Create default config if nothing found
        debugPrint("No config found - Creating default config (no skip)")
        return {{source = "Default", config = {}}}
    end
    
    debugPrint("Loaded", #configs, "config sources:", table.concat(
        (function()
            local sources = {}
            for _, c in ipairs(configs) do
                table.insert(sources, c.source)
            end
            return sources
        end)(), ", "
    ))
    
    return configs
end

-- Find the earliest skip config for the current wave
local function getEarliestSkipConfig(configs, waveName, currentTime)
    local earliestConfig = nil
    local earliestTime = math.huge
    
    for _, configData in ipairs(configs) do
        local config = configData.config
        
        -- Check if wave exists in config
        if config[waveName] ~= nil then
            local targetTime = config[waveName]
            
            if targetTime == 0 then
                -- 0 = Don't skip, ignore this config
                continue
            end
        elseif rawget(config, waveName) == nil then
            -- Wave not in config, skip
            continue
        end
        
        -- Handle skip cases
        local targetTime = config[waveName]
        
        if targetTime == nil then
            -- nil = Skip as soon as possible - highest priority
            return {
                source = configData.source,
                time = nil,
                immediate = true
            }
        elseif targetTime > 0 then
            -- Skip at specific time
            if targetTime < earliestTime then
                earliestTime = targetTime
                earliestConfig = {
                    source = configData.source,
                    time = targetTime,
                    immediate = false
                }
            end
        end
    end
    
    return earliestConfig
end

-- Wait indefinitely for GameInfoBar
local function waitForGameInfoBar()
    debugPrint("Waiting for GameInfoBar...")

    while true do
        local interface = PlayerGui:FindFirstChild("Interface")
        if interface then
            local gameInfoBar = interface:FindFirstChild("GameInfoBar")
            if gameInfoBar then
                debugPrint("Found GameInfoBar!")
                return gameInfoBar
            end
        end
        task.wait(1)
    end
end

-- Get required UI components
local function initUI()
    local gameInfoBar = waitForGameInfoBar()

    return {
        waveText = gameInfoBar.Wave.WaveText,
        timeText = gameInfoBar.TimeLeft.TimeLeftText,
        skipEvent = ReplicatedStorage.Remotes.SkipWaveVoteCast
    }
end

-- Convert number to time string (e.g. 235 -> "02:35")
local function convertToTimeFormat(number)
    local mins = math.floor(number / 100)
    local secs = number % 100
    return string.format("%02d:%02d", mins, secs)
end

-- Check and auto vote skip when vote screen appears
local function checkForVoteScreen()
    local interface = PlayerGui:FindFirstChild("Interface")
    if not interface then return false end
    
    local topAreaQueueFrame = interface:FindFirstChild("TopAreaQueueFrame")
    if not topAreaQueueFrame then return false end
    
    local skipWaveVoteScreen = topAreaQueueFrame:FindFirstChild("SkipWaveVoteScreen")
    if not skipWaveVoteScreen then return false end
    
    -- Check if vote screen is visible
    if skipWaveVoteScreen.Visible then
        debugPrint("Detected SkipWaveVoteScreen visible - Auto voting skip!")
        
        -- Find the Yes button to click
        local yesButton = skipWaveVoteScreen:FindFirstChild("YesButton") or 
                         skipWaveVoteScreen:FindFirstChild("Yes") or
                         skipWaveVoteScreen:FindFirstChildWhichIsA("TextButton")
        
        if yesButton then
            -- Simulate button click
            pcall(function()
                if yesButton.MouseButton1Click then
                    yesButton.MouseButton1Click:Fire()
                elseif yesButton.Activated then
                    yesButton.Activated:Fire()
                end
            end)
            
            -- Backup: Fire skip event directly
            pcall(function()
                ReplicatedStorage.Remotes.SkipWaveVoteCast:FireServer(true)
            end)
            
            debugPrint("Voted skip via vote screen!")
            return true
        end
    end
    
    return false
end

-- Main function
local function main()
    debugPrint("Starting auto skip system...")
    
    -- Load wave config
    local waveConfig = loadWaveConfig()
    debugPrint("Wave config loaded successfully")
    
    -- Initialize UI
    local ui = initUI()
    
    -- Auto vote skip monitoring (runs in parallel)
    if Config.AutoVoteSkip then
        task.spawn(function()
            debugPrint("Starting auto vote skip monitor...")
            while true do
                checkForVoteScreen()
                task.wait(0.1) -- Check vote screen every 0.1 seconds
            end
        end)
    end
    
    -- Main skip monitoring loop
    while task.wait(Config.CheckDelay) do
        local waveName = ui.waveText.Text
        local currentTime = ui.timeText.Text
        local targetTime = waveConfig[waveName]

        if targetTime then
            if targetTime == 0 or targetTime == nil then
                -- Skip immediately when wave is visible
                if not checkForVoteScreen() then -- Only manual skip if vote screen hasn't handled it
                    debugPrint("Skipping wave now:", waveName)
                    pcall(function()
                        ui.skipEvent:FireServer(true)
                    end)
                end
            elseif targetTime > 0 then
                -- Skip at specific time
                local targetTimeStr = convertToTimeFormat(targetTime)
                if currentTime == targetTimeStr then
                    if not checkForVoteScreen() then -- Only manual skip if vote screen hasn't handled it
                        debugPrint("Skipping wave:", waveName, "| Time:", currentTime)
                        pcall(function()
                            ui.skipEvent:FireServer(true)
                        end)
                    end
                end
            end
        end
    end
end

-- Start program
local success, err = pcall(main)
if not success then
    error("Auto Skip Error: " .. tostring(err))
end