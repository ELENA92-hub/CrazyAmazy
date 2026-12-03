--!strict
-- CrazyAmazy — ввод удара (Этап 3: physics sandbox)
-- Кнопка «ПИНКНУТЬ КОЛОБКА», выбор угла и силы кнопками «−» / «+».
-- Этап 4 заменит это прицелом и зарядкой силы.

local Players = game:GetService("Players") :: Players
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Имена объектов указываются без суффиксов файлов (.lua, .server.lua, .shared.lua).
local PhysicsConfig = require(ReplicatedStorage:WaitForChild("PhysicsConfig"))
local kickRemote = ReplicatedStorage:WaitForChild("KickRequest") :: RemoteEvent
local stateValue = ReplicatedStorage:WaitForChild("RoundState") :: StringValue
local countValue = ReplicatedStorage:WaitForChild("KickCount") :: IntValue

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local PANEL_WIDTH = 320
local PANEL_HEIGHT = 206
local MARGIN = 16
local ROW_HEIGHT = 44
local TAP_SIZE = 44
local GAP = 8

local READY_COLOR = Color3.fromRGB(0, 170, 80)
local MOVING_COLOR = Color3.fromRGB(100, 100, 100)
local READY_TEXT = Color3.fromRGB(120, 255, 120)
local MOVING_TEXT = Color3.fromRGB(255, 180, 120)
local WHITE = Color3.fromRGB(255, 255, 255)

local angle = PhysicsConfig.DEFAULT_KICK_ANGLE
local force = PhysicsConfig.DEFAULT_KICK_FORCE

-- --- Интерфейс --------------------------------------------------------------

local function makeLabel(
	parent: Instance,
	name: string,
	text: string,
	size: UDim2,
	position: UDim2,
	textSize: number,
	align: Enum.TextXAlignment
): TextLabel
	local label = Instance.new("TextLabel") :: TextLabel
	label.Name = name
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextColor3 = WHITE
	label.TextSize = textSize
	label.TextXAlignment = align
	label.Text = text
	label.Parent = parent
	return label
end

local function makeButton(
	parent: Instance,
	name: string,
	text: string,
	size: UDim2,
	position: UDim2,
	textSize: number
): TextButton
	local button = Instance.new("TextButton") :: TextButton
	button.Name = name
	button.Size = size
	button.Position = position
	button.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = WHITE
	button.TextSize = textSize
	button.Text = text
	button.Parent = parent

	local corner = Instance.new("UICorner") :: UICorner
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button
	return button
end

local screenGui = Instance.new("ScreenGui") :: ScreenGui
screenGui.Name = "KickTestGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

local panel = Instance.new("Frame") :: Frame
panel.Name = "KickPanel"
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Size = UDim2.new(0, PANEL_WIDTH, 0, PANEL_HEIGHT)
panel.Position = UDim2.new(0.5, 0, 1, -24)
panel.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
panel.BackgroundTransparency = 0.15
panel.BorderSizePixel = 0
panel.Parent = screenGui

local panelCorner = Instance.new("UICorner") :: UICorner
panelCorner.CornerRadius = UDim.new(0, 12)
panelCorner.Parent = panel

local valueWidth = PANEL_WIDTH - 2 * MARGIN - 2 * TAP_SIZE - 2 * GAP
local minusX = MARGIN + valueWidth + GAP
local plusX = minusX + TAP_SIZE + GAP
local angleY = 12
local forceY = angleY + ROW_HEIGHT + GAP
local kickY = forceY + ROW_HEIGHT + 12
local statusY = kickY + 56 + 6

local angleLabel = makeLabel(
	panel,
	"AngleLabel",
	"",
	UDim2.new(0, valueWidth, 0, ROW_HEIGHT),
	UDim2.new(0, MARGIN, 0, angleY),
	20,
	Enum.TextXAlignment.Left
)
local angleMinus = makeButton(
	panel,
	"AngleMinus",
	"-",
	UDim2.new(0, TAP_SIZE, 0, ROW_HEIGHT),
	UDim2.new(0, minusX, 0, angleY),
	26
)
local anglePlus = makeButton(
	panel,
	"AnglePlus",
	"+",
	UDim2.new(0, TAP_SIZE, 0, ROW_HEIGHT),
	UDim2.new(0, plusX, 0, angleY),
	26
)

local forceLabel = makeLabel(
	panel,
	"ForceLabel",
	"",
	UDim2.new(0, valueWidth, 0, ROW_HEIGHT),
	UDim2.new(0, MARGIN, 0, forceY),
	20,
	Enum.TextXAlignment.Left
)
local forceMinus = makeButton(
	panel,
	"ForceMinus",
	"-",
	UDim2.new(0, TAP_SIZE, 0, ROW_HEIGHT),
	UDim2.new(0, minusX, 0, forceY),
	26
)
local forcePlus = makeButton(
	panel,
	"ForcePlus",
	"+",
	UDim2.new(0, TAP_SIZE, 0, ROW_HEIGHT),
	UDim2.new(0, plusX, 0, forceY),
	26
)

local kickButton = makeButton(
	panel,
	"KickButton",
	"ПИНКНУТЬ КОЛОБКА",
	UDim2.new(0, PANEL_WIDTH - 2 * MARGIN, 0, 56),
	UDim2.new(0, MARGIN, 0, kickY),
	22
)
kickButton.BackgroundColor3 = READY_COLOR
kickButton.TextScaled = true

local statusLabel = makeLabel(
	panel,
	"StatusLabel",
	"",
	UDim2.new(0, 190, 0, 20),
	UDim2.new(0, MARGIN, 0, statusY),
	16,
	Enum.TextXAlignment.Left
)
local countLabel = makeLabel(
	panel,
	"CountLabel",
	"",
	UDim2.new(0, PANEL_WIDTH - 2 * MARGIN - 190, 0, 20),
	UDim2.new(0, MARGIN + 190, 0, statusY),
	16,
	Enum.TextXAlignment.Right
)

-- --- Обновление интерфейса --------------------------------------------------

local function refreshValues(): ()
	angleLabel.Text = string.format("Угол: %d°", angle)
	forceLabel.Text = string.format("Сила: %d", force)
end

local function refreshState(): ()
	local ready = stateValue.Value == "ReadyToKick"
	kickButton.BackgroundColor3 = if ready then READY_COLOR else MOVING_COLOR
	statusLabel.Text = if ready then "Готов к удару" else "Колобок катится — ждите остановки"
	statusLabel.TextColor3 = if ready then READY_TEXT else MOVING_TEXT
end

local function refreshCount(): ()
	countLabel.Text = string.format("Ударов: %d", countValue.Value)
end

local function changeAngle(delta: number): ()
	angle = math.clamp(angle + delta, PhysicsConfig.MIN_KICK_ANGLE, PhysicsConfig.MAX_KICK_ANGLE)
	refreshValues()
end

local function changeForce(delta: number): ()
	force = math.clamp(force + delta, PhysicsConfig.MIN_KICK_FORCE, PhysicsConfig.MAX_KICK_FORCE)
	refreshValues()
end

local function sendKick(): ()
	-- Кнопка остаётся нажимаемой и во время качения: так тест-кейс «повторный запрос
	-- во время движения» проверяет именно серверную блокировку. Сервер сам проверяет
	-- состояние раунда и диапазоны угла/силы.
	kickRemote:FireServer(angle, force)
end

angleMinus.Activated:Connect(function()
	changeAngle(-PhysicsConfig.KICK_ANGLE_STEP)
end)
anglePlus.Activated:Connect(function()
	changeAngle(PhysicsConfig.KICK_ANGLE_STEP)
end)
forceMinus.Activated:Connect(function()
	changeForce(-PhysicsConfig.KICK_FORCE_STEP)
end)
forcePlus.Activated:Connect(function()
	changeForce(PhysicsConfig.KICK_FORCE_STEP)
end)
kickButton.Activated:Connect(sendKick)

stateValue:GetPropertyChangedSignal("Value"):Connect(refreshState)
countValue:GetPropertyChangedSignal("Value"):Connect(refreshCount)

refreshValues()
refreshState()
refreshCount()

print("[CrazyAmazy] KickInput: интерфейс удара готов")
