--!strict
-- CrazyAmazy — клиентский интерфейс удара и прицела (Этап 4: прицел, камера и мобильный UX)
-- Отправляет запрос на удар по кнопке «ПИНКНУТЬ КОЛОБКА» и рисует 3D-индикатор направления.

local Players = game:GetService("Players") :: Players
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService") :: RunService
local Workspace = game:GetService("Workspace") :: Workspace

local PhysicsConfig = require(ReplicatedStorage:WaitForChild("PhysicsConfig"))

local kickRemote = ReplicatedStorage:WaitForChild("KickRequest") :: RemoteEvent
local roundStateValue = ReplicatedStorage:WaitForChild("RoundState") :: StringValue
local kickCountValue = ReplicatedStorage:WaitForChild("KickCount") :: IntValue

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local aimAngleDeg: number = PhysicsConfig.DEFAULT_KICK_ANGLE or 270
local kickPower: number = PhysicsConfig.DEFAULT_KICK_FORCE or 55
local minForce: number = PhysicsConfig.MIN_KICK_FORCE or 10
local maxForce: number = PhysicsConfig.MAX_KICK_FORCE or 100
local angleStep: number = PhysicsConfig.KICK_ANGLE_STEP or 15
local forceStep: number = PhysicsConfig.KICK_FORCE_STEP or 5
localPlayer:SetAttribute("AimAngleDeg", aimAngleDeg)

local function wrapAngle(deg: number): number
	local wrapped = deg % 360
	if wrapped < 0 then
		wrapped += 360
	end
	return wrapped
end

-- 3D-индикатор направления и силы пинка от Колобка
local aimLine = Instance.new("Part") :: Part
aimLine.Name = "KolobokAimIndicator"
aimLine.Anchored = true
aimLine.CanCollide = false
aimLine.CanQuery = false
aimLine.CanTouch = false
aimLine.CastShadow = false
aimLine.Material = Enum.Material.Neon
aimLine.Color = Color3.fromRGB(255, 196, 54)
aimLine.Size = Vector3.new(0.35, 0.15, 6)
aimLine.Transparency = 0.15
aimLine.Parent = Workspace

local function updateAimIndicator()
	local isReady = roundStateValue.Value == "ReadyToKick"
	local kolobok = Workspace:FindFirstChild("Kolobok") :: BasePart?
	if not isReady or not kolobok then
		aimLine.Transparency = 1
		return
	end

	aimLine.Transparency = 0.15
	local powerAlpha = math.clamp(
		(kickPower - minForce) / math.max(1, maxForce - minForce),
		0,
		1
	)
	local length = 4 + powerAlpha * 8
	aimLine.Size = Vector3.new(0.35, 0.15, length)

	local rad = math.rad(aimAngleDeg)
	local dir = Vector3.new(math.cos(rad), 0, math.sin(rad))
	local startPos = kolobok.Position + Vector3.new(0, 0.1, 0) + dir * (PhysicsConfig.KOLOBOK_DIAMETER * 0.5 + length * 0.5 + 0.3)
	aimLine.CFrame = CFrame.lookAt(startPos, startPos + dir)
end

RunService.RenderStepped:Connect(updateAimIndicator)

-- Мобильный и десктопный UI-конструктор
local function makeLabel(
	parent: Instance,
	size: UDim2,
	position: UDim2,
	textSize: number,
	color: Color3,
	align: Enum.TextXAlignment
): TextLabel
	local label = Instance.new("TextLabel") :: TextLabel
	label.Name = "Label"
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = color
	label.TextSize = textSize
	label.TextXAlignment = align
	label.Text = ""
	label.Parent = parent
	return label
end

local function makeButton(
	parent: Instance,
	size: UDim2,
	position: UDim2,
	text: string,
	bgColor: Color3,
	textSize: number
): TextButton
	local button = Instance.new("TextButton") :: TextButton
	button.Name = text
	button.Size = size
	button.Position = position
	button.BackgroundColor3 = bgColor
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.TextSize = textSize
	button.Text = text
	button.Parent = parent

	local corner = Instance.new("UICorner") :: UICorner
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = button

	return button
end

local screenGui = Instance.new("ScreenGui") :: ScreenGui
screenGui.Name = "KickTestGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

-- Нижняя панель по центру — удобно для большого пальца на смартфоне и не перекрывает Колобка
local panel = Instance.new("Frame") :: Frame
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Size = UDim2.fromOffset(340, 192)
panel.Position = UDim2.new(0.5, 0, 1, -16)
panel.BackgroundColor3 = Color3.fromRGB(22, 26, 34)
panel.BackgroundTransparency = 0.14
panel.BorderSizePixel = 0
panel.Parent = screenGui

local panelCorner = Instance.new("UICorner") :: UICorner
panelCorner.CornerRadius = UDim.new(0, 14)
panelCorner.Parent = panel

local statusLabel = makeLabel(
	panel,
	UDim2.new(1, -110, 0, 24),
	UDim2.fromOffset(14, 10),
	15,
	Color3.fromRGB(130, 235, 155),
	Enum.TextXAlignment.Left
)
local countLabel = makeLabel(
	panel,
	UDim2.fromOffset(96, 24),
	UDim2.new(1, -110, 0, 10),
	14,
	Color3.fromRGB(205, 212, 224),
	Enum.TextXAlignment.Right
)

local angleLabel = makeLabel(
	panel,
	UDim2.new(1, -148, 0, 40),
	UDim2.fromOffset(14, 40),
	16,
	Color3.fromRGB(240, 244, 250),
	Enum.TextXAlignment.Left
)
local angleMinus = makeButton(
	panel,
	UDim2.fromOffset(56, 40),
	UDim2.new(1, -128, 0, 40),
	"◀",
	Color3.fromRGB(58, 66, 82),
	18
)
local anglePlus = makeButton(
	panel,
	UDim2.fromOffset(56, 40),
	UDim2.new(1, -66, 0, 40),
	"▶",
	Color3.fromRGB(58, 66, 82),
	18
)

local powerLabel = makeLabel(
	panel,
	UDim2.new(1, -148, 0, 40),
	UDim2.fromOffset(14, 86),
	16,
	Color3.fromRGB(240, 244, 250),
	Enum.TextXAlignment.Left
)
local powerMinus = makeButton(
	panel,
	UDim2.fromOffset(56, 40),
	UDim2.new(1, -128, 0, 86),
	"−",
	Color3.fromRGB(58, 66, 82),
	20
)
local powerPlus = makeButton(
	panel,
	UDim2.fromOffset(56, 40),
	UDim2.new(1, -66, 0, 86),
	"+",
	Color3.fromRGB(58, 66, 82),
	20
)

local kickButton = makeButton(
	panel,
	UDim2.new(1, -24, 0, 50),
	UDim2.fromOffset(12, 132),
	"ПИНКНУТЬ КОЛОБКА",
	Color3.fromRGB(232, 118, 36),
	18
)

local function refreshLabels()
	angleLabel.Text = string.format("Прицел: %d°", aimAngleDeg)
	powerLabel.Text = string.format("Сила: %d", kickPower)
end

local function refreshState()
	local isReady = roundStateValue.Value == "ReadyToKick"
	if isReady then
		statusLabel.Text = "Готов к удару"
		statusLabel.TextColor3 = Color3.fromRGB(130, 235, 155)
		kickButton.BackgroundColor3 = Color3.fromRGB(232, 118, 36)
	else
		statusLabel.Text = "Колобок катится..."
		statusLabel.TextColor3 = Color3.fromRGB(255, 200, 100)
		kickButton.BackgroundColor3 = Color3.fromRGB(110, 114, 124)
	end
	countLabel.Text = string.format("Ударов: %d", kickCountValue.Value)
end

angleMinus.Activated:Connect(function()
	aimAngleDeg = wrapAngle(aimAngleDeg - angleStep)
	localPlayer:SetAttribute("AimAngleDeg", aimAngleDeg)
	refreshLabels()
end)

anglePlus.Activated:Connect(function()
	aimAngleDeg = wrapAngle(aimAngleDeg + angleStep)
	localPlayer:SetAttribute("AimAngleDeg", aimAngleDeg)
	refreshLabels()
end)

powerMinus.Activated:Connect(function()
	kickPower = math.clamp(kickPower - forceStep, minForce, maxForce)
	refreshLabels()
end)

powerPlus.Activated:Connect(function()
	kickPower = math.clamp(kickPower + forceStep, minForce, maxForce)
	refreshLabels()
end)

kickButton.Activated:Connect(function()
	kickRemote:FireServer(aimAngleDeg, kickPower)
end)

roundStateValue:GetPropertyChangedSignal("Value"):Connect(refreshState)
kickCountValue:GetPropertyChangedSignal("Value"):Connect(refreshState)

refreshLabels()
refreshState()
