local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local PlayerScripts = player:WaitForChild("PlayerScripts")

-- DELETE OLD FILE IF IT EXISTS BEFORE RECORDING
local outJson = "tdx/macros/recorder_output.json"

-- Delete file if it already exists
if isfile and isfile(outJson) and delfile then
    local ok, err = pcall(delfile, outJson)
    if not ok then
        warn("Could not delete old file: " .. tostring(err))
    end
end

local recordedActions = {} -- Table storing all actions as tables
local hash2pos = {} -- Maps tower hash to SpawnCFrame position

-- Queue and config for recording
local pendingQueue = {}
local timeout = 2
local lastKnownLevels = {} -- { [towerHash] = {path1Level, path2Level} }
local lastUpgradeTime = {} -- { [towerHash] = timestamp } to detect duplicate upgrades

-- Universal compatibility functions
local function getGlobalEnv()
    if getgenv then return getgenv() end
    if getfenv then return getfenv() end
    return _G
end

local globalEnv = getGlobalEnv()

-- Safely get TowerClass
local TowerClass
pcall(function()
    local client = PlayerScripts:WaitForChild("Client")
    local gameClass = client:WaitForChild("GameClass")
    local towerModule = gameClass:WaitForChild("TowerClass")
    TowerClass = require(towerModule)
end)

-- Create directories if they don't exist
if makefolder then
    pcall(makefolder, "tdx")
    pcall(makefolder, "tdx/macros")
end

--==============================================================================
--=                           HELPER FUNCTIONS                                  =
--==============================================================================

-- Safe file write
local function safeWriteFile(path, content)
    if writefile then
        local success, err = pcall(writefile, path, content)
        if not success then
            warn("Error writing file: " .. tostring(err))
        end
    end
end

-- Safe file read
local function safeReadFile(path)
    if isfile and isfile(path) and readfile then
        local success, content = pcall(readfile, path)
        if success then
            return content
        end
    end
    return ""
end

-- Get tower SpawnCFrame position (instead of current position)
local function GetTowerSpawnPosition(tower)
    if not tower then return nil end

    -- Use SpawnCFrame to match with Runner
    local spawnCFrame = tower.SpawnCFrame
    if spawnCFrame and typeof(spawnCFrame) == "CFrame" then
        return spawnCFrame.Position
    end

    return nil
end

-- Get tower placement cost by name, using FindFirstChild
local function GetTowerPlaceCostByName(name)
    local playerGui = player:FindFirstChildOfClass("PlayerGui")
    if not playerGui then return 0 end

    -- Use FindFirstChild chain instead of FindFirstDescendant for compatibility
    local interface = playerGui:FindFirstChild("Interface")
    if not interface then return 0 end
    local bottomBar = interface:FindFirstChild("BottomBar")
    if not bottomBar then return 0 end
    local towersBar = bottomBar:FindFirstChild("TowersBar")
    if not towersBar then return 0 end

    for _, towerButton in ipairs(towersBar:GetChildren()) do
        if towerButton.Name == name then
            -- Similarly, use FindFirstChild here
            local costFrame = towerButton:FindFirstChild("CostFrame")
            if costFrame then
                local costText = costFrame:FindFirstChild("CostText")
                if costText and costText:IsA("TextLabel") then
                    local raw = tostring(costText.Text):gsub("%D", "")
                    return tonumber(raw) or 0
                end
            end
        end
    end
    return 0
end

-- Get current wave and time info, using FindFirstChild
local function getCurrentWaveAndTime()
    local playerGui = player:FindFirstChildOfClass("PlayerGui")
    if not playerGui then return nil, nil end

    -- Use FindFirstChild chain instead of FindFirstDescendant
    local interface = playerGui:FindFirstChild("Interface")
    if not interface then return nil, nil end
    local gameInfoBar = interface:FindFirstChild("GameInfoBar")
    if not gameInfoBar then return nil, nil end

    local wave = gameInfoBar.Wave.WaveText.Text
    local time = gameInfoBar.TimeLeft.TimeLeftText.Text
    return wave, time
end

-- Convert time string (e.g. "1:23") to number (e.g. 123)
local function convertTimeToNumber(timeStr)
    if not timeStr then return nil end
    local mins, secs = timeStr:match("(%d+):(%d+)")
    if mins and secs then
        return tonumber(mins) * 100 + tonumber(secs)
    end
    return nil
end

-- Get tower name from hash
local function GetTowerNameByHash(towerHash)
    if not TowerClass or not TowerClass.GetTowers then return nil end
    local towers = TowerClass.GetTowers()
    local tower = towers[towerHash]
    if tower and tower.Type then
        return tower.Type
    end
    return nil
end

-- Check if tower has a moving skill
local function IsMovingSkillTower(towerName, skillIndex)
    if not towerName or not skillIndex then return false end

    -- Helicopter: skill 1, 3
    if towerName == "Helicopter" and (skillIndex == 1 or skillIndex == 3) then
        return true
    end

    -- Cryo Helicopter: skill 1, 3  
    if towerName == "Cryo Helicopter" and (skillIndex == 1 or skillIndex == 3) then
        return true
    end

    -- Jet Trooper: skill 1
    if towerName == "Jet Trooper" and skillIndex == 1 then
        return true
    end

    return false
end

-- Check if skill requires a position
local function IsPositionRequiredSkill(towerName, skillIndex)
    if not towerName or not skillIndex then return false end

    -- Skill 1: needs position (moving skill)
    if skillIndex == 1 then
        return true
    end

    -- Skill 3: no position needed (buff/ability skill)
    if skillIndex == 3 then
        return false
    end

    return true -- default: needs position
end

-- Update JSON file with new data
local function updateJsonFile()
    if not HttpService then return end
    local jsonLines = {}
    for i, entry in ipairs(recordedActions) do
        local ok, jsonStr = pcall(HttpService.JSONEncode, HttpService, entry)
        if ok then
            if i < #recordedActions then
                jsonStr = jsonStr .. ","
            end
            table.insert(jsonLines, jsonStr)
        end
    end
    local finalJson = "[\n" .. table.concat(jsonLines, "\n") .. "\n]"
    safeWriteFile(outJson, finalJson)
end

-- Read existing JSON file to preserve SuperFunctions
local function preserveSuperFunctions()
    local content = safeReadFile(outJson)
    if content == "" then return end

    content = content:gsub("^%[%s*", ""):gsub("%s*%]$", "")
    for line in content:gmatch("[^\r\n]+") do
        line = line:gsub(",$", "")
        if line:match("%S") then
            local ok, decoded = pcall(HttpService.JSONDecode, HttpService, line)
            if ok and decoded and decoded.SuperFunction then
                table.insert(recordedActions, decoded)
            end
        end
    end
    if #recordedActions > 0 then
        updateJsonFile() -- Update file to ensure correct format
    end
end

-- Parse a macro command line and return a data table
local function parseMacroLine(line)
    -- Parse skip wave command
    if line:match('TDX:skipWave%(%)') then
        local currentWave, currentTime = getCurrentWaveAndTime()
        return {{
            SkipWave = currentWave,
            SkipWhen = convertTimeToNumber(currentTime)
        }}
    end

    -- Parse moving skill WITH position
    local hash, skillIndex, x, y, z = line:match('TDX:useMovingSkill%(([^,]+),%s*([^,]+),%s*Vector3%.new%(([^,]+),%s*([^,]+),%s*([^%)]+)%)%)')
    if hash and skillIndex and x and y and z then
        local pos = hash2pos[tostring(hash)]
        if pos then
            local currentWave, currentTime = getCurrentWaveAndTime()
            return {{
                towermoving = pos.x,
                skillindex = tonumber(skillIndex),
                location = string.format("%s, %s, %s", x, y, z),
                wave = currentWave,
                time = convertTimeToNumber(currentTime)
            }}
        end
    end

    -- Parse skill WITHOUT position (skill 3)
    local hash, skillIndex = line:match('TDX:useSkill%(([^,]+),%s*([^%)]+)%)')
    if hash and skillIndex then
        local pos = hash2pos[tostring(hash)]
        if pos then
            local currentWave, currentTime = getCurrentWaveAndTime()
            return {{
                towermoving = pos.x,
                skillindex = tonumber(skillIndex),
                location = "no_pos", -- skill 3 has no position
                wave = currentWave,
                time = convertTimeToNumber(currentTime)
            }}
        end
    end

    -- Parse tower placement command
    local a1, name, x, y, z, rot = line:match('TDX:placeTower%(([^,]+),%s*([^,]+),%s*Vector3%.new%(([^,]+),%s*([^,]+),%s*([^%)]+)%)%s*,%s*([^%)]+)%)')
    if a1 and name and x and y and z and rot then
        name = tostring(name):gsub('^%s*"(.-)"%s*$', '%1')
        return {{
            TowerPlaceCost = GetTowerPlaceCostByName(name),
            TowerPlaced = name,
            TowerVector = string.format("%s, %s, %s", x, y, z),
            Rotation = rot,
            TowerA1 = a1
        }}
    end

    -- Parse tower upgrade command
    local hash, path, upgradeCount = line:match('TDX:upgradeTower%(([^,]+),%s*([^,]+),%s*([^%)]+)%)')
    if hash and path and upgradeCount then
        local pos = hash2pos[tostring(hash)]
        local pathNum, count = tonumber(path), tonumber(upgradeCount)
        if pos and pathNum and count and count > 0 then
            local entries = {}
            for _ = 1, count do
                table.insert(entries, {
                    UpgradeCost = 0, -- Upgrade cost will be calculated by the playback runner
                    UpgradePath = pathNum,
                    TowerUpgraded = pos.x
                })
            end
            return entries
        end
    end

    -- Parse target change command
    local hash, targetType = line:match('TDX:changeQueryType%(([^,]+),%s*([^%)]+)%)')
    if hash and targetType then
        local pos = hash2pos[tostring(hash)]
        if pos then
            local currentWave, currentTime = getCurrentWaveAndTime()
            local entry = {
                TowerTargetChange = pos.x,
                TargetWanted = tonumber(targetType),
                TargetWave = currentWave,
                TargetChangedAt = convertTimeToNumber(currentTime)
            }
            return {entry}
        end
    end

    -- Parse tower sell command
    local hash = line:match('TDX:sellTower%(([^%)]+)%)')
    if hash then
        local pos = hash2pos[tostring(hash)]
        if pos then
            return {{ SellTower = pos.x }}
        end
    end

    return nil
end

-- Process a command line, parse and write to JSON file
local function processAndWriteAction(commandString)
    -- Improved condition to prevent logging actions during rebuild
    if globalEnv.TDX_REBUILDING_TOWERS then
        -- Parse command to get axis X
        local axisX = nil

        -- Check if PlaceTower
        local a1, towerName, vec, rot = commandString:match('TDX:placeTower%(([^,]+),%s*([^,]+),%s*Vector3%.new%(([^,]+),%s*([^,]+),%s*([^%)]+)%)%s*,%s*([^%)]+)%)')
        if vec then
            axisX = tonumber(vec)
        end

        -- Check if UpgradeTower
        if not axisX then
            local hash = commandString:match('TDX:upgradeTower%(([^,]+),')
            if hash then
                local pos = hash2pos[tostring(hash)]
                if pos then
                    axisX = pos.x
                end
            end
        end

        -- Check if ChangeQueryType
        if not axisX then
            local hash = commandString:match('TDX:changeQueryType%(([^,]+),')
            if hash then
                local pos = hash2pos[tostring(hash)]
                if pos then
                    axisX = pos.x
                end
            end
        end

        -- Check if UseMovingSkill
        if not axisX then
            local hash = commandString:match('TDX:useMovingSkill%(([^,]+),')
            if not hash then
                hash = commandString:match('TDX:useSkill%(([^,]+),')
            end
            if hash then
                local pos = hash2pos[tostring(hash)]
                if pos then
                    axisX = pos.x
                end
            end
        end

        -- If tower is being rebuilt, skip logging
        if axisX and globalEnv.TDX_REBUILDING_TOWERS[axisX] then
            return
        end
    end

    -- Continue normal processing if not rebuild
    local entries = parseMacroLine(commandString)
    if entries then
        for _, entry in ipairs(entries) do
            table.insert(recordedActions, entry)
        end
        updateJsonFile()
    end
end

--==============================================================================
--=                      EVENT HANDLING & HOOKS                                  =
--==============================================================================

-- Add a request to the pending queue
local function setPending(typeStr, code, hash)
    table.insert(pendingQueue, {
        type = typeStr,
        code = code,
        created = tick(),
        hash = hash
    })
end

-- Confirm a request from queue and process it
local function tryConfirm(typeStr, specificHash)
    for i = #pendingQueue, 1, -1 do
        local item = pendingQueue[i]
        if item.type == typeStr then
            if not specificHash or string.find(item.code, tostring(specificHash)) then
                processAndWriteAction(item.code) -- Replaces txt file writing
                table.remove(pendingQueue, i)
                return
            end
        end
    end
end

-- Handle tower place/sell events
ReplicatedStorage.Remotes.TowerFactoryQueueUpdated.OnClientEvent:Connect(function(data)
    local d = data and data[1]
    if not d then return end
    if d.Creation then
        tryConfirm("Place")
    else
        tryConfirm("Sell")
    end
end)

-- Handle tower upgrade events - ENHANCED HIGH-SPEED HANDLING
ReplicatedStorage.Remotes.TowerUpgradeQueueUpdated.OnClientEvent:Connect(function(data)
    if not data or not data[1] then return end

    local towerData = data[1]
    local hash = towerData.Hash
    local newLevels = towerData.LevelReplicationData
    local currentTime = tick()

    -- Only check for real changes (no duplicate threshold)
    local hasRealChange = false
    
    -- Initialize lastKnownLevels if not present
    if not lastKnownLevels[hash] then
        lastKnownLevels[hash] = {0, 0}
        hasRealChange = true -- New tower always has changes
    else
        -- Check for actual level changes
        for path = 1, 2 do
            local oldLevel = lastKnownLevels[hash][path] or 0
            local newLevel = newLevels[path] or 0
            if newLevel > oldLevel then
                hasRealChange = true
                break
            end
        end
    end
    
    -- Only process if there are real changes
    if not hasRealChange then
        return
    end
    
    lastUpgradeTime[hash] = currentTime

    -- Process ALL upgraded paths - DO NOT BREAK
    local upgradesFound = {}
    for path = 1, 2 do
        local oldLevel = lastKnownLevels[hash][path] or 0
        local newLevel = newLevels[path] or 0
        if newLevel > oldLevel then
            local upgradeCount = newLevel - oldLevel
            table.insert(upgradesFound, {path = path, count = upgradeCount})
        end
    end

    -- Log ALL upgraded paths
    for _, upgrade in ipairs(upgradesFound) do
        local code = string.format("TDX:upgradeTower(%s, %d, %d)", tostring(hash), upgrade.path, upgrade.count)
        processAndWriteAction(code)
    end

    -- Always update lastKnownLevels
    lastKnownLevels[hash] = {newLevels[1] or 0, newLevels[2] or 0}
end)

-- Handle target change events
ReplicatedStorage.Remotes.TowerQueryTypeIndexChanged.OnClientEvent:Connect(function(data)
    if data and data[1] then
        tryConfirm("Target")
    end
end)

-- Handle skip wave vote events
ReplicatedStorage.Remotes.SkipWaveVoteCast.OnClientEvent:Connect(function()
    tryConfirm("SkipWave")
end)

-- Handle moving skill usage events
pcall(function()
    -- Create a pseudo event listener for moving skills
    -- Since there's no dedicated event, we confirm after 0.2 seconds
    task.spawn(function()
        while task.wait(0.2) do
            -- Auto confirm all pending moving skills
            for i = #pendingQueue, 1, -1 do
                local item = pendingQueue[i]
                if item.type == "MovingSkill" and tick() - item.created > 0.1 then
                    processAndWriteAction(item.code)
                    table.remove(pendingQueue, i)
                end
            end
        end
    end)
end)

-- Auto pending for skip wave with heartbeat connection
local skipWaveConnection = RunService.Heartbeat:Connect(function()
    -- Auto confirm all skip wave pending after 0.1 seconds
    for i = #pendingQueue, 1, -1 do
        local item = pendingQueue[i]
        if item.type == "SkipWave" and tick() - item.created > 0.1 then
            processAndWriteAction(item.code)
            table.remove(pendingQueue, i)
        end
    end
end)

-- Handle remote calls
local function handleRemote(name, args)
    -- Condition to prevent logging is handled in processAndWriteAction

    -- Handle SkipWaveVoteCast
    if name == "SkipWaveVoteCast" then
        if args and args[1] == true then
            setPending("SkipWave", "TDX:skipWave()")
        end
    end

    -- Handle TowerUseAbilityRequest for moving skills
    if name == "TowerUseAbilityRequest" then
        local towerHash, skillIndex, targetPos = unpack(args)
        if typeof(towerHash) == "number" and typeof(skillIndex) == "number" then
            local towerName = GetTowerNameByHash(towerHash)
            if IsMovingSkillTower(towerName, skillIndex) then
                local code

                -- Skill that needs position (skill 1)
                if IsPositionRequiredSkill(towerName, skillIndex) and typeof(targetPos) == "Vector3" then
                    code = string.format("TDX:useMovingSkill(%s, %d, Vector3.new(%s, %s, %s))", 
                        tostring(towerHash), 
                        skillIndex, 
                        tostring(targetPos.X), 
                        tostring(targetPos.Y), 
                        tostring(targetPos.Z))

                -- Skill that doesn't need position (skill 3)
                elseif not IsPositionRequiredSkill(towerName, skillIndex) then
                    code = string.format("TDX:useSkill(%s, %d)", 
                        tostring(towerHash), 
                        skillIndex)
                end

                if code then
                    setPending("MovingSkill", code, towerHash)
                end
            end
        end
    end

    -- REMOVED: remote upgrade hook - no longer handling TowerUpgradeRequest
    if name == "PlaceTower" then
        local a1, towerName, vec, rot = unpack(args)
        if typeof(a1) == "number" and typeof(towerName) == "string" and typeof(vec) == "Vector3" and typeof(rot) == "number" then
            local code = string.format('TDX:placeTower(%s, "%s", Vector3.new(%s, %s, %s), %s)', tostring(a1), towerName, tostring(vec.X), tostring(vec.Y), tostring(vec.Z), tostring(rot))
            setPending("Place", code)
        end
    elseif name == "SellTower" then
        setPending("Sell", "TDX:sellTower("..tostring(args[1])..")")
    elseif name == "ChangeQueryType" then
        setPending("Target", string.format("TDX:changeQueryType(%s, %s)", tostring(args[1]), tostring(args[2])))
    end
end

-- Hook remote functions
local function setupHooks()
    if not hookfunction or not hookmetamethod or not checkcaller then
        warn("Executor does not fully support required hook functions.")
        return
    end

    -- Hook FireServer
    local oldFireServer = hookfunction(Instance.new("RemoteEvent").FireServer, function(self, ...)
        handleRemote(self.Name, {...})
        return oldFireServer(self, ...)
    end)

    -- Hook InvokeServer - ESPECIALLY IMPORTANT FOR TowerUseAbilityRequest
    local oldInvokeServer = hookfunction(Instance.new("RemoteFunction").InvokeServer, function(self, ...)
        handleRemote(self.Name, {...})
        return oldInvokeServer(self, ...)
    end)

    -- Hook namecall - MOST IMPORTANT FOR ABILITY REQUEST
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
        if checkcaller() then return oldNamecall(self, ...) end
        local method = getnamecallmethod()
        if method == "FireServer" or method == "InvokeServer" then
            handleRemote(self.Name, {...})
        end
        return oldNamecall(self, ...)
    end)
end

--==============================================================================
--=                         LOOPS & INITIALIZATION                              =
--==============================================================================

-- Pending queue cleanup loop
task.spawn(function()
    while task.wait(0.5) do
        local now = tick()
        for i = #pendingQueue, 1, -1 do
            if now - pendingQueue[i].created > timeout then
                warn("Could not verify: " .. pendingQueue[i].type .. " | Code: " .. pendingQueue[i].code)
                table.remove(pendingQueue, i)
            end
        end
    end
end)

-- Fallback mechanism to catch missed upgrades
task.spawn(function()
    while task.wait(0.1) do -- Check every 0.1 seconds
        if TowerClass and TowerClass.GetTowers then
            local towers = TowerClass.GetTowers()
            for hash, tower in pairs(towers) do
                if tower.LevelReplicationData then
                    local hashStr = tostring(hash)
                    local currentLevels = tower.LevelReplicationData
                    
                    -- Initialize if not present
                    if not lastKnownLevels[hashStr] then
                        lastKnownLevels[hashStr] = {currentLevels[1] or 0, currentLevels[2] or 0}
                    else
                        -- Check for missed upgrades
                        local missedUpgrades = {}
                        for path = 1, 2 do
                            local oldLevel = lastKnownLevels[hashStr][path] or 0
                            local newLevel = currentLevels[path] or 0
                            if newLevel > oldLevel then
                                local upgradeCount = newLevel - oldLevel
                                table.insert(missedUpgrades, {path = path, count = upgradeCount})
                            end
                        end
                        
                        -- Log missed upgrades
                        for _, upgrade in ipairs(missedUpgrades) do
                            local code = string.format("TDX:upgradeTower(%s, %d, %d)", hashStr, upgrade.path, upgrade.count)
                            processAndWriteAction(code)
                        end
                        
                        -- Update levels
                        lastKnownLevels[hashStr] = {currentLevels[1] or 0, currentLevels[2] or 0}
                    end
                end
            end
        end
    end
end)

-- Tower SpawnCFrame position update loop
task.spawn(function()
    while task.wait() do
        if TowerClass and TowerClass.GetTowers then
            for hash, tower in pairs(TowerClass.GetTowers()) do
                local pos = GetTowerSpawnPosition(tower)
                if pos then
                    hash2pos[tostring(hash)] = {x = pos.X, y = pos.Y, z = pos.Z}
                end
            end
        end
    end
end)

-- Cleanup function to disconnect when needed
local function cleanupSkipWaveConnection()
    if skipWaveConnection then
        skipWaveConnection:Disconnect()
        skipWaveConnection = nil
    end
end

-- Save cleanup function to global environment
getGlobalEnv().TDX_CLEANUP_SKIP_WAVE = cleanupSkipWaveConnection

-- Initialize
preserveSuperFunctions()
setupHooks()

print("[Recorder] TDX Recorder Server Event Upgrade Logging is active!")
print("[Recorder] Data will be written directly to: " .. outJson)
print("[Recorder] Integrated with new rebuild system!")
print("[Recorder] Skip Wave Vote hook added!")
print("[Recorder] Skip Wave uses RunService.Heartbeat for optimized performance!")
print("[Recorder] Upgrades logged directly from server events instead of remote hooks!")