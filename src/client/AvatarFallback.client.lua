--!strict
-- Ручной локальный запасной вид, если Studio не загрузила mesh аватара.
-- Не меняет настоящего персонажа, его физику, одежду или сохранённый профиль.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = Instance.new("ScreenGui")
gui.Name = "AvatarFallbackGui"
gui.ResetOnSpawn = false
gui.Parent = playerGui

local button = Instance.new("TextButton")
button.Name = "ToggleFallback"
button.Size = UDim2.fromOffset(138, 40)
button.Position = UDim2.new(0, 8, 1, -250)
button.BackgroundColor3 = Color3.fromRGB(90, 86, 136)
button.TextColor3 = Color3.new(1, 1, 1)
button.Font = Enum.Font.GothamBold
button.TextSize = 13
button.TextWrapped = true
button.Text = "Показать персонажа"
button.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 9)
corner.Parent = button

local enabled = false
local folder: Folder? = nil
local currentCharacter: Model? = nil
local bodies: { [string]: Part } = {}
local extra: { [string]: Part } = {}

local function clearVisual()
	if folder then folder:Destroy() folder = nil end
	table.clear(bodies)
	table.clear(extra)
	currentCharacter = nil
end

local function part(name: string, color: Color3, shape: Enum.PartType?): Part
	local visual = Instance.new("Part")
	visual.Name = name
	visual.Anchored = true
	visual.CanCollide = false
	visual.CanTouch = false
	visual.CanQuery = false
	visual.CastShadow = false
	visual.Material = Enum.Material.SmoothPlastic
	visual.Color = color
	if shape then visual.Shape = shape end
	visual.Parent = folder
	return visual
end

local skin = Color3.fromRGB(239, 190, 153)
local clothes = Color3.fromRGB(222, 110, 143)
local trousers = Color3.fromRGB(76, 104, 153)
local hair = Color3.fromRGB(102, 62, 36)
local dark = Color3.fromRGB(47, 32, 29)
local names = {
	"Head", "Torso", "UpperTorso", "LowerTorso", "Left Arm", "Right Arm", "Left Leg", "Right Leg",
	"LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand",
	"LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot",
}

local function createVisual(character: Model)
	clearVisual()
	if not enabled or player.Character ~= character then return end
	currentCharacter = character
	folder = Instance.new("Folder")
	folder.Name = "CrazyAmazyLocalAvatarFallback"
	folder.Parent = Workspace
	for _, name in ipairs(names) do
		local source = character:FindFirstChild(name)
		if source and source:IsA("BasePart") then
			local color = if name == "Head" or string.find(name, "Hand") then skin
				elseif string.find(name, "Leg") or string.find(name, "Foot") then trousers
				else clothes
			local visual = part(name, color, if name == "Head" then Enum.PartType.Ball else nil)
			visual.Size = source.Size
			visual.CFrame = source.CFrame
			bodies[name] = visual
		end
	end
	if bodies.Head then
		extra.Hair = part("Hair", hair, Enum.PartType.Ball)
		extra.EyeLeft = part("EyeLeft", dark, Enum.PartType.Ball)
		extra.EyeRight = part("EyeRight", dark, Enum.PartType.Ball)
	end
end

button.Activated:Connect(function()
	enabled = not enabled
	button.Text = if enabled then "Скрыть простой вид" else "Показать персонажа"
	if enabled and player.Character then
		createVisual(player.Character)
	else
		clearVisual()
	end
end)

player.CharacterAdded:Connect(function(character)
	clearVisual()
	if enabled then
		task.spawn(function()
			character:WaitForChild("HumanoidRootPart", 10)
			character:WaitForChild("Head", 10)
			-- Тело R15 может появиться немного позже головы.
			task.wait(0.5)
			if enabled and player.Character == character then createVisual(character) end
		end)
	end
end)
player.CharacterRemoving:Connect(clearVisual)

RunService.RenderStepped:Connect(function()
	local character = currentCharacter
	if not enabled or not character then return end
	for name, visual in pairs(bodies) do
		local source = character:FindFirstChild(name)
		if source and source:IsA("BasePart") then
			visual.Size = source.Size
			visual.CFrame = source.CFrame
			visual.Transparency = 0
		else
			visual.Transparency = 1
		end
	end
	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		local size = head.Size
		local cap = extra.Hair
		if cap then
			cap.Size = Vector3.new(size.X * 1.05, size.Y * 0.42, size.Z * 1.05)
			cap.CFrame = head.CFrame * CFrame.new(0, size.Y * 0.42, 0)
		end
		for _, eye in ipairs({{ "EyeLeft", -1 }, { "EyeRight", 1 }}) do
			local p = extra[eye[1] :: string]
			if p then
				local side = eye[2] :: number
				p.Size = Vector3.new(0.12, 0.15, 0.09)
				p.CFrame = head.CFrame * CFrame.new(side * size.X * 0.2, size.Y * 0.05, -size.Z * 0.49)
			end
		end
	end
end)
