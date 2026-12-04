--!strict
-- CrazyAmazy — клиентский HUD полной игры
-- Прицел и удар (Этап 4) + энергия, фаза Лисы, уровни, крошки, колесо,
-- витрина косметики, экраны победы/поражения. Клиент только отображает
-- серверное состояние и отправляет запросы; баланс считает сервер.

local Players = game:GetService("Players") :: Players
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService") :: RunService
local Workspace = game:GetService("Workspace") :: Workspace

local PhysicsConfig = require(ReplicatedStorage:WaitForChild("PhysicsConfig"))
local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local rn = GameConfig.Remotes or {}
local vn = GameConfig.Values or {}

local kickRemote = ReplicatedStorage:WaitForChild(tostring(rn.Kick or "KickRequest")) :: RemoteEvent
local resetRemote = ReplicatedStorage:WaitForChild(tostring(rn.Reset or "ResetRequest")) :: RemoteEvent
local wheelRemote = ReplicatedStorage:WaitForChild(tostring(rn.SpinWheel or "SpinWheelRequest")) :: RemoteEvent
local buyRemote = ReplicatedStorage:WaitForChild(tostring(rn.BuyCosmetic or "BuyCosmeticRequest")) :: RemoteEvent
local equipRemote = ReplicatedStorage:WaitForChild(tostring(rn.EquipCosmetic or "EquipCosmeticRequest")) :: RemoteEvent

local roundStateValue = ReplicatedStorage:WaitForChild(tostring(vn.RoundState or "RoundState")) :: StringValue
local kickCountValue = ReplicatedStorage:WaitForChild(tostring(vn.KickCount or "KickCount")) :: IntValue
local energyValue = ReplicatedStorage:WaitForChild(tostring(vn.Energy or "EnergyValue")) :: IntValue
local maxEnergyValue = ReplicatedStorage:WaitForChild(tostring(vn.MaxEnergy or "MaxEnergyValue")) :: IntValue
local levelValue = ReplicatedStorage:WaitForChild(tostring(vn.Level or "LevelValue")) :: IntValue
local runCrumbsValue = ReplicatedStorage:WaitForChild(tostring(vn.RunCrumbs or "RunCrumbsValue")) :: IntValue
local roundPhaseValue = ReplicatedStorage:WaitForChild(tostring(vn.RoundPhase or "RoundPhase")) :: StringValue
local foxPhaseValue = ReplicatedStorage:WaitForChild(tostring(vn.FoxPhase or "FoxPhase")) :: NumberValue
local foxOpenValue = ReplicatedStorage:WaitForChild(tostring(vn.FoxMouthOpen or "FoxMouthOpen")) :: BoolValue
local wheelResultValue = ReplicatedStorage:WaitForChild(tostring(vn.WheelResult or "WheelResultValue")) :: StringValue
local messageValue = ReplicatedStorage:WaitForChild(tostring(vn.Message or "MessageValue")) :: StringValue
local messageSeq = ReplicatedStorage:WaitForChild(tostring(vn.MessageSeq or "MessageSeq")) :: IntValue

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local aimAngleDeg: number = PhysicsConfig.DEFAULT_KICK_ANGLE or 270
local kickPower: number = PhysicsConfig.DEFAULT_KICK_FORCE or 55
local minForce: number = PhysicsConfig.MIN_KICK_FORCE or 10
local maxForce: number = PhysicsConfig.MAX_KICK_FORCE or 100
local angleStep: number = PhysicsConfig.KICK_ANGLE_STEP or 15
local forceStep: number = PhysicsConfig.KICK_FORCE_STEP or 5
localPlayer:SetAttribute("AimAngleDeg", aimAngleDeg)
localPlayer:SetAttribute("CameraMode", "Ball")

local function wrapAngle(deg: number): number
	local wrapped = deg % 360
	if wrapped < 0 then
		wrapped += 360
	end
	return wrapped
end

-- 3D-индикатор направления и силы пинка от Колобка.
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
	local powerAlpha = math.clamp((kickPower - minForce) / math.max(1, maxForce - minForce), 0, 1)
	local length = 4 + powerAlpha * 8
	aimLine.Size = Vector3.new(0.35, 0.15, length)
	local rad = math.rad(aimAngleDeg)
	local dir = Vector3.new(math.cos(rad), 0, math.sin(rad))
	local startPos = kolobok.Position + Vector3.new(0, 0.1, 0) + dir * ((PhysicsConfig.KOLOBOK_DIAMETER or 4) * 0.5 + length * 0.5 + 0.3)
	aimLine.CFrame = CFrame.lookAt(startPos, startPos + dir)
end

RunService.RenderStepped:Connect(updateAimIndicator)

-- --- UI-конструктор ----------------------------------------------------------

local function makeLabel(parent: Instance, size: UDim2, position: UDim2, textSize: number, color: Color3, align: Enum.TextXAlignment): TextLabel
	local label = Instance.new("TextLabel") :: TextLabel
	label.Name = "Label"
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = color
	label.TextSize = textSize
	label.TextScaled = true
	label.TextXAlignment = align
	label.Text = ""
	label.Parent = parent
	return label
end

local function makeButton(parent: Instance, size: UDim2, position: UDim2, text: string, bgColor: Color3, textSize: number): TextButton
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

local function makeFrame(parent: Instance, size: UDim2, position: UDim2, bg: Color3, transparency: number): Frame
	local frame = Instance.new("Frame") :: Frame
	frame.Name = "Frame"
	frame.Size = size
	frame.Position = position
	frame.BackgroundColor3 = bg
	frame.BackgroundTransparency = transparency
	frame.BorderSizePixel = 0
	frame.Parent = parent
	local corner = Instance.new("UICorner") :: UICorner
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = frame
	return frame
end

local screenGui = Instance.new("ScreenGui") :: ScreenGui
screenGui.Name = "CrazyAmazyGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

-- Верхняя панель: уровень, энергия, крошки, фаза Лисы.
local topPanel = makeFrame(screenGui, UDim2.fromOffset(360, 80), UDim2.new(1, -8, 0, 90), Color3.fromRGB(22, 26, 34), 0.14)
topPanel.AnchorPoint = Vector2.new(1, 0)
local levelLabel = makeLabel(topPanel, UDim2.new(0.3, 0, 0, 24), UDim2.fromOffset(12, 6), 16, Color3.fromRGB(255, 220, 120), Enum.TextXAlignment.Left)
local crumbsLabel = makeLabel(topPanel, UDim2.new(0.35, 0, 0, 24), UDim2.new(0.32, 0, 0, 6), 15, Color3.fromRGB(255, 200, 60), Enum.TextXAlignment.Left)
local bestLabel = makeLabel(topPanel, UDim2.new(0.35, 0, 0, 24), UDim2.new(0.65, 0, 0, 6), 15, Color3.fromRGB(205, 212, 224), Enum.TextXAlignment.Right)

local energyLabel = makeLabel(topPanel, UDim2.new(0.5, 0, 0, 22), UDim2.fromOffset(12, 32), 14, Color3.fromRGB(120, 220, 255), Enum.TextXAlignment.Left)
local energyBarBg = makeFrame(topPanel, UDim2.new(0.5, -16, 0, 14), UDim2.fromOffset(12, 54), Color3.fromRGB(50, 56, 68), 0)
local energyBarFill = makeFrame(energyBarBg, UDim2.new(1, 0, 1, 0), UDim2.fromOffset(0, 0), Color3.fromRGB(80, 200, 255), 0)

local foxLabel = makeLabel(topPanel, UDim2.new(0.5, -12, 0, 22), UDim2.new(0.5, 0, 0, 32), 14, Color3.fromRGB(255, 150, 120), Enum.TextXAlignment.Left)
local foxBarBg = makeFrame(topPanel, UDim2.new(0.5, -16, 0, 14), UDim2.new(0.5, 0, 0, 54), Color3.fromRGB(50, 56, 68), 0)
local foxBarFill = makeFrame(foxBarBg, UDim2.new(0.5, 0, 1, 0), UDim2.fromOffset(0, 0), Color3.fromRGB(255, 120, 80), 0)

-- Сообщение по центру сверху.
local messageLabel = makeLabel(screenGui, UDim2.new(0.65, 0, 0, 30), UDim2.new(0.35, 0, 0, 174), 16, Color3.fromRGB(255, 240, 180), Enum.TextXAlignment.Center)
messageLabel.BackgroundColor3 = Color3.fromRGB(22, 26, 34)
messageLabel.BackgroundTransparency = 0.3
messageLabel.Visible = false

-- Нижняя панель прицела (как в Этапе 4).
local panel = makeFrame(screenGui, UDim2.fromOffset(250, 198), UDim2.new(1, -8, 1, -8), Color3.fromRGB(22, 26, 34), 0.14)
panel.AnchorPoint = Vector2.new(1, 1)
local panelScale = Instance.new("UIScale")
panelScale.Parent = panel
local topScale = Instance.new("UIScale")
topScale.Parent = topPanel
local function resizeHud()
	local camera = Workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(800, 600)
	panelScale.Scale = math.clamp(math.min(viewport.X / 520, viewport.Y / 430), 0.65, 1)
	topScale.Scale = math.clamp(math.min(viewport.X / 650, viewport.Y / 450), 0.65, 1)
end
resizeHud()
if Workspace.CurrentCamera then Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(resizeHud) end
local statusLabel = makeLabel(panel, UDim2.new(1, -110, 0, 24), UDim2.fromOffset(14, 10), 15, Color3.fromRGB(130, 235, 155), Enum.TextXAlignment.Left)
local countLabel = makeLabel(panel, UDim2.fromOffset(96, 24), UDim2.new(1, -110, 0, 10), 14, Color3.fromRGB(205, 212, 224), Enum.TextXAlignment.Right)
local angleLabel = makeLabel(panel, UDim2.new(1, -148, 0, 40), UDim2.fromOffset(10, 34), 14, Color3.fromRGB(240, 244, 250), Enum.TextXAlignment.Left)
local angleMinus = makeButton(panel, UDim2.fromOffset(48, 36), UDim2.new(1, -108, 0, 32), "◀", Color3.fromRGB(58, 66, 82), 18)
local anglePlus = makeButton(panel, UDim2.fromOffset(48, 36), UDim2.new(1, -54, 0, 32), "▶", Color3.fromRGB(58, 66, 82), 18)
local powerLabel = makeLabel(panel, UDim2.new(1, -148, 0, 40), UDim2.fromOffset(10, 74), 14, Color3.fromRGB(240, 244, 250), Enum.TextXAlignment.Left)
local powerMinus = makeButton(panel, UDim2.fromOffset(48, 36), UDim2.new(1, -108, 0, 72), "−", Color3.fromRGB(58, 66, 82), 20)
local powerPlus = makeButton(panel, UDim2.fromOffset(48, 36), UDim2.new(1, -54, 0, 72), "+", Color3.fromRGB(58, 66, 82), 20)
local costLabel = makeLabel(panel, UDim2.new(1, -24, 0, 20), UDim2.fromOffset(10, 112), 13, Color3.fromRGB(150, 200, 255), Enum.TextXAlignment.Left)
local kickButton = makeButton(panel, UDim2.new(1, -24, 0, 50), UDim2.fromOffset(12, 138), "ПИНКНУТЬ", Color3.fromRGB(232, 118, 36), 18)

-- Кнопки действий справа.
local foxViewButton = makeButton(screenGui, UDim2.fromOffset(130, 44), UDim2.new(0, 8, 1, -154), "Взгляд на Лису", Color3.fromRGB(58, 66, 82), 14)
local wheelButton = makeButton(screenGui, UDim2.fromOffset(130, 44), UDim2.new(0, 8, 1, -104), "Колесо Фортуны", Color3.fromRGB(120, 80, 180), 14)
local shopButton = makeButton(screenGui, UDim2.fromOffset(130, 44), UDim2.new(0, 8, 1, -54), "Печь / Витрина", Color3.fromRGB(180, 120, 40), 14)
local wheelLabel = makeLabel(screenGui, UDim2.fromOffset(130, 40), UDim2.new(0, 8, 1, -198), 13, Color3.fromRGB(220, 200, 255), Enum.TextXAlignment.Center)

-- Экран победы/поражения.
local endPanel = makeFrame(screenGui, UDim2.fromOffset(320, 220), UDim2.new(0.5, -160, 0.5, -110), Color3.fromRGB(22, 26, 34), 0.05)
endPanel.Visible = false
local endTitle = makeLabel(endPanel, UDim2.new(1, -24, 0, 36), UDim2.fromOffset(12, 12), 22, Color3.fromRGB(255, 220, 120), Enum.TextXAlignment.Center)
local endStats = makeLabel(endPanel, UDim2.new(1, -24, 0, 60), UDim2.fromOffset(12, 52), 15, Color3.fromRGB(240, 244, 250), Enum.TextXAlignment.Center)
local nextButton = makeButton(endPanel, UDim2.new(1, -24, 0, 48), UDim2.fromOffset(12, 118), "Следующий уровень", Color3.fromRGB(60, 170, 90), 16)
local retryButton = makeButton(endPanel, UDim2.new(1, -24, 0, 48), UDim2.fromOffset(12, 172), "Попробовать снова", Color3.fromRGB(232, 118, 36), 16)

-- Витрина (Печь).
local shopPanel = makeFrame(screenGui, UDim2.fromOffset(320, 300), UDim2.new(0.5, -160, 0.5, -150), Color3.fromRGB(22, 26, 34), 0.05)
shopPanel.Visible = false
local shopTitle = makeLabel(shopPanel, UDim2.new(1, -24, 0, 30), UDim2.fromOffset(12, 10), 18, Color3.fromRGB(255, 220, 120), Enum.TextXAlignment.Center)
local shopList = Instance.new("Frame") :: Frame
shopList.Name = "ShopList"
shopList.Size = UDim2.new(1, -24, 0, 200)
shopList.Position = UDim2.fromOffset(12, 48)
shopList.BackgroundTransparency = 1
shopList.Parent = shopPanel
local shopClose = makeButton(shopPanel, UDim2.new(1, -24, 0, 40), UDim2.fromOffset(12, 254), "Закрыть", Color3.fromRGB(58, 66, 82), 15)

-- Подсказка обучения.
local hintLabel = makeLabel(screenGui, UDim2.new(0.9, 0, 0, 26), UDim2.new(0.05, 0, 1, -270), 14, Color3.fromRGB(200, 210, 230), Enum.TextXAlignment.Center)
hintLabel.Visible = false
hintLabel.Text = "Выбери угол и силу, нажми ПИНКНУТЬ. Цель — пасть Лисы за минимум ударов!"

-- --- Обновление HUD ----------------------------------------------------------

local function refreshAimLabels()
	angleLabel.Text = string.format("Прицел: %d°", aimAngleDeg)
	powerLabel.Text = string.format("Сила: %d", kickPower)
	costLabel.Text = string.format("Цена удара: %d энергии", GameConfig.energyCostForForce(kickPower))
end

local function refreshTop()
	local lvl = levelValue.Value or 1
	local energy = energyValue.Value or 0
	local maxE = maxEnergyValue.Value or 100
	levelLabel.Text = string.format("Уровень %d", lvl)
	energyLabel.Text = string.format("Энергия: %d / %d", energy, maxE)
	local frac = if maxE > 0 then math.clamp(energy / maxE, 0, 1) else 0
	energyBarFill.Size = UDim2.new(frac, 0, 1, 0)
	local crumbs = 0
	local best = 0
	local stats = localPlayer:FindFirstChild("leaderstats")
	if stats then
		local c = stats:FindFirstChild("Crumbs")
		if c and c:IsA("IntValue") then
			crumbs = (c :: IntValue).Value
		end
		local b = stats:FindFirstChild("BestKicks")
		if b and b:IsA("IntValue") then
			best = (b :: IntValue).Value
		end
	end
	crumbsLabel.Text = string.format("Крошки: %d (+%d за забег)", crumbs, runCrumbsValue.Value or 0)
	bestLabel.Text = if best > 0 then string.format("Лучший: %d ударов", best) else "Лучший: —"
end

local function refreshFox()
	local phase = foxPhaseValue.Value or 0.5
	foxBarFill.Size = UDim2.new(math.clamp(phase, 0, 1), 0, 1, 0)
	if foxOpenValue.Value then
		foxLabel.Text = "Пасть по центру! Бей сейчас!"
		foxBarFill.BackgroundColor3 = Color3.fromRGB(120, 255, 140)
	else
		foxLabel.Text = "Пасть уводит... жди центра"
		foxBarFill.BackgroundColor3 = Color3.fromRGB(255, 120, 80)
	end
end

local function refreshState()
	local isReady = roundStateValue.Value == "ReadyToKick"
	local phase = roundPhaseValue.Value or "Playing"
	if phase == "Won" then
		statusLabel.Text = "Победа!"
		statusLabel.TextColor3 = Color3.fromRGB(130, 235, 155)
	elseif phase == "Lost" then
		statusLabel.Text = "Поражение"
		statusLabel.TextColor3 = Color3.fromRGB(255, 120, 120)
	elseif isReady then
		statusLabel.Text = "Готов к удару"
		statusLabel.TextColor3 = Color3.fromRGB(130, 235, 155)
	else
		statusLabel.Text = "Колобок катится..."
		statusLabel.TextColor3 = Color3.fromRGB(255, 200, 100)
	end
	countLabel.Text = string.format("Ударов: %d", kickCountValue.Value or 0)
	-- Экран конца раунда.
	if phase == "Won" then
		endPanel.Visible = true
		endTitle.Text = "Победа!"
		endStats.Text = string.format("Ударов: %d\nКрошек за забег: %d", kickCountValue.Value or 0, runCrumbsValue.Value or 0)
		nextButton.Visible = true
		retryButton.Visible = true
	elseif phase == "Lost" then
		endPanel.Visible = true
		endTitle.Text = "Поражение"
		endStats.Text = string.format("Ударов: %d\nКрошки забега сохранены: %d", kickCountValue.Value or 0, runCrumbsValue.Value or 0)
		nextButton.Visible = false
		retryButton.Visible = true
	else
		endPanel.Visible = false
	end
	refreshTop()
end

local lastMessageSeq = 0
local function refreshMessage()
	local seq = messageSeq.Value or 0
	if seq == lastMessageSeq then
		return
	end
	lastMessageSeq = seq
	local text = messageValue.Value or ""
	messageLabel.Text = text
	messageLabel.Visible = text ~= ""
	if text ~= "" then
		task.delay(4, function()
			if (messageSeq.Value or 0) == seq then
				messageLabel.Text = ""
				messageLabel.Visible = false
			end
		end)
	end
end

local function refreshWheel()
	local text = wheelResultValue.Value or ""
	if text ~= "" then
		wheelLabel.Text = text
	end
end

local function rebuildShop()
	shopList:ClearAllChildren()
	local y = 0
	local list = GameConfig.Cosmetics or {}
	for _, item in ipairs(list) do
		local row = Instance.new("Frame") :: Frame
		row.Name = "Row"
		row.Size = UDim2.new(1, 0, 0, 44)
		row.Position = UDim2.fromOffset(0, y)
		row.BackgroundTransparency = 1
		row.Parent = shopList
		local nameLabel = makeLabel(row, UDim2.new(0.55, 0, 1, 0), UDim2.fromOffset(0, 0), 14, Color3.fromRGB(240, 244, 250), Enum.TextXAlignment.Left)
		nameLabel.Text = string.format("%s (%d)", tostring(item.Name or item.Id or "?"), (item.Price or 0) :: number)
		local id = tostring(item.Id or "default")
		local buyBtn = makeButton(row, UDim2.new(0.2, 0, 0, 36), UDim2.new(0.58, 0, 0, 4), "Купить", Color3.fromRGB(180, 120, 40), 13)
		local equipBtn = makeButton(row, UDim2.new(0.2, 0, 0, 36), UDim2.new(0.8, 0, 0, 4), "Выбрать", Color3.fromRGB(60, 140, 90), 13)
		buyBtn.Activated:Connect(function()
			buyRemote:FireServer(id)
		end)
		equipBtn.Activated:Connect(function()
			equipRemote:FireServer(id)
		end)
		y += 48
	end
end

-- --- События -----------------------------------------------------------------

angleMinus.Activated:Connect(function()
	aimAngleDeg = wrapAngle(aimAngleDeg - angleStep)
	localPlayer:SetAttribute("AimAngleDeg", aimAngleDeg)
	refreshAimLabels()
end)

anglePlus.Activated:Connect(function()
	aimAngleDeg = wrapAngle(aimAngleDeg + angleStep)
	localPlayer:SetAttribute("AimAngleDeg", aimAngleDeg)
	refreshAimLabels()
end)

powerMinus.Activated:Connect(function()
	kickPower = math.clamp(kickPower - forceStep, minForce, maxForce)
	refreshAimLabels()
end)

powerPlus.Activated:Connect(function()
	kickPower = math.clamp(kickPower + forceStep, minForce, maxForce)
	refreshAimLabels()
end)

kickButton.Activated:Connect(function()
	kickRemote:FireServer(aimAngleDeg, kickPower)
end)

nextButton.Activated:Connect(function()
	resetRemote:FireServer("next")
end)

retryButton.Activated:Connect(function()
	resetRemote:FireServer("retry")
end)

wheelButton.Activated:Connect(function()
	wheelRemote:FireServer()
end)

foxViewButton.Activated:Connect(function()
	local mode = localPlayer:GetAttribute("CameraMode")
	if mode == "Fox" then
		localPlayer:SetAttribute("CameraMode", "Ball")
		foxViewButton.Text = "Взгляд на Лису"
	else
		localPlayer:SetAttribute("CameraMode", "Fox")
		foxViewButton.Text = "Взгляд на Колобка"
	end
end)

shopButton.Activated:Connect(function()
	shopPanel.Visible = not shopPanel.Visible
	if shopPanel.Visible then
		rebuildShop()
	end
end)

shopClose.Activated:Connect(function()
	shopPanel.Visible = false
end)

roundStateValue:GetPropertyChangedSignal("Value"):Connect(refreshState)
kickCountValue:GetPropertyChangedSignal("Value"):Connect(refreshState)
energyValue:GetPropertyChangedSignal("Value"):Connect(refreshTop)
maxEnergyValue:GetPropertyChangedSignal("Value"):Connect(refreshTop)
levelValue:GetPropertyChangedSignal("Value"):Connect(refreshTop)
runCrumbsValue:GetPropertyChangedSignal("Value"):Connect(refreshTop)
roundPhaseValue:GetPropertyChangedSignal("Value"):Connect(refreshState)
foxPhaseValue:GetPropertyChangedSignal("Value"):Connect(refreshFox)
foxOpenValue:GetPropertyChangedSignal("Value"):Connect(refreshFox)
wheelResultValue:GetPropertyChangedSignal("Value"):Connect(refreshWheel)
messageSeq:GetPropertyChangedSignal("Value"):Connect(refreshMessage)

local stats = localPlayer:WaitForChild("leaderstats", 10)
if stats then
	stats.ChildAdded:Connect(refreshTop)
	for _, child in ipairs(stats:GetChildren()) do
		if child:IsA("IntValue") then
			(child :: IntValue):GetPropertyChangedSignal("Value"):Connect(refreshTop)
		end
	end
end

refreshAimLabels()
refreshState()
refreshTop()
refreshFox()
refreshMessage()
