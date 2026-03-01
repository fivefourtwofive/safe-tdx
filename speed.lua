local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local RunService = game:GetService("RunService")

-- Check Remotes
local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
if not Remotes then
    return
end

local Remote = Remotes:FindFirstChild("SoloToggleSpeedControl")
if not Remote then
    return
end

-- Get UI elements
local function getUIElements()
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if not playerGui then return nil end

    local interface = playerGui:FindFirstChild("Interface")
    if not interface then return nil end

    local speedChangeScreen = interface:FindFirstChild("SpeedChangeScreen")
    if not speedChangeScreen then return nil end

    local owned = speedChangeScreen:FindFirstChild("Owned")
    if not owned then return nil end

    local active = owned:FindFirstChild("Active")
    local default = owned:FindFirstChild("Default")

    return {
        active = active,
        default = default,
        owned = owned
    }
end

-- Check if speed control is disabled
local function isSpeedControlDisabled()
    local ui = getUIElements()
    if not ui or not ui.default then return true end

    -- Check Speed button in Default
    local speedButton = ui.default:FindFirstChild("Speed")
    if speedButton then
        local activateButton = speedButton:FindFirstChild("Activate")
        if activateButton and not activateButton.Interactable then
            return true
        end
    end

    -- Check Slow button in Default
    local slowButton = ui.default:FindFirstChild("Slow")
    if slowButton then
        local activateButton = slowButton:FindFirstChild("Activate")
        if activateButton and not activateButton.Interactable then
            return true
        end
    end

    -- Check other game state conditions
    if workspace:GetAttribute("IsTutorial") then
        return true
    end

    if workspace:GetAttribute("SpeedBoostLocked") then
        return true
    end

    return false
end

-- Control variables
local isWaiting = false
local monitoring = true
local lastCheckTime = 0

-- Smart monitoring loop
RunService.Heartbeat:Connect(function()
    if not monitoring then return end

    local currentTime = tick()
    if currentTime - lastCheckTime < 0.5 then return end -- Only check every 0.5 seconds
    lastCheckTime = currentTime

    local ui = getUIElements()
    if not ui or not ui.active then
        task.wait(5)
        return
    end

    -- If Speed Control is off and not disabled, activate it
    if not ui.active.Visible and not isWaiting and not isSpeedControlDisabled() then
        isWaiting = true

        -- Wait 3 seconds before activating
        task.wait(3)

        -- Double-check before sending remote
        if not isSpeedControlDisabled() then
            if Remote:IsA("RemoteEvent") then
                Remote:FireServer(true, true)
            elseif Remote:IsA("RemoteFunction") then
                Remote:InvokeServer(true, true)
            end

            -- Wait for confirmation
            task.wait(0.5)
        end

        isWaiting = false
    end
end)

-- Stop monitoring (callable externally)
_G.StopSpeedMonitoring = function()
    monitoring = false
end

-- Restart monitoring
_G.StartSpeedMonitoring = function()
    monitoring = true
end