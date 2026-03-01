local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local playerGui = player:WaitForChild("PlayerGui")

-- Find the original prompt
local promptPart = workspace:FindFirstChild("Game")
if promptPart then promptPart = promptPart:FindFirstChild("Map") end
if promptPart then promptPart = promptPart:FindFirstChild("ProximityPrompts") end
if promptPart then promptPart = promptPart:FindFirstChild("Prompt") end
if not promptPart then
	warn("Could not find the Part containing the Prompt.")
	return
end

local prompt = promptPart:FindFirstChildWhichIsA("ProximityPrompt")
if not prompt then
	warn("Could not find ProximityPrompt.")
	return
end

-- Configure Prompt
prompt.RequiresLineOfSight = false
prompt.MaxActivationDistance = 999999
prompt.HoldDuration = 999999
prompt.Enabled = true

-- Create a tiny invisible part that doesn't affect anything
local ghostPart = Instance.new("Part")
ghostPart.Name = "PromptCamPart"
ghostPart.Size = Vector3.new(0.0001, 0.0001, 0.0001)
ghostPart.Transparency = 1
ghostPart.Anchored = true
ghostPart.CanCollide = false
ghostPart.CanQuery = false
ghostPart.CanTouch = false
ghostPart.Parent = workspace

-- Attach the original prompt to this part
prompt.Parent = ghostPart

-- Update the part to always stay in front of the camera
RunService.RenderStepped:Connect(function()
	if camera and ghostPart then
		local camCF = camera.CFrame
		ghostPart.CFrame = camCF * CFrame.new(0, 0, -3) -- 3 studs in front of camera
	end
end)

-- Continuously hold the prompt
task.spawn(function()
	while true do
		if prompt and prompt.Enabled then
			pcall(function()
				prompt:InputHoldBegin()
			end)
		end
		task.wait(0.5)
	end
end)

-- Remove the prompt GUI if it exists
local function removePromptGui()
	local existed = playerGui:FindFirstChild("ProximityPrompts")
	if existed then existed:Destroy() end
	playerGui.ChildAdded:Connect(function(child)
		if child.Name == "ProximityPrompts" then
			task.wait()
			child:Destroy()
		end
	end)
end

removePromptGui()
