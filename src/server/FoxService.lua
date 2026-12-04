--!strict
-- CrazyAmazy — Лиса как цель (Этап 5)
--
-- Лиса стоит в конце трассы и поворачивает голову по фиксированному ритму
-- (синус, не подстраивается под игрока). Сервер проверяет попадание по зоне
-- приёма пасти; клиентская анимация сама по себе победу не выдаёт.
-- Клиенту отдаются FoxPhase (0..1) и FoxMouthOpen для индикатора фазы.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local FoxService = {}

local FOLDER_NAME = "CrazyAmazyFox"
local folder: Folder? = nil
local initialized = false

local pivot = Vector3.new(0, 5, -98)
local yawRad = 0
local timeAccum = 0
local period = 6

local headParts: { Part } = {}
local headOffsets: { CFrame } = {}
local mouthZonePart: Part? = nil

local phaseValue: NumberValue? = nil
local openValue: BoolValue? = nil

local function foxConfig(): any
	return GameConfig.Fox or {}
end

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part") :: Part
	part.Name = name
	part.Size = size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = material
	part.Color = color
	part.Parent = folder
	return part
end

local function buildFox(): ()
	if not folder then
		return
	end
	folder:ClearAllChildren()
	headParts = {}
	headOffsets = {}

	-- Тело, хвост, уши-основание (статичные, не вращаются).
	local body = makePart("FoxBody", Vector3.new(6, 4, 8), Color3.fromRGB(230, 120, 40), Enum.Material.Plastic)
	body.Position = Vector3.new(0, 3, -103)
	body.Shape = Enum.PartType.Ball
	local tail = makePart("FoxTail", Vector3.new(3, 3, 5), Color3.fromRGB(230, 120, 40), Enum.Material.Plastic)
	tail.Shape = Enum.PartType.Ball
	tail.Position = Vector3.new(0, 3, -108)
	tail.CFrame = CFrame.new(tail.Position) * CFrame.Angles(0.5, 0, 0)
	local tip = makePart("FoxTailTip", Vector3.new(3, 3, 2), Color3.fromRGB(255, 240, 220), Enum.Material.Plastic)
	tip.Position = Vector3.new(0, 4.5, -110)
	local leg1 = makePart("FoxLeg1", Vector3.new(1.5, 2, 1.5), Color3.fromRGB(120, 60, 20), Enum.Material.Plastic)
	leg1.Position = Vector3.new(-2, 1, -101)
	local leg2 = makePart("FoxLeg2", Vector3.new(1.5, 2, 1.5), Color3.fromRGB(120, 60, 20), Enum.Material.Plastic)
	leg2.Position = Vector3.new(2, 1, -101)

	-- Голова (вращается вокруг pivot). Локальные смещения от pivot.
	local function addHeadPart(name: string, size: Vector3, localOffset: CFrame, color: Color3): ()
		local p = makePart(name, size, color, Enum.Material.Plastic)
		table.insert(headParts, p)
		table.insert(headOffsets, localOffset)
	end

	addHeadPart("FoxHead", Vector3.new(5, 4, 5), CFrame.new(0, 0, 0), Color3.fromRGB(230, 120, 40))
	addHeadPart("FoxSnout", Vector3.new(3, 2, 3), CFrame.new(0, -0.5, 3.5), Color3.fromRGB(255, 220, 180))
	addHeadPart("FoxEarL", Vector3.new(1.5, 2, 1), CFrame.new(-1.8, 2.5, -0.5), Color3.fromRGB(200, 90, 30))
	addHeadPart("FoxEarR", Vector3.new(1.5, 2, 1), CFrame.new(1.8, 2.5, -0.5), Color3.fromRGB(200, 90, 30))
	addHeadPart("FoxEyeL", Vector3.new(0.8, 0.8, 0.5), CFrame.new(-1.2, 0.5, 2.6), Color3.fromRGB(20, 20, 20))
	addHeadPart("FoxNose", Vector3.new(0.9, 0.7, 0.5), CFrame.new(0, 0, 5.05), Color3.fromRGB(45, 26, 24))
	addHeadPart("FoxCheekL", Vector3.new(1.3, 0.5, 0.3), CFrame.new(-1.5, -0.7, 2.6), Color3.fromRGB(255, 198, 150))
	addHeadPart("FoxCheekR", Vector3.new(1.3, 0.5, 0.3), CFrame.new(1.5, -0.7, 2.6), Color3.fromRGB(255, 198, 150))
	addHeadPart("FoxEyeR", Vector3.new(0.8, 0.8, 0.5), CFrame.new(1.2, 0.5, 2.6), Color3.fromRGB(20, 20, 20))

	-- Зона приёма пасти: полупрозрачная неоновая зона перед мордой.
	-- Показывает игроку, куда нужно попасть. Не коллизирует.
	local mouth = makePart("FoxMouthZone", Vector3.new(6, 4, 4), Color3.fromRGB(255, 60, 60), Enum.Material.Neon)
	mouth.Transparency = 0.6
	mouth.CanCollide = false
	mouthZonePart = mouth
	table.insert(headParts, mouth)
	table.insert(headOffsets, CFrame.new(0, -0.5, 5.5))

	-- Установить начальные CFrame.
	local base = CFrame.new(pivot)
	for i, p in ipairs(headParts) do
		local off = headOffsets[i] or CFrame.new()
		p.CFrame = base * off
	end
end

local function updateHead(dt: number): ()
	timeAccum += dt
	local amplitude = math.rad(foxConfig().AMPLITUDE_DEG or 50)
	local omega = (2 * math.pi) / math.max(1, period)
	yawRad = math.sin(timeAccum * omega) * amplitude
	local base = CFrame.new(pivot) * CFrame.Angles(0, yawRad, 0)
	for i, p in ipairs(headParts) do
		local off = headOffsets[i] or CFrame.new()
		p.CFrame = base * off
	end
	-- Индикаторы для HUD.
	local phase = (math.sin(timeAccum * omega) + 1) / 2
	local openDeg = foxConfig().OPEN_DEG or 20
	local isOpen = math.abs(math.deg(yawRad)) < openDeg
	if phaseValue then
		phaseValue.Value = phase
	end
	if openValue then
		openValue.Value = isOpen
	end
	-- Подсветка зоны пасти: ярче, когда пасть по центру.
	if mouthZonePart then
		mouthZonePart.Transparency = if isOpen then 0.25 else 0.65
	end
end

function FoxService.init(): ()
	if initialized then
		return
	end
	initialized = true
	folder = Instance.new("Folder") :: Folder
	folder.Name = FOLDER_NAME
	folder.Parent = Workspace

	local names = GameConfig.Values or {}
	phaseValue = Instance.new("NumberValue") :: NumberValue
	phaseValue.Name = tostring(names.FoxPhase or "FoxPhase")
	phaseValue.Value = 0.5
	phaseValue.Parent = ReplicatedStorage

	openValue = Instance.new("BoolValue") :: BoolValue
	openValue.Name = tostring(names.FoxMouthOpen or "FoxMouthOpen")
	openValue.Value = true
	openValue.Parent = ReplicatedStorage

	FoxService.rebuild(1)
	RunService.Heartbeat:Connect(updateHead)
	print("[CrazyAmazy] FoxService: Лиса готова (фиксированный ритм, серверная проверка пасти)")
end

function FoxService.rebuild(levelNumber: number): ()
	local level = GameConfig.getLevel(levelNumber or 1)
	period = (level.FoxPeriod or 6) :: number
	if period < 1 then
		period = 6
	end
	buildFox()
end

function FoxService.getMouthPosition(): Vector3
	-- Пасть — перед мордой головы. Считаем из текущего yaw, без зависимости от Part.
	local forward = Vector3.new(math.sin(yawRad), 0, math.cos(yawRad))
	-- Голова смотрит в +Z (к приближающемуся шару). Морда смещена вперёд.
	return pivot + forward * 5.5 + Vector3.new(0, -0.5, 0)
end

function FoxService.isBallInMouth(ballPosition: Vector3): boolean
	local mouthPos = FoxService.getMouthPosition()
	local radius = (foxConfig().MOUTH_RADIUS or 5) :: number
	return (ballPosition - mouthPos).Magnitude <= radius
end

function FoxService.getPhase(): number
	if phaseValue then
		return phaseValue.Value
	end
	return 0.5
end

function FoxService.isMouthOpen(): boolean
	if openValue then
		return openValue.Value
	end
	return true
end

return FoxService
