--!strict
-- CrazyAmazy — серверная логика Колобка и физики (Этап 3)
-- Сервер'autoritativen: создаёт Колобка и платформу, валидирует удары,
-- применяет импульс, отслеживает остановку (X/Y), ведёт счётчик ударов.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local function requireModule(parent, name)
    local obj = parent:FindFirstChild(name) or parent:FindFirstChild(name .. ".lua")
    if not obj then
        obj = parent:WaitForChild(name, 3) or parent:WaitForChild(name .. ".lua", 3)
    end
    if not obj then
        error(string.format("[CrazyAmazy] Module %q not found in %s", name, parent:GetFullName()))
    end
    return require(obj)
end

local PhysicsConfig = requireModule(ReplicatedStorage, "PhysicsConfig.shared.lua")

local KolobokService = {}

export type RoundState = "ReadyToKick" | "Moving" | "Stopped"

local REMOTE_NAME = "KickRequest"
local STATE_VALUE_NAME = "RoundState"
local COUNT_VALUE_NAME = "KickCount"

-- Состояние раунда
local state: RoundState = "ReadyToKick"
local kickCount = 0
local stopTimer = 0
local kolobok: BasePart? = nil
local platform: BasePart? = nil
local kickRemote: RemoteEvent? = nil
local stateValue: StringValue? = nil
local countValue: IntValue? = nil

local function setState(newState: RoundState): ()
	state = newState
	if stateValue then
		stateValue.Value = newState
	end
end

local function setKickCount(count: number): ()
	kickCount = count
	if countValue then
		countValue.Value = count
	end
end

function KolobokService.init(): ()
	-- Создаём платформу (плоская тестовая площадка 64x64)
	platform = Instance.new("Part")
	platform.Name = "TestPlatform"
	platform.Size = Vector3.new(64, 1, 64)
	platform.Position = Vector3.new(0, 0, 0)
	platform.Anchored = true
	platform.Material = Enum.Material.Plastic
	platform.Color = Color3.fromRGB(140, 140, 140)
	platform.Parent = workspace

	-- Бортики вокруг платформы (чтобы Колобк не улетал за край в песочнице)
	local function makeBumper(name, size, position)
		local bumper = Instance.new("Part")
		bumper.Name = name
		bumper.Size = size
		bumper.Position = position
		bumper.Anchored = true
		bumper.Material = Enum.Material.Plastic
		bumper.Color = Color3.fromRGB(80, 80, 80)
		bumper.Parent = workspace
		return bumper
	end

	makeBumper("BumperNorth", Vector3.new(66, 1, 2), Vector3.new(0, 0.5, -33))
	makeBumper("BumperSouth", Vector3.new(66, 1, 2), Vector3.new(0, 0.5, 33))
	makeBumper("BumperWest", Vector3.new(2, 1, 64), Vector3.new(-33, 0.5, 0))
	makeBumper("BumperEast", Vector3.new(2, 1, 64), Vector3.new(33, 0.5, 0))

	-- Создаём Колобк (шар)
	kolobok = Instance.new("Part")
	kolobok.Name = "Kolobok"
	kolobok.Shape = Enum.PartType.Ball
	kolobok.Size = Vector3.new(4, 4, 4)
	kolobok.Position = Vector3.new(0, 3, 0)
	kolobok.Anchored = false
	kolobok.Massless = false
	kolobok.CustomPhysicalProperties = PhysicalProperties.new(
		PhysicsConfig.KOLOBOK_MASS,
		PhysicsConfig.FRICTION, -- трение (низкое = легче катается)
		0.5 -- упругость
	)
	kolobok.Color = Color3.fromRGB(255, 200, 50)
	kolobok.Parent = workspace

	-- Значения состояния для клиента (в ReplicatedStorage)
	stateValue = Instance.new("StringValue")
	stateValue.Name = STATE_VALUE_NAME
	stateValue.Value = state
	stateValue.Parent = ReplicatedStorage

	countValue = Instance.new("IntValue")
	countValue.Name = COUNT_VALUE_NAME
	countValue.Value = 0
	countValue.Parent = ReplicatedStorage

	-- RemoteEvent для запроса удара
	kickRemote = Instance.new("RemoteEvent")
	kickRemote.Name = REMOTE_NAME
	kickRemote.Parent = ReplicatedStorage

	kickRemote.OnServerEvent:Connect(function(player: Player, angleDegrees: number, force: number)
		KolobokService.handleKickRequest(player, angleDegrees, force)
	end)

	-- Цикл отслеживания остановки (интервал 0.05 сек, не на каждый кадр)
	task.spawn(function()
		while true do
			task.wait(PhysicsConfig.STOP_CHECK_INTERVAL)
			KolobokService.updateStopTracking()
		end
	end)

	-- Плавное торможение в Heartbeat: мягкое затухание скорости, пока Колобк движется
	RunService.Heartbeat:Connect(function()
		if state ~= "Moving" then
			return
		end
		if not kolobok then
			return
		end
		local velocity = kolobok.AssemblyLinearVelocity
		-- Мягко уменьшаем горизонтальную скорость каждый кадр
		local damping = PhysicsConfig.DAMPING
		kolobok.AssemblyLinearVelocity = Vector3.new(
			velocity.X * damping,
			velocity.Y,
			velocity.Z * damping
		)
	end)

	print("[CrazyAmazy] KolobokService.init — Этап 3 physics sandbox готов")
end

function KolobokService.handleKickRequest(player: Player, angleDegrees: number, force: number): ()
	-- Валидация состояния раунда: удар только после остановки
	if state ~= "ReadyToKick" then
		warn(string.format("[CrazyAmazy] Удар отклонён: раунд не готов (state=%s)", state))
		return
	end

	-- Валидация угла
	if angleDegrees < PhysicsConfig.MIN_KICK_ANGLE or angleDegrees > PhysicsConfig.MAX_KICK_ANGLE then
		warn(string.format("[CrazyAmazy] Угол вне диапазона: %s", tostring(angleDegrees)))
		return
	end

	-- Валидация силы
	if force < PhysicsConfig.MIN_KICK_FORCE or force > PhysicsConfig.MAX_KICK_FORCE then
		warn(string.format("[CrazyAmazy] Сила вне диапазона: %s", tostring(force)))
		return
	end

	if not kolobok then
		warn("[CrazyAmazy] Колобк не создан")
		return
	end

	-- Гарантированно открепляем Колобка перед применением импульса
	kolobok.Anchored = false

	-- Применяем импульс
	local angleRad = math.rad(angleDegrees)
	local direction = Vector3.new(math.cos(angleRad), 0, math.sin(angleRad))
	local impulse = direction * force

	-- Сбрасываем линейную скорость перед новым импульсом (чтобы не накапливалось)
	kolobok.AssemblyLinearVelocity = Vector3.zero
	kolobok.AssemblyAngularVelocity = Vector3.zero
	kolobok:ApplyImpulse(impulse)

	setState("Moving")
	setKickCount(kickCount + 1)
	stopTimer = 0

	print(string.format("[CrazyAmazy] Удар #%d: угол=%.1f, сила=%.1f", kickCount + 1, angleDegrees, force))
end

function KolobokService.updateStopTracking(): ()
	if state ~= "Moving" then
		return
	end

	if not kolobok then
		return
	end

	local speed = kolobok.AssemblyLinearVelocity.Magnitude
	if speed < PhysicsConfig.STOP_SPEED_THRESHOLD then
		stopTimer += PhysicsConfig.STOP_CHECK_INTERVAL
		if stopTimer >= PhysicsConfig.STOP_HOLD_SECONDS then
			setState("Stopped")
			print(string.format("[CrazyAmazy] Колобк остановился после %d ударов", kickCount))
		end
	else
		stopTimer = 0
	end
end

function KolobokService.getState(): RoundState
	return state
end

function KolobokService.getKickCount(): number
	return kickCount
end

function KolobokService.getKolobok(): BasePart?
	return kolobok
end

return KolobokService
