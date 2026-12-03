--!strict
-- CrazyAmazy — клиентский ввод удара (Этап 3, упрощённый UI)
-- Этап 4 заменит это прицелом и зарядкой силы.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- --- Устойчивая загрузка модуля с fallback к дефолтным значениям -------------
local PhysicsConfig = {}
local function loadPhysicsConfig()
    local obj = ReplicatedStorage:FindFirstChild("PhysicsConfig.shared.lua") or ReplicatedStorage:FindFirstChild("PhysicsConfig")
    if obj then
        local ok, mod = pcall(require, obj)
        if ok and type(mod) == "table" then
            print("[CrazyAmazy] KickInput: PhysicsConfig загружен из ReplicatedStorage")
            return mod
        end
        warn("[CrazyAmazy] KickInput: не удалось требуить PhysicsConfig:", tostring(mod))
    end
    -- Fallback: дефолтные гипотезы (без блокировки инициализации UI)
    print("[CrazyAmazy] KickInput: PhysicsConfig не найден, используются дефолтные значения")
    return {
        STOP_SPEED_THRESHOLD = 0.5,
        STOP_HOLD_SECONDS = 1.0,
        MIN_KICK_ANGLE = 0,
        MAX_KICK_ANGLE = 360,
        MIN_KICK_FORCE = 10,
        MAX_KICK_FORCE = 100,
        KOLOBOK_MASS = 5,
        STOP_CHECK_INTERVAL = 0.05,
        FRICTION = 0.3,
        DAMPING = 0.99,
    }
end

PhysicsConfig = loadPhysicsConfig()

-- --- Состояние UI -----------------------------------------------------------
local kickRemote: RemoteEvent? = nil
local stateValue: StringValue? = nil
local countValue: IntValue? = nil

local currentAngle = 45
local currentForce = 50

-- --- Создаём GUI ------------------------------------------------------------
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "KickTestGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

local frame = Instance.new("Frame")
frame.Name = "KickFrame"
frame.Size = UDim2.new(0, 300, 0, 220)
frame.Position = UDim2.new(0.5, -150, 0.82, -110)
frame.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
frame.BorderSizePixel = 0
frame.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = frame

local title = Instance.new("TextLabel")
title.Name = "Title"
title.Size = UDim2.new(1, -20, 0, 30)
title.Position = UDim2.new(0, 10, 0, 8)
title.BackgroundTransparency = 1
title.Text = "Тест удара (Этап 3)"
title.TextColor3 = Color3.new(1, 1, 1)
title.TextScaled = true
title.Font = Enum.Font.GothamBold
title.Parent = frame

local angleLabel = Instance.new("TextLabel")
angleLabel.Name = "AngleLabel"
angleLabel.Size = UDim2.new(0, 140, 0, 26)
angleLabel.Position = UDim2.new(0, 10, 0, 44)
angleLabel.BackgroundTransparency = 1
angleLabel.Text = "Угол: 45°"
angleLabel.TextColor3 = Color3.new(1, 1, 1)
angleLabel.TextScaled = true
angleLabel.Font = Enum.Font.Gotham
angleLabel.Parent = frame

local forceLabel = Instance.new("TextLabel")
forceLabel.Name = "ForceLabel"
forceLabel.Size = UDim2.new(0, 140, 0, 26)
forceLabel.Position = UDim2.new(0, 10, 0, 76)
forceLabel.BackgroundTransparency = 1
forceLabel.Text = "Сила: 50"
forceLabel.TextColor3 = Color3.new(1, 1, 1)
forceLabel.TextScaled = true
forceLabel.Font = Enum.Font.Gotham
forceLabel.Parent = frame

local kickButton = Instance.new("TextButton")
kickButton.Name = "KickButton"
kickButton.Size = UDim2.new(0, 220, 0, 50)
kickButton.Position = UDim2.new(0.5, -110, 0, 118)
kickButton.BackgroundColor3 = Color3.fromRGB(0, 170, 80)
kickButton.Text = "ПИНКНУТЬ КОЛОБКА"
kickButton.TextColor3 = Color3.new(1, 1, 1)
kickButton.TextScaled = true
kickButton.Font = Enum.Font.GothamBold
kickButton.Parent = frame

local countLabel = Instance.new("TextLabel")
countLabel.Name = "CountLabel"
countLabel.Size = UDim2.new(0, 200, 0, 24)
countLabel.Position = UDim2.new(0, 10, 0, 182)
countLabel.BackgroundTransparency = 1
countLabel.Text = "Ударов: 0"
countLabel.TextColor3 = Color3.new(1, 1, 1)
countLabel.TextScaled = true
countLabel.Font = Enum.Font.Gotham
countLabel.Parent = frame

local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "StatusLabel"
statusLabel.Size = UDim2.new(1, -20, 0, 22)
statusLabel.Position = UDim2.new(0, 10, 0, 208)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Готов к удару"
statusLabel.TextColor3 = Color3.fromRGB(120, 255, 120)
statusLabel.TextScaled = true
statusLabel.Font = Enum.Font.Gotham
statusLabel.Parent = screenGui

-- --- RemoteEvent и значения состояния ---------------------------------------
local function ensureRemote()
    if not kickRemote then
        kickRemote = ReplicatedStorage:FindFirstChild("KickRequest")
    end
    if not stateValue then
        stateValue = ReplicatedStorage:FindFirstChild("RoundState")
    end
    if not countValue then
        countValue = ReplicatedStorage:FindFirstChild("KickCount")
    end
end

local function updateUIFromServer()
    ensureRemote()
    if stateValue then
        local ready = stateValue.Value == "ReadyToKick"
        kickButton.Active = ready
        kickButton.BackgroundColor3 = ready and Color3.fromRGB(0, 170, 80) or Color3.fromRGB(100, 100, 100)
        statusLabel.Text = ready and "Готов к удару" or "Колобк движется… подождите остановки"
        statusLabel.TextColor3 = ready and Color3.fromRGB(120, 255, 120) or Color3.fromRGB(255, 180, 120)
    end
    if countValue then
        countLabel.Text = "Ударов: " .. tostring(countValue.Value)
    end
end

-- Периодически сверяемся с сервером (состояние и счётчик)
task.spawn(function()
    while true do
        task.wait(0.2)
        updateUIFromServer()
    end
end)

local function sendKick()
    ensureRemote()
    if not kickRemote then
        warn("[CrazyAmazy] KickRequest RemoteEvent не найден")
        return
    end
    if stateValue and stateValue.Value ~= "ReadyToKick" then
        return
    end
    kickRemote:FireServer(currentAngle, currentForce)
end

-- --- Управление углами/силой и пинок ----------------------------------------
-- Клавиша F — пинок (без блокировки через gameProcessed, как на Этапе 3)
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if input.KeyCode == Enum.KeyCode.Left then
        currentAngle = math.max(PhysicsConfig.MIN_KICK_ANGLE, currentAngle - 15)
        angleLabel.Text = "Угол: " .. tostring(currentAngle) .. "°"
    elseif input.KeyCode == Enum.KeyCode.Right then
        currentAngle = math.min(PhysicsConfig.MAX_KICK_ANGLE, currentAngle + 15)
        angleLabel.Text = "Угол: " .. tostring(currentAngle) .. "°"
    elseif input.KeyCode == Enum.KeyCode.Up then
        currentForce = math.min(PhysicsConfig.MAX_KICK_FORCE, currentForce + 10)
        forceLabel.Text = "Сила: " .. tostring(currentForce)
    elseif input.KeyCode == Enum.KeyCode.Down then
        currentForce = math.max(PhysicsConfig.MIN_KICK_FORCE, currentForce - 10)
        forceLabel.Text = "Сила: " .. tostring(currentForce)
    elseif input.KeyCode == Enum.KeyCode.F then
        sendKick()
    end
end)

kickButton.MouseButton1Click:Connect(sendKick)

print("[CrazyAmazy] KickInput.client — UI удара инициализирован")
