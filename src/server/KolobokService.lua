--!strict
-- CrazyAmazy — серверная логика Колобка (Этап 3: physics sandbox)
--
-- Сервер авторитативен: создаёт площадку и Колобка, проверяет запросы на удар,
-- задаёт стартовую скорость, плавно тормозит шар и после остановки возвращает
-- состояние «ReadyToKick», чтобы Колобка можно было пиннуть снова.
-- Физика считается на сервере (SetNetworkOwner(nil)) — клиент не может подвинуть шар.

local Players = game:GetService("Players") :: Players
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService") :: RunService
local Workspace = game:GetService("Workspace") :: Workspace

local PhysicsConfig = require(ReplicatedStorage:WaitForChild("PhysicsConfig"))

local KolobokService = {}

export type RoundState = "ReadyToKick" | "Moving"

local REMOTE_NAME = "KickRequest"
local STATE_VALUE_NAME = "RoundState"
local COUNT_VALUE_NAME = "KickCount"

-- Защита RemoteEvent: минимальный интервал между запросами одного игрока (сек).
local KICK_COOLDOWN = 0.25
-- Чтобы отклонённые запросы не засоряли Output (сек).
local REJECT_WARN_COOLDOWN = 2
-- Зазор между Колобком и площадкой при создании (studs).
local START_GAP = 0.05

local PLATFORM_COLOR = Color3.fromRGB(140, 140, 140)
local BUMPER_COLOR = Color3.fromRGB(80, 80, 80)
local KOLOBOK_COLOR = Color3.fromRGB(255, 200, 50)

local state: RoundState = "ReadyToKick"
local kickCount = 0
local initialized = false

-- Счётчики текущего качения (секунды физического времени, накапливаются по dt).
local timeSinceKick = 0
local timeBelowThreshold = 0
local kickStartPosition = Vector3.zero

local kolobok: Part? = nil
local startPosition = Vector3.zero
local kickRemote: RemoteEvent? = nil
local stateValue: StringValue? = nil
local countValue: IntValue? = nil

local lastRequestAt: { [Player]: number } = {}
local lastRejectWarnAt: { [Player]: number } = {}

-- --- Состояние и счётчик ----------------------------------------------------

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

-- --- Создание песочницы -----------------------------------------------------

local function makePart(name: string, size: Vector3, position: Vector3, color: Color3): Part
	local part = Instance.new("Part") :: Part
	part.Name = name
	part.Size = size
	part.Position = position
	part.Anchored = true
	part.Material = Enum.Material.Plastic
	part.Color = color
	part.Parent = Workspace
	return part
end

local function disableOtherSpawnLocations(): ()
	-- Песочница должна запускать игроков рядом с Колобком, поэтому на время
	-- сессии отключаем точки появления исходного плейса (только в рантайме).
	for _, descendant in ipairs(Workspace:GetDescendants()) do
		if descendant:IsA("SpawnLocation") then
			local spawn = descendant :: SpawnLocation
			spawn.Enabled = false
		end
	end
end

local function buildSandbox(): Part
	local world = PhysicsConfig.World
	local origin = world.ORIGIN
	local thickness = world.PLATFORM_THICKNESS

	-- Плоская тестовая площадка; ORIGIN — центр её верхней грани.
	makePart(
		"TestPlatform",
		Vector3.new(world.PLATFORM_SIZE, thickness, world.PLATFORM_SIZE),
		origin - Vector3.new(0, thickness / 2, 0),
		PLATFORM_COLOR
	)

	-- Бортики по краям: удерживают Колобка на площадке. Верх бортика выше центра
	-- шара, поэтому шар отражается от вертикальной грани и не перепрыгивает.
	local half = world.PLATFORM_SIZE / 2
	local bumperThickness = world.BUMPER_THICKNESS
	local bumperHeight = world.BUMPER_HEIGHT
	local offset = half + bumperThickness / 2
	local bumperY = origin.Y - thickness + bumperHeight / 2
	local longSize = Vector3.new(world.PLATFORM_SIZE + 2 * bumperThickness, bumperHeight, bumperThickness)
	local shortSize = Vector3.new(bumperThickness, bumperHeight, world.PLATFORM_SIZE)

	makePart("BumperNorth", longSize, Vector3.new(origin.X, bumperY, origin.Z - offset), BUMPER_COLOR)
	makePart("BumperSouth", longSize, Vector3.new(origin.X, bumperY, origin.Z + offset), BUMPER_COLOR)
	makePart("BumperWest", shortSize, Vector3.new(origin.X - offset, bumperY, origin.Z), BUMPER_COLOR)
	makePart("BumperEast", shortSize, Vector3.new(origin.X + offset, bumperY, origin.Z), BUMPER_COLOR)

	-- Точка появления игроков на площадке: невидимая и неколлидирующая,
	-- чтобы не мешать качению Колобка.
	disableOtherSpawnLocations()
	local spawn = Instance.new("SpawnLocation") :: SpawnLocation
	spawn.Name = "SandboxSpawn"
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.Position = origin + world.SPAWN_OFFSET + Vector3.new(0, 0.5, 7)
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Enabled = true
	spawn.Parent = Workspace

	-- Колобок: шар с заданной массой. Плотность = масса / объём шара.
	local diameter = PhysicsConfig.KOLOBOK_DIAMETER
	local radius = diameter / 2
	local volume = (4 / 3) * math.pi * radius ^ 3
	local density = PhysicsConfig.KOLOBOK_MASS / volume

	local ball = Instance.new("Part") :: Part
	ball.Name = "Kolobok"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(diameter, diameter, diameter)
	ball.Position = origin + Vector3.new(0, radius + START_GAP, 0)
	ball.Anchored = true
	ball.CustomPhysicalProperties =
		PhysicalProperties.new(density, PhysicsConfig.KOLOBOK_FRICTION, PhysicsConfig.KOLOBOK_ELASTICITY)
	ball.Color = KOLOBOK_COLOR
	ball.Parent = Workspace

	startPosition = ball.Position
	return ball
end

-- --- Физика качения ---------------------------------------------------------

local function kickSpeedForForce(force: number): number
	local forceSpan = PhysicsConfig.MAX_KICK_FORCE - PhysicsConfig.MIN_KICK_FORCE
	local speedSpan = PhysicsConfig.MAX_KICK_SPEED - PhysicsConfig.MIN_KICK_SPEED
	if forceSpan <= 0 then
		return PhysicsConfig.MIN_KICK_SPEED
	end
	local t = (force - PhysicsConfig.MIN_KICK_FORCE) / forceSpan
	return PhysicsConfig.MIN_KICK_SPEED + speedSpan * t
end

local function applyBraking(ball: Part, dt: number): ()
	local velocity = ball.AssemblyLinearVelocity
	local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
	local speed = horizontal.Magnitude
	if speed <= 0 then
		return
	end

	-- Точное решение dv/dt = −k·v − a на шаге dt (не зависит от частоты кадров).
	local k = PhysicsConfig.BRAKE_VISCOUS
	local a = PhysicsConfig.BRAKE_CONSTANT
	local newSpeed: number
	if k > 0 then
		newSpeed = (speed + a / k) * math.exp(-k * dt) - a / k
	else
		newSpeed = speed - a * dt
	end
	if newSpeed < 0 then
		newSpeed = 0
	end

	-- Линейная и угловая скорости гасятся одним коэффициентом: шар продолжает
	-- катиться без проскальзывания. Вертикальная скорость не трогается.
	local scale = newSpeed / speed
	ball.AssemblyLinearVelocity = Vector3.new(horizontal.X * scale, velocity.Y, horizontal.Z * scale)
	ball.AssemblyAngularVelocity = ball.AssemblyAngularVelocity * scale
end

local function finishStop(ball: Part): ()
	local rollTime = timeSinceKick - timeBelowThreshold
	local distance = (ball.Position - kickStartPosition).Magnitude

	ball.AssemblyLinearVelocity = Vector3.zero
	ball.AssemblyAngularVelocity = Vector3.zero
	if PhysicsConfig.ANCHOR_WHEN_STOPPED then
		ball.Anchored = true
	end

	timeSinceKick = 0
	timeBelowThreshold = 0
	setState("ReadyToKick")

	print(
		string.format(
			"[CrazyAmazy] Колобок остановился: качение %.2f с (до порога X), пройдено %.1f studs, ударов %d. Готов к удару.",
			rollTime,
			distance,
			kickCount
		)
	)
end

local function resetToStart(ball: Part, reason: string): ()
	ball.AssemblyLinearVelocity = Vector3.zero
	ball.AssemblyAngularVelocity = Vector3.zero
	ball.Position = startPosition
	ball.Anchored = true

	timeSinceKick = 0
	timeBelowThreshold = 0
	setState("ReadyToKick")

	warn(string.format("[CrazyAmazy] Колобок %s — возвращён на старт. Готов к удару.", reason))
end

local function onHeartbeat(dt: number): ()
	if state ~= "Moving" then
		return
	end
	local ball = kolobok
	if not ball then
		return
	end

	applyBraking(ball, dt)

	-- Страховка: если Колобок всё-таки упал с площадки, возвращаем его на старт.
	if ball.Position.Y < PhysicsConfig.World.ORIGIN.Y - PhysicsConfig.World.KILL_DEPTH then
		resetToStart(ball, "упал с площадки")
		return
	end

	-- Критерий остановки: скорость ниже X в течение Y секунд подряд.
	timeSinceKick += dt
	if ball.AssemblyLinearVelocity.Magnitude < PhysicsConfig.STOP_SPEED_THRESHOLD then
		timeBelowThreshold += dt
	else
		timeBelowThreshold = 0
	end
	if timeBelowThreshold >= PhysicsConfig.STOP_HOLD_SECONDS then
		finishStop(ball)
	end
end

-- --- Обработка запроса на удар ----------------------------------------------

local function isValidNumber(value: any): boolean
	-- typeof отсекает строки/таблицы, сравнение с собой — NaN, math.huge — бесконечность.
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

local function reject(player: Player, reason: string): ()
	local now = os.clock()
	local lastWarn = lastRejectWarnAt[player]
	if lastWarn and now - lastWarn < REJECT_WARN_COOLDOWN then
		return
	end
	lastRejectWarnAt[player] = now
	warn(string.format("[CrazyAmazy] Удар от %s отклонён: %s", player.Name, reason))
end

function KolobokService.handleKickRequest(player: Player, angleDegrees: any, force: any): ()
	local now = os.clock()
	local lastRequest = lastRequestAt[player]
	if lastRequest and now - lastRequest < KICK_COOLDOWN then
		return
	end
	lastRequestAt[player] = now

	-- Удар доступен только после остановки: повторный запрос во время движения отклоняется.
	if state ~= "ReadyToKick" then
		reject(player, string.format("Колобок ещё катится (state=%s)", state))
		return
	end

	if
		not isValidNumber(angleDegrees)
		or angleDegrees < PhysicsConfig.MIN_KICK_ANGLE
		or angleDegrees > PhysicsConfig.MAX_KICK_ANGLE
	then
		reject(player, string.format("угол вне диапазона (%s)", tostring(angleDegrees)))
		return
	end

	if
		not isValidNumber(force)
		or force < PhysicsConfig.MIN_KICK_FORCE
		or force > PhysicsConfig.MAX_KICK_FORCE
	then
		reject(player, string.format("сила вне диапазона (%s)", tostring(force)))
		return
	end

	local ball = kolobok
	if not ball then
		reject(player, "Колобок не создан")
		return
	end

	local angle = math.rad(angleDegrees)
	local speed = kickSpeedForForce(force)
	local velocity = Vector3.new(math.cos(angle), 0, math.sin(angle)) * speed

	ball.Anchored = false
	-- Снятие Anchored сбрасывает владение сетью на автоматическое —
	-- возвращаем его серверу, чтобы торможение считалось только здесь.
	local ok, message = pcall(function()
		ball:SetNetworkOwner(nil)
	end)
	if not ok then
		warn(string.format("[CrazyAmazy] Не удалось закрепить владение Колобком за сервером: %s", tostring(message)))
	end

	-- Стартовая скорость задаётся явно (эквивалент импульса J = m·v),
	-- а угловая скорость — под качение без проскальзывания: ω = (n × v) / r.
	local radius = PhysicsConfig.KOLOBOK_DIAMETER / 2
	ball.AssemblyLinearVelocity = velocity
	ball.AssemblyAngularVelocity = Vector3.yAxis:Cross(velocity) / radius

	kickStartPosition = ball.Position
	timeSinceKick = 0
	timeBelowThreshold = 0
	setKickCount(kickCount + 1)
	setState("Moving")

	print(
		string.format(
			"[CrazyAmazy] Удар #%d от %s: угол %.0f°, сила %.0f, стартовая скорость %.1f studs/s",
			kickCount,
			player.Name,
			angleDegrees,
			force,
			speed
		)
	)
end

-- --- Запуск -----------------------------------------------------------------

function KolobokService.init(): ()
	if initialized then
		return
	end
	initialized = true

	kolobok = buildSandbox()

	-- Значения для клиента: состояние раунда и счётчик ударов.
	stateValue = Instance.new("StringValue")
	stateValue.Name = STATE_VALUE_NAME
	stateValue.Value = state
	stateValue.Parent = ReplicatedStorage

	countValue = Instance.new("IntValue")
	countValue.Name = COUNT_VALUE_NAME
	countValue.Value = kickCount
	countValue.Parent = ReplicatedStorage

	kickRemote = Instance.new("RemoteEvent") :: RemoteEvent
	kickRemote.Name = REMOTE_NAME
	kickRemote.Parent = ReplicatedStorage
	kickRemote.OnServerEvent:Connect(function(player: Player, angleDegrees: any, force: any)
		KolobokService.handleKickRequest(player, angleDegrees, force)
	end)

	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
			if root and kolobokPart then
				task.wait(0.05)
				local targetPos = kolobokPart.Position + Vector3.new(0, 3, 6)
				root.CFrame = CFrame.lookAt(targetPos, kolobokPart.Position)
			end
		end)
	end

	for _, player in ipairs(Players:GetPlayers()) do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequestAt[player] = nil
		lastRejectWarnAt[player] = nil
	end)

	-- Торможение и проверка остановки идут по физическому шагу сервера (Heartbeat),
	-- а не отдельным циклом на каждый кадр.
	RunService.Heartbeat:Connect(onHeartbeat)

	print(
		string.format(
			"[CrazyAmazy] KolobokService: песочница готова (масса Колобка %.1f, X=%.2f studs/s, Y=%.1f с)",
			kolobok.Mass,
			PhysicsConfig.STOP_SPEED_THRESHOLD,
			PhysicsConfig.STOP_HOLD_SECONDS
		)
	)
end

function KolobokService.getState(): RoundState
	return state
end

function KolobokService.getKickCount(): number
	return kickCount
end

return KolobokService
