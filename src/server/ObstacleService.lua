--!strict
-- CrazyAmazy — препятствия и крошки (Этапы 7-10)
--
-- Батут (отскок + энергия), жвачка (замедление + цена), паутина (удержание),
-- паук (телеграф -> захват -> поражение), бревно (толчок), гильотина (физический
-- барьер), скалка-блин (плоская форма), крошки (энергия / коллекция).
-- Все триггеры — серверные проверки дистанции по Heartbeat с кулдаунами,
-- поэтому повторное дрожание не фармит награду. Колбэки энергии/крошек/паука
-- ставит RoundService (чтобы избежать циклических require).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))
local PhysicsConfig = require(ReplicatedStorage:WaitForChild("PhysicsConfig"))

local ObstacleService = {}

local FOLDER_NAME = "CrazyAmazyObstacles"
local folder: Folder? = nil
local initialized = false

local level = GameConfig.getLevel(1)
local timeAccum = 0

-- Части препятствий.
local trampolinePart: Part? = nil
local gumPart: Part? = nil
local webPart: Part? = nil
local spiderBody: Part? = nil
local spiderThread: Part? = nil
local logPart: Part? = nil
local bladePart: Part? = nil
local flatPart: Part? = nil
local crumbs: { { part: Part, kind: string, collected: boolean } } = {}

-- Кулдауны (время последнего срабатывания).
local lastTrampoline = -10
local lastGum = -10
local lastWeb = -10
local lastLogPush = -10
local flatUntil = 0
local flatActive = false
local webHoldUntil = 0
local webActive = false

-- Колбэки от RoundService.
local addEnergyFn: ((number) -> number)? = nil
local deductEnergyFn: ((number) -> number)? = nil
local onCrumbFn: ((string) -> ())? = nil
local onSpiderFn: (() -> ())? = nil
local onMessageFn: ((string) -> ())? = nil
local getBallFn: (() -> Part?)? = nil
local setStuckFn: ((boolean) -> ())? = nil

local function obs(): any
	return GameConfig.Obstacles or {}
end

local function makePart(name: string, size: Vector3, position: Vector3, color: Color3, canCollide: boolean, material: Enum.Material): Part
	local part = Instance.new("Part") :: Part
	part.Name = name
	part.Size = size
	part.Position = position
	part.Anchored = true
	part.CanCollide = canCollide
	part.CanQuery = false
	part.Material = material
	part.Color = color
	part.Parent = folder
	return part
end

local function say(text: string): ()
	if onMessageFn then
		onMessageFn(text)
	end
end

local function buildTrampoline(): ()
	if not (level.HasTrampoline) then
		return
	end
	local o = obs()
	local pos = (o.TRAMPOLINE_POS or Vector3.new(0, 1, -30)) :: Vector3
	local size = (o.TRAMPOLINE_SIZE or Vector3.new(6, 1, 6)) :: Vector3
	trampolinePart = makePart("Trampoline", size, Vector3.new(pos.X, pos.Y + 0.5, pos.Z), Color3.fromRGB(60, 140, 255), true, Enum.Material.Plastic)
end

local function buildGum(): ()
	if not (level.HasGum) then
		return
	end
	local o = obs()
	local pos = (o.GUM_POS or Vector3.new(0, 1, -55)) :: Vector3
	local size = (o.GUM_SIZE or Vector3.new(6, 0.6, 6)) :: Vector3
	gumPart = makePart("Gum", size, Vector3.new(pos.X, pos.Y + 0.3, pos.Z), Color3.fromRGB(255, 90, 200), false, Enum.Material.SmoothPlastic)
end

local function buildWeb(): ()
	if not (level.HasWeb) then
		return
	end
	local o = obs()
	local pos = (o.WEB_POS or Vector3.new(0, 1, -70)) :: Vector3
	local size = (o.WEB_SIZE or Vector3.new(6, 0.6, 6)) :: Vector3
	webPart = makePart("Web", size, Vector3.new(pos.X, pos.Y + 0.3, pos.Z), Color3.fromRGB(230, 230, 240), false, Enum.Material.Fabric)
end

local function buildSpider(): ()
	if not (level.HasSpider) then
		return
	end
	local z = (obs().SPIDER_Z or -65) :: number
	spiderThread = makePart("SpiderThread", Vector3.new(0.3, 8, 0.3), Vector3.new(0, 12, z), Color3.fromRGB(200, 200, 200), false, Enum.Material.SmoothPlastic)
	spiderBody = makePart("Spider", Vector3.new(2.5, 2.5, 2.5), Vector3.new(0, 8, z), Color3.fromRGB(40, 40, 40), false, Enum.Material.SmoothPlastic)
	spiderBody.Shape = Enum.PartType.Ball
	-- Красные глаза для читаемости угрозы.
	local eye = makePart("SpiderEye", Vector3.new(1, 0.5, 0.5), Vector3.new(0, 8, z + 1.2), Color3.fromRGB(255, 40, 40), false, Enum.Material.Neon)
	eye.Parent = folder
end

local function buildLog(): ()
	if not (level.HasLog) then
		return
	end
	local z = (obs().LOG_Z or -75) :: number
	logPart = makePart("MovingLog", Vector3.new(12, 3, 3), Vector3.new(0, 2.5, z), Color3.fromRGB(120, 80, 40), true, Enum.Material.Wood)
	logPart.Shape = Enum.PartType.Cylinder
	-- Цилиндр: ось вдоль X (длина 12 поперёк трассы). Качение — вращение вокруг X.
	logPart.CFrame = CFrame.new(0, 2.5, z)
end

local function buildBlade(): ()
	if not (level.HasBlade) then
		return
	end
	local z = (obs().BLADE_Z or -85) :: number
	bladePart = makePart("GuillotineBlade", Vector3.new(12, 6, 1), Vector3.new(0, 4, z), Color3.fromRGB(200, 40, 40), true, Enum.Material.Metal)
end

local function buildFlat(): ()
	if not (level.HasFlat) then
		return
	end
	local o = obs()
	local pos = (o.FLAT_POS or Vector3.new(0, 1, -40)) :: Vector3
	local size = (o.FLAT_SIZE or Vector3.new(8, 1.5, 8)) :: Vector3
	flatPart = makePart("FlatRock", size, Vector3.new(pos.X, pos.Y + 0.75, pos.Z), Color3.fromRGB(150, 150, 150), false, Enum.Material.Slate)
end

local function buildCrumbs(): ()
	local o = obs()
	local size = (o.CRUMB_SIZE or 1.5) :: number
	local energyCount = (level.EnergyCrumbs or 3) :: number
	local collectionCount = (level.CollectionCrumbs or 2) :: number
	-- Позиции вдоль трассы (не на препятствиях).
	local energySpots = {
		Vector3.new(0, 2.5, -20),
		Vector3.new(0, 2.5, -48),
		Vector3.new(0, 2.5, -80),
		Vector3.new(0, 2.5, -60),
	}
	local collectionSpots = {
		Vector3.new(-4, 2.5, -25),
		Vector3.new(4, 2.5, -45),
		Vector3.new(-3, 2.5, -68),
		Vector3.new(3, 2.5, -88),
	}
	for i = 1, energyCount do
		local spot = energySpots[i] or Vector3.new(0, 2.5, -20 - i * 10)
		local p = makePart("EnergyCrumb" .. tostring(i), Vector3.new(size, size, size), spot, Color3.fromRGB(80, 220, 255), false, Enum.Material.Neon)
		p.Shape = Enum.PartType.Ball
		table.insert(crumbs, { part = p, kind = "energy", collected = false })
	end
	for i = 1, collectionCount do
		local spot = collectionSpots[i] or Vector3.new(0, 2.5, -25 - i * 10)
		local p = makePart("CollectionCrumb" .. tostring(i), Vector3.new(size, size, size), spot, Color3.fromRGB(255, 200, 60), false, Enum.Material.Neon)
		p.Shape = Enum.PartType.Ball
		table.insert(crumbs, { part = p, kind = "collection", collected = false })
	end
end

local function resetTimers(): ()
	lastTrampoline = -10
	lastGum = -10
	lastWeb = -10
	lastLogPush = -10
	flatUntil = 0
	flatActive = false
	webHoldUntil = 0
	webActive = false
end

local function restoreFlat(ball: Part): ()
	if not flatActive then
		return
	end
	flatActive = false
	local diameter = (PhysicsConfig.KOLOBOK_DIAMETER or 4) :: number
	ball.Size = Vector3.new(diameter, diameter, diameter)
	local radius = diameter / 2
	local density = (PhysicsConfig.KOLOBOK_MASS or 20) / math.max(1, (4 / 3) * math.pi * radius ^ 3)
	ball.CustomPhysicalProperties = PhysicalProperties.new(density, PhysicsConfig.KOLOBOK_FRICTION or 0.3, PhysicsConfig.KOLOBOK_ELASTICITY or 0.3)
	-- Поднять шар на нормальную высоту, чтобы не провалился в землю.
	ball.Position = Vector3.new(ball.Position.X, (GameConfig.Track.GROUND_Y or 1) + radius + 0.05, ball.Position.Z)
end

local function applyFlat(ball: Part): ()
	if flatActive then
		return
	end
	flatActive = true
	local diameter = (PhysicsConfig.KOLOBOK_DIAMETER or 4) :: number
	local scaleY = (obs().FLAT_SCALE_Y or PhysicsConfig.FLAT_SCALE_Y or 0.4) :: number
	ball.Size = Vector3.new(diameter, diameter * scaleY, diameter)
	local radiusY = (diameter * scaleY) / 2
	local density = (PhysicsConfig.KOLOBOK_MASS or 20) / math.max(1, (4 / 3) * math.pi * (diameter / 2) ^ 3)
	ball.CustomPhysicalProperties = PhysicalProperties.new(density, obs().FLAT_FRICTION or 0.1, obs().FLAT_ELASTICITY or 0.1)
	ball.Position = Vector3.new(ball.Position.X, (GameConfig.Track.GROUND_Y or 1) + radiusY + 0.05, ball.Position.Z)
	say("Скалка! Колобок стал блином: скользит лучше, отскакивает хуже")
end

local function updateSpider(dt: number): ()
	if not spiderBody or not spiderThread then
		return
	end
	local o = obs()
	local period = (o.SPIDER_PERIOD or 6) :: number
	local phase = timeAccum % period
	local z = (o.SPIDER_Z or -65) :: number
	local x = math.sin(timeAccum * 0.8) * 5
	local y: number
	local color: Color3
	if phase < (o.SPIDER_TELEGRAPH_AT or 3) then
		y = 9
		color = Color3.fromRGB(40, 40, 40)
	elseif phase < (o.SPIDER_ACTIVE_AT or 4) then
		y = 7
		color = Color3.fromRGB(180, 140, 30)
	else
		y = 5.5
		color = Color3.fromRGB(200, 40, 40)
	end
	spiderBody.Position = Vector3.new(x, y, z)
	spiderBody.Color = color
	spiderThread.Position = Vector3.new(x, y + 4, z)
	spiderThread.Size = Vector3.new(0.3, 16 - y, 0.3)
	-- Захват: только в активную фазу и только если шар под пауком.
	if phase >= (o.SPIDER_ACTIVE_AT or 4) then
		local ball = if getBallFn then getBallFn() else nil
		if ball then
			local dx = ball.Position.X - x
			local dz = ball.Position.Z - z
			local distXZ = math.sqrt(dx * dx + dz * dz)
			if distXZ <= (o.SPIDER_CAPTURE_RADIUS or 4) then
				if onSpiderFn then
					onSpiderFn()
				end
			end
		end
	end
end

local function updateLog(): ()
	if not logPart then
		return
	end
	local z = (obs().LOG_Z or -75) :: number
	local x = math.sin(timeAccum * 0.9) * 4
	logPart.Position = Vector3.new(x, 2.5, z)
	logPart.CFrame = CFrame.new(logPart.Position) * CFrame.Angles(timeAccum * 1.5, 0, 0)
end

local function updateBlade(): ()
	if not bladePart then
		return
	end
	local z = (obs().BLADE_Z or -85) :: number
	-- Поднимается достаточно высоко, чтобы шар (верх ~5) мог проскочить под лезвием.
	local y = 7 + math.sin(timeAccum * 1.2) * 2.5
	bladePart.Position = Vector3.new(0, y, z)
end

local function update(dt: number): ()
	timeAccum += dt
	local ball = if getBallFn then getBallFn() else nil
	if not ball then
		updateSpider(dt)
		updateLog()
		updateBlade()
		return
	end
	local o = obs()
	local ballPos = ball.Position

	-- Паутина: удержание.
	if webActive then
		if timeAccum >= webHoldUntil then
			webActive = false
			ball.Anchored = false
			if setStuckFn then
				setStuckFn(false)
			end
			say("Паутина отпустила! Можно пинать снова")
		end
	end

	-- Плоская форма: таймер.
	if flatActive and timeAccum >= flatUntil then
		restoreFlat(ball)
	end

	-- Батут.
	if trampolinePart and timeAccum - lastTrampoline >= (o.TRAMPOLINE_COOLDOWN or 2) then
		if (ballPos - trampolinePart.Position).Magnitude <= 4.5 then
			lastTrampoline = timeAccum
			local vel = ball.AssemblyLinearVelocity
			ball.AssemblyLinearVelocity = Vector3.new(vel.X * 0.3, o.TRAMPOLINE_UP or 16, -(o.TRAMPOLINE_FORWARD or 12))
			local radius = (PhysicsConfig.KOLOBOK_DIAMETER or 4) / 2
			ball.AssemblyAngularVelocity = Vector3.yAxis:Cross(ball.AssemblyLinearVelocity) / math.max(0.5, radius)
			if addEnergyFn then
				addEnergyFn(o.TRAMPOLINE_RESTORE or 15)
			end
			say("Батут! +15 энергии")
		end
	end

	-- Жвачка.
	if gumPart and timeAccum - lastGum >= (o.GUM_COOLDOWN or 4) then
		if (ballPos - gumPart.Position).Magnitude <= 4 then
			lastGum = timeAccum
			ball.AssemblyLinearVelocity = ball.AssemblyLinearVelocity * (o.GUM_SLOW or 0.15)
			ball.AssemblyAngularVelocity = ball.AssemblyAngularVelocity * (o.GUM_SLOW or 0.15)
			if deductEnergyFn then
				deductEnergyFn(GameConfig.Energy.GUM_COST or 5)
			end
			say("Жвачка! Замедлился, -5 энергии")
		end
	end

	-- Паутина (вход).
	if webPart and not webActive and timeAccum - lastWeb >= (o.WEB_COOLDOWN or 4) then
		if (ballPos - webPart.Position).Magnitude <= 4 then
			lastWeb = timeAccum
			webActive = true
			webHoldUntil = timeAccum + (o.WEB_HOLD_SECONDS or 2)
			ball.AssemblyLinearVelocity = Vector3.zero
			ball.AssemblyAngularVelocity = Vector3.zero
			ball.Anchored = true
			if setStuckFn then
				setStuckFn(true)
			end
			say("Паутина держит! Подожди...")
		end
	end

	-- Скалка-блин (вход).
	if flatPart and not flatActive then
		local dx = ballPos.X - flatPart.Position.X
		local dz = ballPos.Z - flatPart.Position.Z
		if math.abs(ballPos.Y - flatPart.Position.Y) <= 4 and math.sqrt(dx * dx + dz * dz) <= (o.FLAT_RADIUS or 6) then
			flatUntil = timeAccum + (o.FLAT_SECONDS or 5)
			applyFlat(ball)
		end
	end

	-- Бревно (толчок).
	if logPart and timeAccum - lastLogPush >= (o.LOG_COOLDOWN or 0.5) then
		if (ballPos - logPart.Position).Magnitude <= 4 then
			lastLogPush = timeAccum
			local vel = ball.AssemblyLinearVelocity
			local pushX = if logPart.Position.X > ballPos.X then -8 else 8
			ball.AssemblyLinearVelocity = Vector3.new(vel.X + pushX, vel.Y, vel.Z)
		end
	end

	-- Крошки.
	for _, crumb in ipairs(crumbs) do
		if not crumb.collected then
			if (ballPos - crumb.part.Position).Magnitude <= (o.CRUMB_PICKUP_RADIUS or 3.5) then
				crumb.collected = true
				crumb.part.Transparency = 1
				crumb.part.CanCollide = false
				if crumb.kind == "energy" then
					if addEnergyFn then
						addEnergyFn(GameConfig.Energy.ENERGY_CRUMB_RESTORE or 10)
					end
					say("Энергетическая крошка! +10 энергии")
				end
				if onCrumbFn then
					onCrumbFn(crumb.kind)
				end
			end
		end
	end

	updateSpider(dt)
	updateLog()
	updateBlade()
end

function ObstacleService.init(): ()
	if initialized then
		return
	end
	initialized = true
	folder = Instance.new("Folder") :: Folder
	folder.Name = FOLDER_NAME
	folder.Parent = Workspace
	ObstacleService.rebuild(1)
	RunService.Heartbeat:Connect(update)
	print("[CrazyAmazy] ObstacleService: препятствия готовы")
end

function ObstacleService.rebuild(levelNumber: number): ()
	level = GameConfig.getLevel(levelNumber or 1)
	if not folder then
		return
	end
	folder:ClearAllChildren()
	trampolinePart = nil
	gumPart = nil
	webPart = nil
	spiderBody = nil
	spiderThread = nil
	logPart = nil
	bladePart = nil
	flatPart = nil
	crumbs = {}
	resetTimers()
	buildTrampoline()
	buildGum()
	buildWeb()
	buildSpider()
	buildLog()
	buildBlade()
	buildFlat()
	buildCrumbs()
end

function ObstacleService.resetRun(): ()
	-- Сброс крошек и таймеров без перестройки геометрии.
	for _, crumb in ipairs(crumbs) do
		crumb.collected = false
		crumb.part.Transparency = 0
		crumb.part.CanCollide = false
	end
	resetTimers()
	-- Если шар был плоским — вернуть форму (сделает KolobokService при reset,
	-- здесь только сбросить флаг).
	flatActive = false
end

function ObstacleService.setEnergyCallbacks(addFn: (number) -> number, deductFn: (number) -> number): ()
	addEnergyFn = addFn
	deductEnergyFn = deductFn
end

function ObstacleService.setOnCrumbCollected(fn: (string) -> ()): ()
	onCrumbFn = fn
end

function ObstacleService.setOnSpiderCapture(fn: () -> ()): ()
	onSpiderFn = fn
end

function ObstacleService.setOnMessage(fn: (string) -> ()): ()
	onMessageFn = fn
end

function ObstacleService.setBallAccess(getBall: () -> Part?, setStuck: (boolean) -> ()): ()
	getBallFn = getBall
	setStuckFn = setStuck
end

return ObstacleService
