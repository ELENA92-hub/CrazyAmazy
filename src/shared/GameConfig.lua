--!strict
-- CrazyAmazy — общие константы баланса и уровней (полная игра)
--
-- Все числа — временные гипотезы до плейтеста. Не менять без контрольного теста.
-- Сервер читает значения только через этот модуль и всегда с fallback,
-- поэтому отсутствие поля не должно ронять игру (arithmetic on nil).

local GameConfig = {}

-- --- Имена RemoteEvent / Value в ReplicatedStorage ---------------------------
-- Единый источник имён: сервер создаёт, клиент ждёт строго по этим именам
-- (без суффиксов .lua / .server.lua / .shared.lua).
GameConfig.Remotes = {
	Kick = "KickRequest",
	Reset = "ResetRequest",
	SpinWheel = "SpinWheelRequest",
	BuyCosmetic = "BuyCosmeticRequest",
	EquipCosmetic = "EquipCosmeticRequest",
}

GameConfig.Values = {
	RoundState = "RoundState",
	KickCount = "KickCount",
	Energy = "EnergyValue",
	MaxEnergy = "MaxEnergyValue",
	Level = "LevelValue",
	RunCrumbs = "RunCrumbsValue",
	RoundPhase = "RoundPhase",
	FoxPhase = "FoxPhase",
	FoxMouthOpen = "FoxMouthOpen",
	WheelResult = "WheelResultValue",
	Message = "MessageValue",
	MessageSeq = "MessageSeq",
}

-- --- Трасса ------------------------------------------------------------------
-- Трасса идёт от старта (Z = +10) к Лисе (Z = -100) по оси -Z.
-- GROUND_Y — верхняя грань земли. Все платформы имеют толщину 1.
GameConfig.Track = {
	GROUND_Y = 1,
	PLATFORM_THICKNESS = 1,
	-- Сегменты: { name, centerZ, lengthZ, widthX, color }
	-- Центр X всегда 0.
	SEGMENTS = {
		{ Name = "Oven", CenterZ = 5, LengthZ = 30, WidthX = 24, Color = Color3.fromRGB(150, 120, 90) },
		{ Name = "Birch", CenterZ = -30, LengthZ = 40, WidthX = 20, Color = Color3.fromRGB(120, 170, 90) },
		{ Name = "Ravine", CenterZ = -65, LengthZ = 30, WidthX = 12, Color = Color3.fromRGB(140, 110, 70) },
		{ Name = "Fox", CenterZ = -95, LengthZ = 30, WidthX = 28, Color = Color3.fromRGB(170, 130, 90) },
	},
	START_POSITION = Vector3.new(0, 3.05, 10),
	FOX_POSITION = Vector3.new(0, 1, -100),
	-- Бортики: высота/толщина как в Этапе 3.
	BUMPER_THICKNESS = 2,
	BUMPER_HEIGHT = 4,
	-- Овраг: восточная стенка отсутствует (можно упасть), западная есть.
	RAVINE_OPEN_SIDE = "East",
	-- Безопасные зоны остановки (центры XZ). Падение возвращает на последнюю.
	SAFE_ZONES = {
		Vector3.new(0, 1, 10),
		Vector3.new(0, 1, -30),
		Vector3.new(0, 1, -55),
		Vector3.new(0, 1, -85),
	},
	SAFE_ZONE_RADIUS = 6,
	SAFE_ZONE_SIZE = Vector3.new(8, 0.2, 8),
	-- Если шар ниже GROUND_Y - KILL_DEPTH — падение.
	KILL_DEPTH = 20,
	FALL_ENERGY_PENALTY = 5,
}

-- --- Энергия и удары ---------------------------------------------------------
GameConfig.Energy = {
	-- Цена удара: BASE + force * FACTOR (округляется вверх).
	-- force 10 -> 5, force 55 -> 9, force 100 -> 12 (гипотеза).
	COST_BASE = 4,
	COST_PER_FORCE = 0.08,
	-- Батут / энергетическая крошка.
	TRAMPOLINE_RESTORE = 15,
	ENERGY_CRUMB_RESTORE = 10,
	-- Жвачка.
	GUM_COST = 5,
	-- Награда за победу (крошки каждому игроку на сервере).
	WIN_CRUMBS = 20,
}

-- --- Лиса --------------------------------------------------------------------
GameConfig.Fox = {
	-- Радиус зоны приёма пасти (широкая тестовая зона, гипотеза).
	MOUTH_RADIUS = 5,
	-- Амплитуда поворота головы (градусы от центра).
	AMPLITUDE_DEG = 50,
	-- Пасть считается «открытой» (по центру), если |yaw| < OPEN_DEG.
	OPEN_DEG = 20,
}

-- --- Препятствия -------------------------------------------------------------
GameConfig.Obstacles = {
	TRAMPOLINE_POS = Vector3.new(0, 1, -30),
	TRAMPOLINE_SIZE = Vector3.new(6, 1, 6),
	TRAMPOLINE_COOLDOWN = 2,
	TRAMPOLINE_UP = 16,
	TRAMPOLINE_FORWARD = 12,

	GUM_POS = Vector3.new(0, 1, -55),
	GUM_SIZE = Vector3.new(6, 0.6, 6),
	GUM_COOLDOWN = 4,
	GUM_SLOW = 0.15,

	WEB_POS = Vector3.new(0, 1, -70),
	WEB_SIZE = Vector3.new(6, 0.6, 6),
	WEB_COOLDOWN = 4,
	WEB_HOLD_SECONDS = 2,

	SPIDER_Z = -65,
	SPIDER_PERIOD = 6,
	SPIDER_TELEGRAPH_AT = 3,
	SPIDER_ACTIVE_AT = 4,
	SPIDER_CAPTURE_RADIUS = 4,

	LOG_Z = -75,
	LOG_COOLDOWN = 0.5,

	BLADE_Z = -85,

	FLAT_POS = Vector3.new(0, 1, -40),
	FLAT_SIZE = Vector3.new(8, 1.5, 8),
	FLAT_RADIUS = 6,
	FLAT_SECONDS = 5,
	FLAT_SCALE_Y = 0.4,
	FLAT_FRICTION = 0.1,
	FLAT_ELASTICITY = 0.1,

	CRUMB_PICKUP_RADIUS = 3.5,
	CRUMB_SIZE = 1.5,
}

-- --- Уровни ------------------------------------------------------------------
-- Каждый уровень: энергия, ритм Лисы и набор препятствий.
-- Уровни 4+ генерируются из шаблона L3 (см. getLevel).
GameConfig.LEVELS = {
	{
		Name = "Печь и берёзы",
		MaxEnergy = 120,
		FoxPeriod = 6.0,
		HasTrampoline = true,
		HasGum = false,
		HasWeb = false,
		HasSpider = false,
		HasLog = false,
		HasBlade = false,
		HasFlat = false,
		EnergyCrumbs = 3,
		CollectionCrumbs = 2,
	},
	{
		Name = "Овраг и жвачка",
		MaxEnergy = 110,
		FoxPeriod = 4.5,
		HasTrampoline = true,
		HasGum = true,
		HasWeb = true,
		HasSpider = false,
		HasLog = false,
		HasBlade = false,
		HasFlat = false,
		EnergyCrumbs = 3,
		CollectionCrumbs = 3,
	},
	{
		Name = "Паук и скалка",
		MaxEnergy = 100,
		FoxPeriod = 3.5,
		HasTrampoline = true,
		HasGum = true,
		HasWeb = true,
		HasSpider = true,
		HasLog = true,
		HasBlade = true,
		HasFlat = true,
		EnergyCrumbs = 3,
		CollectionCrumbs = 4,
	},
}

-- --- Крошки и косметика (Печь / витрина) ------------------------------------
-- Коллекционные крошки — мета-валюта: сохраняются даже при поражении.
-- Энергетические крошки — только заряд текущего забега (см. ObstacleService).
GameConfig.Cosmetics = {
	{ Id = "default", Name = "Обычный Колобок", Color = Color3.fromRGB(255, 200, 50), Price = 0 },
	{ Id = "berry", Name = "Ягодный", Color = Color3.fromRGB(220, 60, 120), Price = 30 },
	{ Id = "mint", Name = "Мятный", Color = Color3.fromRGB(90, 220, 170), Price = 60 },
	{ Id = "gold", Name = "Золотой", Color = Color3.fromRGB(255, 215, 60), Price = 150 },
}

-- --- Колесо Фортуны ----------------------------------------------------------
-- Бесплатный риск-маршрут, один раз за уровень (общий на сервер).
GameConfig.Wheel = {
	OUTCOMES = {
		{ Kind = "energy", Amount = 30, Weight = 30, Text = "Колесо: +30 энергии!" },
		{ Kind = "crumbs", Amount = 15, Weight = 25, Text = "Колесо: +15 крошек!" },
		{ Kind = "energy", Amount = -10, Weight = 20, Text = "Колесо: -10 энергии..." },
		{ Kind = "none", Amount = 0, Weight = 25, Text = "Колесо: пусто. Попробуй ещё в следующем уровне." },
	},
}

-- --- Сохранения ----------------------------------------------------------------
GameConfig.Save = {
	STORE_NAME = "CrazyAmazyProfile_v1",
	SCHEMA_VERSION = 1,
	AUTOSAVE_SECONDS = 60,
	LOAD_RETRIES = 3,
}

-- --- Колесо/уровни: безопасный доступ ---------------------------------------
function GameConfig.getLevel(levelNumber: number): any
	local n = levelNumber or 1
	if typeof(n) ~= "number" or n < 1 then
		n = 1
	end
	local levels = GameConfig.LEVELS
	if levels and levels[n] then
		return levels[n]
	end
	-- Уровни 4+: шаблон L3 с чуть более быстрым ритмом Лисы.
	local base = (levels and levels[3]) or {
		Name = "Уровень",
		MaxEnergy = 100,
		FoxPeriod = 3.5,
		HasTrampoline = true,
		HasGum = true,
		HasWeb = true,
		HasSpider = true,
		HasLog = true,
		HasBlade = true,
		HasFlat = true,
		EnergyCrumbs = 3,
		CollectionCrumbs = 4,
	}
	return {
		Name = string.format("Уровень %d", n),
		MaxEnergy = base.MaxEnergy or 100,
		FoxPeriod = math.max(2.5, (base.FoxPeriod or 3.5) - (n - 3) * 0.2),
		HasTrampoline = base.HasTrampoline,
		HasGum = base.HasGum,
		HasWeb = base.HasWeb,
		HasSpider = base.HasSpider,
		HasLog = base.HasLog,
		HasBlade = base.HasBlade,
		HasFlat = base.HasFlat,
		EnergyCrumbs = base.EnergyCrumbs or 3,
		CollectionCrumbs = base.CollectionCrumbs or 4,
	}
end

function GameConfig.getCosmetic(id: string): any
	local list = GameConfig.Cosmetics
	if list then
		for _, item in ipairs(list) do
			if item.Id == id then
				return item
			end
		end
	end
	return nil
end

function GameConfig.energyCostForForce(force: number): number
	local f = force or 55
	if typeof(f) ~= "number" then
		f = 55
	end
	local base = GameConfig.Energy.COST_BASE or 4
	local per = GameConfig.Energy.COST_PER_FORCE or 0.08
	return math.max(1, math.ceil(base + f * per))
end

return GameConfig
