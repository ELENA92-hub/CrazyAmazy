--!strict
-- CrazyAmazy — серверная физика Колобка (полная игра, ядро Этапов 3-4)
--
-- Сервер авторитативен: создаёт шар на старте трассы (TrackService),
-- задаёт стартовую скорость, плавно тормозит и после остановки возвращает
-- состояние ReadyToKick. Физика на сервере (SetNetworkOwner(nil)).
-- Удар валидирует RoundService (энергия/фаза), здесь только applyKick.
-- Падение возвращает на последний чекпоинт (безопасная зона).

local Players = game:GetService("Players") :: Players
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService") :: RunService
local Workspace = game:GetService("Workspace") :: Workspace

local PhysicsConfig = require(ReplicatedStorage:WaitForChild("PhysicsConfig"))
local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))
local TrackService = require(script.Parent:WaitForChild("TrackService"))

local KolobokService = {}

export type RoundState = "ReadyToKick" | "Moving" | "Stuck"

local STATE_VALUE_NAME = "RoundState"
local COUNT_VALUE_NAME = "KickCount"

local START_GAP = 0.05
local KOLOBOK_COLOR = Color3.fromRGB(255, 200, 50)

local state: RoundState = "ReadyToKick"
local kickCount = 0
local initialized = false

local timeSinceKick = 0
local timeBelowThreshold = 0
local kickStartPosition = Vector3.zero

local kolobok: Part? = nil
local checkpoint = Vector3.new(0, 3.05, 10)
local stateValue: StringValue? = nil
local countValue: IntValue? = nil
local onFallFn: ((string) -> ())? = nil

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

local function ballDensity(): number
	local diameter = (PhysicsConfig.KOLOBOK_DIAMETER or 4) :: number
	local radius = diameter / 2
	local volume = (4 / 3) * math.pi * radius ^ 3
	return (PhysicsConfig.KOLOBOK_MASS or 20) / math.max(1, volume)
end

local function applyDefaultPhysics(ball: Part): ()
	ball.CustomPhysicalProperties =
		PhysicalProperties.new(ballDensity(), PhysicsConfig.KOLOBOK_FRICTION or 0.3, PhysicsConfig.KOLOBOK_ELASTICITY or 0.3)
end

local function createBall(): Part
	local diameter = (PhysicsConfig.KOLOBOK_DIAMETER or 4) :: number
	local radius = diameter / 2
	local startPos = TrackService.getStartPosition()
	checkpoint = startPos

	local ball = Instance.new("Part") :: Part
	ball.Name = "Kolobok"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(diameter, diameter, diameter)
	ball.Position = startPos
	ball.Anchored = true
	applyDefaultPhysics(ball)
	ball.Color = KOLOBOK_COLOR
	ball.Material = Enum.Material.SmoothPlastic
	local face = Instance.new("Decal")
	face.Name = "Face"
	face.Face = Enum.NormalId.Front
	face.Texture = "rbxasset://textures/face.png"
	face.Parent = ball
	ball.Parent = Workspace
	return ball
end

local function kickSpeedForForce(force: number): number
	local minForce = (PhysicsConfig.MIN_KICK_FORCE or 10) :: number
	local maxForce = (PhysicsConfig.MAX_KICK_FORCE or 100) :: number
	local minSpeed = (PhysicsConfig.MIN_KICK_SPEED or 14) :: number
	local maxSpeed = (PhysicsConfig.MAX_KICK_SPEED or 26) :: number
	local span = maxForce - minForce
	if span <= 0 then
		return minSpeed
	end
	local t = (force - minForce) / span
	return minSpeed + (maxSpeed - minSpeed) * t
end

local function applyBraking(ball: Part, dt: number): ()
	local velocity = ball.AssemblyLinearVelocity
	local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
	local speed = horizontal.Magnitude
	if speed <= 0 then
		return
	end
	local k = (PhysicsConfig.BRAKE_VISCOUS or 0.8) :: number
	local a = (PhysicsConfig.BRAKE_CONSTANT or 2.0) :: number
	local newSpeed: number
	if k > 0 then
		newSpeed = (speed + a / k) * math.exp(-k * dt) - a / k
	else
		newSpeed = speed - a * dt
	end
	if newSpeed < 0 then
		newSpeed = 0
	end
	local scale = newSpeed / speed
	ball.AssemblyLinearVelocity = Vector3.new(horizontal.X * scale, velocity.Y, horizontal.Z * scale)
	ball.AssemblyAngularVelocity = ball.AssemblyAngularVelocity * scale
end

local function updateCheckpoint(ball: Part): ()
	local zones = TrackService.getSafeZones()
	local radius = TrackService.getSafeZoneRadius()
	for _, zone in ipairs(zones) do
		local dx = ball.Position.X - zone.X
		local dz = ball.Position.Z - zone.Z
		if math.sqrt(dx * dx + dz * dz) <= radius then
			checkpoint = Vector3.new(ball.Position.X, ball.Position.Y, ball.Position.Z)
			return
		end
	end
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
	updateCheckpoint(ball)
	setState("ReadyToKick")
	print(
		string.format(
			"[CrazyAmazy] Колобок остановился: качение %.2f с, пройдено %.1f studs, ударов %d. Готов к удару.",
			rollTime,
			distance,
			kickCount
		)
	)
end

local function resetToCheckpoint(ball: Part, reason: string): ()
	ball.AssemblyLinearVelocity = Vector3.zero
	ball.AssemblyAngularVelocity = Vector3.zero
	-- Вернуть нормальную форму (если был блином).
	local diameter = (PhysicsConfig.KOLOBOK_DIAMETER or 4) :: number
	ball.Size = Vector3.new(diameter, diameter, diameter)
	applyDefaultPhysics(ball)
	ball.Position = checkpoint
	ball.Anchored = true
	timeSinceKick = 0
	timeBelowThreshold = 0
	setState("ReadyToKick")
	warn(string.format("[CrazyAmazy] Колобок %s — возвращён на чекпоинт. Готов к удару.", reason))
	if onFallFn then
		onFallFn(reason)
	end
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
	local killY = TrackService.getGroundY() - TrackService.getKillDepth()
	if ball.Position.Y < killY then
		resetToCheckpoint(ball, "упал с трассы")
		return
	end
	timeSinceKick += dt
	local threshold = (PhysicsConfig.STOP_SPEED_THRESHOLD or 0.5) :: number
	local hold = (PhysicsConfig.STOP_HOLD_SECONDS or 1.0) :: number
	if ball.AssemblyLinearVelocity.Magnitude < threshold then
		timeBelowThreshold += dt
	else
		timeBelowThreshold = 0
	end
	if timeBelowThreshold >= hold then
		finishStop(ball)
	end
end

function KolobokService.init(): ()
	if initialized then
		return
	end
	initialized = true

	kolobok = createBall()

	stateValue = Instance.new("StringValue") :: StringValue
	stateValue.Name = STATE_VALUE_NAME
	stateValue.Value = state
	stateValue.Parent = ReplicatedStorage

	countValue = Instance.new("IntValue") :: IntValue
	countValue.Name = COUNT_VALUE_NAME
	countValue.Value = kickCount
	countValue.Parent = ReplicatedStorage

	-- Подключаемся до обхода уже присутствующих игроков: CharacterAdded мог
	-- произойти до инициализации сервиса, особенно при Play в Studio.
	local connected: { [Player]: boolean } = {}
	local function onPlayerAdded(player: Player)
		if connected[player] then return end
		connected[player] = true
		local function onCharacter(character: Model)
			task.spawn(function()
				local root = character:WaitForChild("HumanoidRootPart", 10)
				local humanoid = character:WaitForChild("Humanoid", 10)
				if not root or not root:IsA("BasePart") or not humanoid or not humanoid:IsA("Humanoid") then
					warn("[CrazyAmazy] У персонажа нет Humanoid или HumanoidRootPart: " .. player.Name)
					return
				end
				-- Дать стандартному Roblox-спавну завершиться, затем поставить
				-- именно живой персонаж, а не отдельную декоративную модель.
				task.wait(0.3)
				if player.Character == character and character.Parent then
					KolobokService.placeCharacter(player)
				end
			end)
		end
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then onCharacter(player.Character) end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player) connected[player] = nil end)
	for _, player in ipairs(Players:GetPlayers()) do onPlayerAdded(player) end

	RunService.Heartbeat:Connect(onHeartbeat)

	print(
		string.format(
			"[CrazyAmazy] KolobokService: шар готов (масса %.1f, X=%.2f studs/s, Y=%.1f с)",
			(kolobok :: Part).Mass,
			PhysicsConfig.STOP_SPEED_THRESHOLD or 0.5,
			PhysicsConfig.STOP_HOLD_SECONDS or 1.0
		)
	)
end

-- Низкоуровневый удар: вызывается RoundService после проверки энергии/фазы.
function KolobokService.applyKick(angleDegrees: number, force: number): boolean
	local ball = kolobok
	if not ball then
		return false
	end
	local angle = math.rad(angleDegrees or 270)
	local speed = kickSpeedForForce(force or 55)
	local horizontal = Vector3.new(math.cos(angle), 0, math.sin(angle)) * speed
	local minForce = PhysicsConfig.MIN_KICK_FORCE or 10
	local maxForce = PhysicsConfig.MAX_KICK_FORCE or 100
	local strength = math.clamp(((force or 55) - minForce) / math.max(1, maxForce - minForce), 0, 1)
	local lift = math.max(0, (strength - (PhysicsConfig.LIFT_THRESHOLD or 0.55)) / math.max(0.01, 1 - (PhysicsConfig.LIFT_THRESHOLD or 0.55))) * (PhysicsConfig.MAX_KICK_LIFT or 30)
	local velocity = horizontal + Vector3.new(0, lift, 0)
	ball.Anchored = false
	local ok, message = pcall(function()
		ball:SetNetworkOwner(nil)
	end)
	if not ok then
		warn(string.format("[CrazyAmazy] Не удалось закрепить владение Колобком за сервером: %s", tostring(message)))
	end
	local radius = (PhysicsConfig.KOLOBOK_DIAMETER or 4) / 2
	ball.AssemblyLinearVelocity = velocity
	ball.AssemblyAngularVelocity = Vector3.yAxis:Cross(velocity) / math.max(0.5, radius)
	kickStartPosition = ball.Position
	timeSinceKick = 0
	timeBelowThreshold = 0
	setKickCount(kickCount + 1)
	setState("Moving")
	return true
end

-- Ставим аватара рядом со стартом/Колобком без замены его внешнего вида.
function KolobokService.placeCharacter(player: Player): ()
	local character = player.Character
	local ball = kolobok
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not character or not ball or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then return end
	local height = math.max(3, (humanoid.HipHeight or 2) + root.Size.Y / 2) + 0.2
	local ballPos = ball.Position
	local position = Vector3.new(ballPos.X + 4.5, TrackService.getGroundY() + height, ballPos.Z + 3)
	character:PivotTo(CFrame.lookAt(position, Vector3.new(ballPos.X, position.Y, ballPos.Z)))
end

function KolobokService.resetBall(): ()
	local ball = kolobok
	if not ball then
		return
	end
	local startPos = TrackService.getStartPosition()
	checkpoint = startPos
	ball.AssemblyLinearVelocity = Vector3.zero
	ball.AssemblyAngularVelocity = Vector3.zero
	local diameter = (PhysicsConfig.KOLOBOK_DIAMETER or 4) :: number
	ball.Size = Vector3.new(diameter, diameter, diameter)
	applyDefaultPhysics(ball)
	ball.Position = startPos
	ball.Anchored = true
	timeSinceKick = 0
	timeBelowThreshold = 0
	setKickCount(0)
	setState("ReadyToKick")
end

function KolobokService.freezeBall(): ()
	local ball = kolobok
	if not ball then
		return
	end
	ball.AssemblyLinearVelocity = Vector3.zero
	ball.AssemblyAngularVelocity = Vector3.zero
	ball.Anchored = true
	setState("ReadyToKick")
end

function KolobokService.setStuck(stuck: boolean): ()
	local ball = kolobok
	if not ball then
		return
	end
	if stuck then
		setState("Stuck")
	else
		-- После паутины шар стоит: пусть детектор остановки сам вернёт ReadyToKick.
		setState("Moving")
		timeSinceKick = 0
		timeBelowThreshold = 0
	end
end

function KolobokService.setBallColor(color: Color3): ()
	local ball = kolobok
	if ball then
		ball.Color = color
	end
end

function KolobokService.setOnFall(fn: (string) -> ()): ()
	onFallFn = fn
end

function KolobokService.getBall(): Part?
	return kolobok
end

function KolobokService.getState(): RoundState
	return state
end

function KolobokService.getKickCount(): number
	return kickCount
end

function KolobokService.getCheckpoint(): Vector3
	return checkpoint
end

return KolobokService
