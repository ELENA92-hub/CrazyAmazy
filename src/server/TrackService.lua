--!strict
-- CrazyAmazy — строительство трассы (полная игра)
--
-- Трасса: Печь/старт -> берёзовая зона -> овраг (мост) -> платформа Лисы.
-- Геометрия статична и перестраивается под уровень (rebuild). Декорации
-- не коллизируют, платформы и бортики — коллизируют.
-- Сервер авторитативен: клиент не может изменить геометрию.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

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
			Enum.Material.Plastic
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
	local color = Color3.fromRGB(80, 80, 80)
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
			Enum.Material.Plastic
		)
		if not (isRavine and openSide == "East") then
			makePart(
				"BumperEast_" .. tostring(seg.Name or "Seg"),
				Vector3.new(bumperThickness, bumperHeight, lengthZ),
				Vector3.new(offsetX, bumperY, centerZ),
				color,
				true,
				Enum.Material.Plastic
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
		Enum.Material.Plastic
	)
	makePart(
		"BumperBackStart",
		Vector3.new(28, bumperHeight, bumperThickness),
		Vector3.new(0, bumperY, 20),
		color,
		true,
		Enum.Material.Plastic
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
