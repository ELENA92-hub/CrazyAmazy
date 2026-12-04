--!strict
-- CrazyAmazy — раунд, энергия, победа/поражение, уровни, колесо, витрина
--
-- Сервер авторитативен: проверяет угол/силу, состояние, энергию и попадание
-- в пасть. Клиент не передаёт баланс/результат. Один общий Колобок и один
-- общий забег на сервер (кооперативно); крошки/рекорды — персональные
-- (SaveService). Победа: шар в пасти Лисы. Поражение: энергия 0 и шар стоит,
-- либо захват пауком. Крошки забега сохраняются даже при поражении.

local Players = game:GetService("Players") :: Players
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))
local PhysicsConfig = require(ReplicatedStorage:WaitForChild("PhysicsConfig"))

local TrackService = require(script.Parent:WaitForChild("TrackService"))
local FoxService = require(script.Parent:WaitForChild("FoxService"))
local ObstacleService = require(script.Parent:WaitForChild("ObstacleService"))
local KolobokService = require(script.Parent:WaitForChild("KolobokService"))
local SaveService = require(script.Parent:WaitForChild("SaveService"))
local AvatarService = require(script.Parent:WaitForChild("AvatarService"))

local RoundService = {}

local initialized = false

export type RoundPhase = "Playing" | "Won" | "Lost"

local phase: RoundPhase = "Playing"
local currentLevel = 1
local energy = 100
local maxEnergy = 100
local runCrumbs = 0
local wheelUsed = false
local kickPending = false
local runGeneration = 0

local KICK_COOLDOWN = 0.25
local REJECT_WARN_COOLDOWN = 2
local lastRequestAt: { [Player]: number } = {}
local lastRejectWarnAt: { [Player]: number } = {}

local kickRemote: RemoteEvent? = nil
local resetRemote: RemoteEvent? = nil
local wheelRemote: RemoteEvent? = nil
local buyRemote: RemoteEvent? = nil
local equipRemote: RemoteEvent? = nil

local energyValue: IntValue? = nil
local maxEnergyValue: IntValue? = nil
local levelValue: IntValue? = nil
local runCrumbsValue: IntValue? = nil
local phaseValue: StringValue? = nil
local wheelValue: StringValue? = nil
local messageValue: StringValue? = nil
local messageSeq: IntValue? = nil
local messageCounter = 0

local function names(): any
	return GameConfig.Values or {}
end

local function remoteNames(): any
	return GameConfig.Remotes or {}
end

local function syncValues(): ()
	if energyValue then
		energyValue.Value = math.floor(energy)
	end
	if maxEnergyValue then
		maxEnergyValue.Value = math.floor(maxEnergy)
	end
	if levelValue then
		levelValue.Value = currentLevel
	end
	if runCrumbsValue then
		runCrumbsValue.Value = runCrumbs
	end
	if phaseValue then
		phaseValue.Value = phase
	end
end

local function say(text: string): ()
	messageCounter += 1
	if messageValue then
		messageValue.Value = text
	end
	if messageSeq then
		messageSeq.Value = messageCounter
	end
	print("[CrazyAmazy] " .. text)
end

local function reject(player: Player, reason: string): ()
	local now = os.clock()
	local lastWarn = lastRejectWarnAt[player]
	if lastWarn and now - lastWarn < REJECT_WARN_COOLDOWN then
		return
	end
	lastRejectWarnAt[player] = now
	warn(string.format("[CrazyAmazy] Запрос от %s отклонён: %s", player.Name, reason))
end

local function isValidNumber(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

-- --- Энергия -----------------------------------------------------------------

local function addEnergy(amount: number): number
	local delta = amount or 0
	if typeof(delta) ~= "number" then
		delta = 0
	end
	energy = math.clamp(energy + delta, 0, maxEnergy)
	syncValues()
	return energy
end

local function deductEnergy(amount: number): number
	local delta = amount or 0
	if typeof(delta) ~= "number" then
		delta = 0
	end
	energy = math.clamp(energy - delta, 0, maxEnergy)
	syncValues()
	return energy
end

-- --- Сброс забега -----------------------------------------------------------

local function resetRun(newLevel: number): ()
	runGeneration += 1
	kickPending = false
	currentLevel = math.max(1, newLevel or 1)
	local level = GameConfig.getLevel(currentLevel)
	maxEnergy = (level.MaxEnergy or 100) :: number
	energy = maxEnergy
	runCrumbs = 0
	wheelUsed = false
	phase = "Playing"
	TrackService.rebuild(currentLevel)
	FoxService.rebuild(currentLevel)
	ObstacleService.rebuild(currentLevel)
	KolobokService.resetBall()
	for _, player in ipairs(Players:GetPlayers()) do
		KolobokService.placeCharacter(player)
	end
	syncValues()
	say(string.format("Уровень %d: %s. Добери Колобка до пасти Лисы!", currentLevel, tostring(level.Name or "")))
end

-- --- Победа / поражение ------------------------------------------------------

local function doWin(): ()
	if phase ~= "Playing" then
		return
	end
	phase = "Won"
	KolobokService.freezeBall()
	local kicks = KolobokService.getKickCount()
	local bonus = (GameConfig.Energy.WIN_CRUMBS or 20) :: number
	for _, player in ipairs(Players:GetPlayers()) do
		SaveService.addCrumbs(player, bonus, "победа")
		SaveService.recordWin(player, kicks, currentLevel)
	end
	syncValues()
	say(string.format("Победа! Колобок в пасти за %d ударов. + %d крошек каждому!", kicks, bonus))
end

local function doLose(reason: string): ()
	if phase ~= "Playing" then
		return
	end
	phase = "Lost"
	KolobokService.freezeBall()
	syncValues()
	say("Поражение: " .. reason .. " Крошки забега уже сохранены. Попробуй снова!")
end

-- --- Обработка ударов --------------------------------------------------------

local function handleKick(player: Player, angleDegrees: any, force: any): ()
	local now = os.clock()
	local lastRequest = lastRequestAt[player]
	if lastRequest and now - lastRequest < KICK_COOLDOWN then
		return
	end
	lastRequestAt[player] = now

	if kickPending then
		return
	end
	if phase ~= "Playing" then
		reject(player, "раунд завершён (phase=" .. phase .. ")")
		return
	end
	if KolobokService.getState() ~= "ReadyToKick" then
		reject(player, "Колобок ещё катится/застрял")
		return
	end
	local minAngle = (PhysicsConfig.MIN_KICK_ANGLE or 0) :: number
	local maxAngle = (PhysicsConfig.MAX_KICK_ANGLE or 360) :: number
	local minForce = (PhysicsConfig.MIN_KICK_FORCE or 10) :: number
	local maxForce = (PhysicsConfig.MAX_KICK_FORCE or 100) :: number
	if not isValidNumber(angleDegrees) or angleDegrees < minAngle or angleDegrees > maxAngle then
		reject(player, "угол вне диапазона (" .. tostring(angleDegrees) .. ")")
		return
	end
	if not isValidNumber(force) or force < minForce or force > maxForce then
		reject(player, "сила вне диапазона (" .. tostring(force) .. ")")
		return
	end
	local cost = GameConfig.energyCostForForce(force)
	if energy < cost then
		reject(player, "не хватает энергии (нужно " .. tostring(cost) .. ")")
		say("Не хватает энергии на удар! Нужен батут или крошка.")
		return
	end
	local ball = KolobokService.getBall()
	if not ball then return end
	kickPending = true
	local generation = runGeneration
	-- Анимация не доверяет клиенту и не блокирует обработку других событий.
	task.spawn(function()
		local ok, err = pcall(AvatarService.prepareKick, player, ball, angleDegrees)
		if not ok then warn("[CrazyAmazy] Анимация удара: " .. tostring(err)) end
		if generation ~= runGeneration then return end
		kickPending = false
		if player.Parent ~= Players or phase ~= "Playing" or KolobokService.getState() ~= "ReadyToKick" or energy < cost then return end
		if KolobokService.applyKick(angleDegrees, force) then
			energy -= cost
			SaveService.recordKick(player)
			syncValues()
		end
	end)
end

local function handleReset(player: Player, action: any): ()
	local act = tostring(action or "retry")
	if act == "next" then
		if phase ~= "Won" then
			reject(player, "следующий уровень только после победы")
			return
		end
		resetRun(currentLevel + 1)
	elseif act == "retry" then
		resetRun(currentLevel)
	else
		reject(player, "неизвестное действие сброса: " .. act)
	end
end

local function handleWheel(player: Player): ()
	if phase ~= "Playing" then
		reject(player, "колесо доступно только во время забега")
		return
	end
	if wheelUsed then
		reject(player, "колесо уже крутили в этом уровне")
		return
	end
	wheelUsed = true
	local outcomes = GameConfig.Wheel.OUTCOMES or {}
	local totalWeight = 0
	for _, o in ipairs(outcomes) do
		totalWeight += (o.Weight or 1) :: number
	end
	if totalWeight <= 0 then
		totalWeight = 1
	end
	local roll = math.random() * totalWeight
	local chosen: any = nil
	local acc = 0
	for _, o in ipairs(outcomes) do
		acc += (o.Weight or 1) :: number
		if roll <= acc then
			chosen = o
			break
		end
	end
	if not chosen then
		chosen = outcomes[1]
	end
	local kind = tostring(chosen.Kind or "none")
	local amount = (chosen.Amount or 0) :: number
	local text = tostring(chosen.Text or "Колесо крутилось")
	if kind == "energy" then
		addEnergy(amount)
	elseif kind == "crumbs" then
		SaveService.addCrumbs(player, amount, "колесо")
		runCrumbs += amount
	end
	if wheelValue then
		wheelValue.Value = text
	end
	syncValues()
	say(text)
end

local function handleBuy(player: Player, id: any): ()
	local ok, msg = SaveService.buyCosmetic(player, tostring(id or ""))
	say(msg)
	if ok then
		KolobokService.setBallColor(SaveService.getEquippedColor(player))
	end
end

local function handleEquip(player: Player, id: any): ()
	local ok, msg = SaveService.equipCosmetic(player, tostring(id or ""))
	say(msg)
	if ok then
		KolobokService.setBallColor(SaveService.getEquippedColor(player))
	end
end

-- --- Цикл проверки победы/поражения ----------------------------------------

local function onHeartbeat(): ()
	if phase ~= "Playing" then
		return
	end
	local ball = KolobokService.getBall()
	if not ball then
		return
	end
	-- Победа имеет приоритет над поражением.
	if FoxService.isBallInMouth(ball.Position) then
		doWin()
		return
	end
	local minCost = GameConfig.energyCostForForce(PhysicsConfig.MIN_KICK_FORCE or 10)
	if energy < minCost and KolobokService.getState() == "ReadyToKick" then
		doLose("недостаточно энергии для следующего удара.")
	end
end

-- --- Запуск ------------------------------------------------------------------

function RoundService.init(): ()
	if initialized then
		return
	end
	initialized = true

	local vn = names()
	local rn = remoteNames()

	energyValue = Instance.new("IntValue") :: IntValue
	energyValue.Name = tostring(vn.Energy or "EnergyValue")
	energyValue.Parent = ReplicatedStorage

	maxEnergyValue = Instance.new("IntValue") :: IntValue
	maxEnergyValue.Name = tostring(vn.MaxEnergy or "MaxEnergyValue")
	maxEnergyValue.Parent = ReplicatedStorage

	levelValue = Instance.new("IntValue") :: IntValue
	levelValue.Name = tostring(vn.Level or "LevelValue")
	levelValue.Parent = ReplicatedStorage

	runCrumbsValue = Instance.new("IntValue") :: IntValue
	runCrumbsValue.Name = tostring(vn.RunCrumbs or "RunCrumbsValue")
	runCrumbsValue.Parent = ReplicatedStorage

	phaseValue = Instance.new("StringValue") :: StringValue
	phaseValue.Name = tostring(vn.RoundPhase or "RoundPhase")
	phaseValue.Parent = ReplicatedStorage

	wheelValue = Instance.new("StringValue") :: StringValue
	wheelValue.Name = tostring(vn.WheelResult or "WheelResultValue")
	wheelValue.Parent = ReplicatedStorage

	messageValue = Instance.new("StringValue") :: StringValue
	messageValue.Name = tostring(vn.Message or "MessageValue")
	messageValue.Parent = ReplicatedStorage

	messageSeq = Instance.new("IntValue") :: IntValue
	messageSeq.Name = tostring(vn.MessageSeq or "MessageSeq")
	messageSeq.Parent = ReplicatedStorage

	kickRemote = Instance.new("RemoteEvent") :: RemoteEvent
	kickRemote.Name = tostring(rn.Kick or "KickRequest")
	kickRemote.Parent = ReplicatedStorage
	kickRemote.OnServerEvent:Connect(handleKick)

	resetRemote = Instance.new("RemoteEvent") :: RemoteEvent
	resetRemote.Name = tostring(rn.Reset or "ResetRequest")
	resetRemote.Parent = ReplicatedStorage
	resetRemote.OnServerEvent:Connect(handleReset)

	wheelRemote = Instance.new("RemoteEvent") :: RemoteEvent
	wheelRemote.Name = tostring(rn.SpinWheel or "SpinWheelRequest")
	wheelRemote.Parent = ReplicatedStorage
	wheelRemote.OnServerEvent:Connect(handleWheel)

	buyRemote = Instance.new("RemoteEvent") :: RemoteEvent
	buyRemote.Name = tostring(rn.BuyCosmetic or "BuyCosmeticRequest")
	buyRemote.Parent = ReplicatedStorage
	buyRemote.OnServerEvent:Connect(handleBuy)

	equipRemote = Instance.new("RemoteEvent") :: RemoteEvent
	equipRemote.Name = tostring(rn.EquipCosmetic or "EquipCosmeticRequest")
	equipRemote.Parent = ReplicatedStorage
	equipRemote.OnServerEvent:Connect(handleEquip)

	-- Связать препятствия с раундом.
	ObstacleService.setEnergyCallbacks(addEnergy, deductEnergy)
	ObstacleService.setOnMessage(say)
	ObstacleService.setOnCrumbCollected(function(kind: string)
		if kind == "collection" then
			runCrumbs += 5
			for _, player in ipairs(Players:GetPlayers()) do
				SaveService.addCrumbs(player, 5, "коллекционная крошка")
			end
			say("Коллекционная крошка! +5 крошек (сохраняется даже при поражении)")
		end
		syncValues()
	end)
	ObstacleService.setOnSpiderCapture(function()
		doLose("паук поймал Колобка.")
	end)
	ObstacleService.setBallAccess(function()
		return KolobokService.getBall()
	end, function(stuck: boolean)
		KolobokService.setStuck(stuck)
	end)
	KolobokService.setOnFall(function(_reason: string)
		deductEnergy(GameConfig.Track.FALL_ENERGY_PENALTY or 5)
		say("Колобок упал! Возврат на чекпоинт, -5 энергии")
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequestAt[player] = nil
		lastRejectWarnAt[player] = nil
	end)

	local level1 = GameConfig.getLevel(1)
	maxEnergy = (level1.MaxEnergy or 100) :: number
	energy = maxEnergy
	syncValues()

	RunService.Heartbeat:Connect(onHeartbeat)

	print("[CrazyAmazy] RoundService: раунд готов (энергия, уровни, победа/поражение, колесо, витрина)")
end

function RoundService.getPhase(): RoundPhase
	return phase
end

function RoundService.getEnergy(): number
	return energy
end

function RoundService.getLevel(): number
	return currentLevel
end

return RoundService
