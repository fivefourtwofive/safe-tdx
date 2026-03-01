local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

-- Check if we are already in the target place
if game.PlaceId == 9503261072 then
    print("Already in target place, script will not run")
    return
end

local function checkAndVote()
    -- Wait for structure to load
    local game_folder = workspace:WaitForChild("Game", 5)
    if not game_folder then return false end
    
    local mapVoting = game_folder:WaitForChild("MapVoting", 5)
    if not mapVoting then return false end
    
    local votingScreens = mapVoting:WaitForChild("VotingScreens", 5)
    if not votingScreens then return false end
    
    -- Check all VotingScreens from 1 to 4
    for i = 1, 4 do
        local screenName = "VotingScreen" .. i
        local votingScreen = votingScreens:FindFirstChild(screenName)
        
        if votingScreen then
            local screenPart = votingScreen:FindFirstChild("ScreenPart")
            
            if screenPart then
                local surfaceGui = screenPart:FindFirstChild("SurfaceGui")
                
                if surfaceGui then
                    local mapName = surfaceGui:FindFirstChild("MapName")
                    
                    if mapName and mapName.Text == "MILITARY BASE" then
                        -- Found Military Base, sending vote
                        local args = {
                            "Military Base"
                        }
                        ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MapVoteCast"):FireServer(unpack(args))
                        print("Voted for Military Base!")
                        
                        -- Send MapVoteReady
                        local readyEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MapVoteReady")
                        readyEvent:FireServer()
                        print("Sent MapVoteReady!")
                        
                        return true
                    end
                end
            end
        end
    end
    
    return false
end

-- Main loop
local success = false
local maxAttempts = 20
local attempt = 0

while not success and attempt < maxAttempts do
    success = checkAndVote()
    
    if not success then
        attempt = attempt + 1
        wait(1) -- Increased delay for loading
    end
end

-- If Military Base not found after all attempts, teleport
if not success then
    print("Military Base not found, teleporting...")
    local player = Players.LocalPlayer
    TeleportService:Teleport(9503261072, player)
end
