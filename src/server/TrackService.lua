--!strict
-- CrazyAmazy — строительство трассы (полная игра)
--
-- Трасса: Печь/старт -> берёзовая зона -> овраг (мост) -> платформа Лисы.
-- Геометрия статична и перестраивается под уровень (rebuild). Декорации
-- не коллизируют, платформы и бортики — коллизируют.
-- Сервер авторитативен: клиент не может изменить геометрию.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local TrackService = {}

local FOLDER_NAME = "CrazyAmazyTrack"
local folder: Folder? = nil
local initialized = false

local function track(): any
	return GameConfig.Track or {}
end

local function groundY(): number
	return (track().GROUND_Y or 1) :: number
end

local function makePart(
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3,
	canCollide: boolean,
	material: Enum.Material
): Part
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

local function clearFolder(): ()
	if folder then
		folder:ClearAllChildren()
	end
end

local function buildPlatforms(): ()
	local t = track()
	local thickness = (t.PLATFORM_THICKNESS or 1) :: number
	local gy = groundY()
	local segments = t.SEGMENTS or {}
	for _, seg in ipairs(segments) do
		local centerZ = (seg.CenterZ or 0) :: number
		local lengthZ = (seg.LengthZ or 30) :: number
		local widthX = (seg.WidthX or 20) :: number
		local color = (seg.Color or Color3.fromRGB(140, 140, 140)) :: Color3
		makePart(
			"Platform_" .. tostring(seg.Name or "Seg"),
			Vector3.new(widthX, thickness, lengthZ),
			Vector3.new(0, gy - thickness / 2, centerZ),
			color,
			true,
			if seg.Name == "Ravine" or seg.Name == "Oven" then Enum.Material.WoodPlanks else Enum.Material.Grass
		)
	end
end

local function buildBumpers(): ()
	local t = track()
	local thickness = (t.PLATFORM_THICKNESS or 1) :: number
	local bumperThickness = (t.BUMPER_THICKNESS or 2) :: number
	local bumperHeight = (t.BUMPER_HEIGHT or 4) :: number
	local gy = groundY()
	local bumperY = gy - thickness + bumperHeight / 2
	local color = Color3.fromRGB(126, 83, 48)
	local segments = t.SEGMENTS or {}
	for _, seg in ipairs(segments) do
		local centerZ = (seg.CenterZ or 0) :: number
		local lengthZ = (seg.LengthZ or 30) :: number
		local widthX = (seg.WidthX or 20) :: number
		local halfW = widthX / 2
		local offsetX = halfW + bumperThickness / 2
		local isRavine = tostring(seg.Name or "") == "Ravine"
		local openSide = tostring(t.RAVINE_OPEN_SIDE or "East")
		-- Западный бортик — всегда. Восточный — везде, кроме оврага (там можно упасть).
		makePart(
			"BumperWest_" .. tostring(seg.Name or "Seg"),
			Vector3.new(bumperThickness, bumperHeight, lengthZ),
			Vector3.new(-offsetX, bumperY, centerZ),
			color,
			true,
			Enum.Material.WoodPlanks
		)
		if not (isRavine and openSide == "East") then
			makePart(
				"BumperEast_" .. tostring(seg.Name or "Seg"),
				Vector3.new(bumperThickness, bumperHeight, lengthZ),
				Vector3.new(offsetX, bumperY, centerZ),
				color,
				true,
				Enum.Material.WoodPlanks
			)
		end
	end
	-- Задняя стенка за Лисой и перед стартом, чтобы шар не укатился за край.
	local foxZ = -110
	makePart(
		"BumperBackFox",
		Vector3.new(32, bumperHeight, bumperThickness),
		Vector3.new(0, bumperY, foxZ),
		color,
		true,
		Enum.Material.WoodPlanks
	)
	makePart(
		"BumperBackStart",
		Vector3.new(28, bumperHeight, bumperThickness),
		Vector3.new(0, bumperY, 20),
		color,
		true,
		Enum.Material.WoodPlanks
	)
end

local function buildSafeZones(): ()
	local t = track()
	local zones = t.SAFE_ZONES or {}
	local size = (t.SAFE_ZONE_SIZE or Vector3.new(8, 0.2, 8)) :: Vector3
	for i, zone in ipairs(zones) do
		local z = (zone :: Vector3)
		makePart(
			"SafeZone" .. tostring(i),
			size,
			Vector3.new(z.X, groundY() + 0.1, z.Z),
			Color3.fromRGB(90, 220, 120),
			false,
			Enum.Material.Neon
		)
	end
end

local function buildDecorations(): ()
	local gy = groundY()
	-- Печь у старта (слева): коробка + труба + светящийся проём.
	makePart("OvenBody", Vector3.new(6, 5, 6), Vector3.new(-9, gy + 2.5, 8), Color3.fromRGB(120, 70, 50), false, Enum.Material.Brick)
	makePart("OvenChimney", Vector3.new(2, 4, 2), Vector3.new(-9, gy + 7, 8), Color3.fromRGB(90, 50, 40), false, Enum.Material.Brick)
	makePart("OvenFire", Vector3.new(3, 2, 0.5), Vector3.new(-9, gy + 1, 5.2), Color3.fromRGB(255, 140, 30), false, Enum.Material.Neon)
	-- Берёзы вдоль берёзовой зоны.
	local treeXs = { -8, 8, -8, 8, -8, 8 }
	local treeZs = { -15, -20, -30, -35, -45, -48 }
	for i = 1, #treeXs do
		local x = treeXs[i] or 0
		local z = treeZs[i] or -30
		makePart("BirchTrunk" .. tostring(i), Vector3.new(1, 6, 1), Vector3.new(x, gy + 3, z), Color3.fromRGB(240, 240, 240), false, Enum.Material.Wood)
		makePart("BirchTop" .. tostring(i), Vector3.new(4, 3, 4), Vector3.new(x, gy + 7.5, z), Color3.fromRGB(70, 160, 70), false, Enum.Material.Grass)
	end
	-- Камни в овраге.
	makePart("RavineRock1", Vector3.new(4, 2, 4), Vector3.new(-4, gy + 1, -62), Color3.fromRGB(110, 110, 110), false, Enum.Material.Slate)
	makePart("RavineRock2", Vector3.new(3, 2, 3), Vector3.new(4, gy + 1, -72), Color3.fromRGB(110, 110, 110), false, Enum.Material.Slate)
	-- Деревянные доски моста и столбики ограждения только декоративные:
	-- открытая сторона оврага остаётся открытой для падения.
	for z = -78, -51, 3 do
		makePart("BridgePlank", Vector3.new(11.8, 0.08, 2.8), Vector3.new(0, gy + 0.04, z), Color3.fromRGB(159, 107, 61), false, Enum.Material.WoodPlanks)
	end
	for _, seg in ipairs(track().SEGMENTS or {}) do
		local width = seg.WidthX or 20
		local middle = seg.CenterZ or 0
		local length = seg.LengthZ or 30
		for z = middle - length / 2 + 2, middle + length / 2 - 2, 7 do
			for _, side in ipairs({-1, 1}) do
				if not (seg.Name == "Ravine" and side == 1) then
					makePart("FencePost", Vector3.new(1, 4.6, 1), Vector3.new(side * (width / 2 + 1), gy + 1.8, z), Color3.fromRGB(103, 59, 30), false, Enum.Material.Wood)
				end
			end
		end
	end
	-- Лес за границами дорожки, цветы и округлые кроны.
	for z = -100, 10, 11 do
		for _, side in ipairs({-1, 1}) do
			local x = side * (19 + (math.abs(z) % 7))
			makePart("ForestFloor", Vector3.new(13, 1, 12), Vector3.new(x, gy - 0.6, z), Color3.fromRGB(88, 145, 65), false, Enum.Material.Grass)
			makePart("ForestTrunk", Vector3.new(1.5, 9, 1.5), Vector3.new(x, gy + 4.5, z), Color3.fromRGB(115, 78, 46), false, Enum.Material.Wood)
			local crown = makePart("ForestCrown", Vector3.new(7, 7, 7), Vector3.new(x, gy + 10, z), Color3.fromRGB(53 + math.abs(z) % 35, 140 + math.abs(z) % 45, 65), false, Enum.Material.Grass)
			crown.Shape = Enum.PartType.Ball
		end
	end
	for z = -45, 15, 5 do
		for _, x in ipairs({-8, 8}) do
			local flower = makePart("Wildflower", Vector3.new(0.6, 0.6, 0.6), Vector3.new(x, gy + 0.4, z), if z % 2 == 0 then Color3.fromRGB(255, 231, 108) else Color3.fromRGB(255, 148, 184), false, Enum.Material.SmoothPlastic)
			flower.Shape = Enum.PartType.Ball
		end
	end
	-- Логово Лисы: тёмный круг за спиной.
	makePart("FoxDen", Vector3.new(10, 8, 2), Vector3.new(0, gy + 4, -109), Color3.fromRGB(60, 40, 30), false, Enum.Material.Slate)
end

local function buildSpawn(): ()
	-- Точка появления игроков рядом со стартом (невидимая, неколлидирующая).
	local spawn = Instance.new("SpawnLocation") :: SpawnLocation
	spawn.Name = "CrazyAmazySpawn"
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.Position = Vector3.new(6, groundY() + 0.5, 12)
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Enabled = true
	spawn.Parent = folder
	-- Отключаем чужие точки появления (как в Этапе 3).
	for _, descendant in ipairs(Workspace:GetDescendants()) do
		if descendant:IsA("SpawnLocation") and descendant ~= spawn then
			local other = descendant :: SpawnLocation
			other.Enabled = false
		end
	end
end

function TrackService.init(): ()
	if initialized then
		return
	end
	initialized = true
	Lighting.ClockTime = 14
	Lighting.Brightness = 2.5
	Lighting.Ambient = Color3.fromRGB(115, 126, 100)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 158, 132)
	folder = Instance.new("Folder") :: Folder
	folder.Name = FOLDER_NAME
	folder.Parent = Workspace
	TrackService.rebuild(1)
	print("[CrazyAmazy] TrackService: трасса построена (Печь -> берёзы -> овраг -> Лиса)")
end

function TrackService.rebuild(levelNumber: number): ()
	if not folder then
		return
	end
	local level = GameConfig.getLevel(levelNumber or 1)
	clearFolder()
	buildPlatforms()
	buildBumpers()
	buildSafeZones()
	buildDecorations()
	buildSpawn()
	print(string.format("[CrazyAmazy] TrackService: уровень %d (%s)", levelNumber or 1, tostring(level.Name or "")))
end

function TrackService.getStartPosition(): Vector3
	local t = track()
	local p = t.START_POSITION
	if typeof(p) == "Vector3" then
		return p
	end
	return Vector3.new(0, 3.05, 10)
end

function TrackService.getSafeZones(): { Vector3 }
	local zones = track().SAFE_ZONES or {}
	local out: { Vector3 } = {}
	for _, z in ipairs(zones) do
		if typeof(z) == "Vector3" then
			table.insert(out, z)
		end
	end
	if #out == 0 then
		table.insert(out, Vector3.new(0, 1, 10))
	end
	return out
end

function TrackService.getSafeZoneRadius(): number
	return (track().SAFE_ZONE_RADIUS or 6) :: number
end

function TrackService.getKillDepth(): number
	return (track().KILL_DEPTH or 20) :: number
end

function TrackService.getFallPenalty(): number
	return (track().FALL_ENERGY_PENALTY or 5) :: number
end

function TrackService.getGroundY(): number
	return groundY()
end

return TrackService
