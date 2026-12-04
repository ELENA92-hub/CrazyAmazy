--!strict
-- CrazyAmazy — сохранения профиля (Этап 12)
--
-- Профиль: крошки, лучший (минимальный) счёт ударов, пройденные уровни,
-- купленная/выбранная косметика. DataStore с pcall и ретраями:
-- временный сбой НЕ обнуляет прогресс (остаётся in-memory копия).
-- Клиент баланс не передаёт — все изменения только здесь, по серверным событиям.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage:WaitForChild("GameConfig"))

local SaveService = {}

local initialized = false
local store: DataStore? = nil

export type Profile = {
	version: number,
	crumbs: number,
	bestKicks: number, -- 0 = ещё не побеждал
	highestLevel: number,
	levelsCompleted: number,
	totalWins: number,
	totalKicks: number,
	ownedCosmetics: { string },
	equippedCosmetic: string,
}

local profiles: { [Player]: Profile } = {}
-- Не записываем временный профиль поверх данных, если загрузка не удалась.
local loadSucceeded: { [Player]: boolean } = {}

local function defaultProfile(): Profile
	return {
		version = (GameConfig.Save.SCHEMA_VERSION or 1) :: number,
		crumbs = 0,
		bestKicks = 0,
		highestLevel = 1,
		levelsCompleted = 0,
		totalWins = 0,
		totalKicks = 0,
		ownedCosmetics = { "default" },
		equippedCosmetic = "default",
	}
end

local function sanitize(raw: any): Profile
	local p = defaultProfile()
	if typeof(raw) ~= "table" then
		return p
	end
	local function num(key: string, fallback: number): number
		local v = raw[key]
		if typeof(v) == "number" and v == v and math.abs(v) < math.huge then
			return v
		end
		return fallback
	end
	p.crumbs = math.max(0, math.floor(num("crumbs", 0)))
	p.bestKicks = math.max(0, math.floor(num("bestKicks", 0)))
	p.highestLevel = math.max(1, math.floor(num("highestLevel", 1)))
	p.levelsCompleted = math.max(0, math.floor(num("levelsCompleted", 0)))
	p.totalWins = math.max(0, math.floor(num("totalWins", 0)))
	p.totalKicks = math.max(0, math.floor(num("totalKicks", 0)))
	p.version = math.max(1, math.floor(num("version", 1)))
	local owned = raw["ownedCosmetics"]
	if typeof(owned) == "table" then
		local list: { string } = {}
		for _, id in ipairs(owned) do
			if typeof(id) == "string" and GameConfig.getCosmetic(id) then
				table.insert(list, id)
			end
		end
		if #list == 0 then
			list = { "default" }
		end
		p.ownedCosmetics = list
	end
	local equipped = raw["equippedCosmetic"]
	if typeof(equipped) == "string" and GameConfig.getCosmetic(equipped) then
		p.equippedCosmetic = equipped
	else
		p.equippedCosmetic = "default"
	end
	return p
end

local function updateLeaderstats(player: Player, profile: Profile): ()
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		return
	end
	local crumbsValue = leaderstats:FindFirstChild("Crumbs")
	if crumbsValue and crumbsValue:IsA("IntValue") then
		(crumbsValue :: IntValue).Value = profile.crumbs
	end
	local bestValue = leaderstats:FindFirstChild("BestKicks")
	if bestValue and bestValue:IsA("IntValue") then
		(bestValue :: IntValue).Value = profile.bestKicks
	end
	local levelValue = leaderstats:FindFirstChild("Level")
	if levelValue and levelValue:IsA("IntValue") then
		(levelValue :: IntValue).Value = profile.highestLevel
	end
end

local function loadProfile(player: Player): Profile
	local fallback = defaultProfile()
	if not store then
		return fallback
	end
	local key = "player_" .. tostring(player.UserId)
	local retries = (GameConfig.Save.LOAD_RETRIES or 3) :: number
	for _ = 1, retries do
		local ok, result = pcall(function()
			return (store :: DataStore):GetAsync(key)
		end)
		if ok then
			loadSucceeded[player] = true
			return sanitize(result)
		end
		task.wait(1)
	end
	warn(string.format("[CrazyAmazy] SaveService: не удалось загрузить профиль %s, выдаём дефолт (прогресс не обнулён)", player.Name))
	return fallback
end

local function saveProfile(player: Player): ()
	local profile = profiles[player]
	if not profile or not store or not loadSucceeded[player] then
		return
	end
	local key = "player_" .. tostring(player.UserId)
	local snapshot = {
		version = profile.version,
		crumbs = profile.crumbs,
		bestKicks = profile.bestKicks,
		highestLevel = profile.highestLevel,
		levelsCompleted = profile.levelsCompleted,
		totalWins = profile.totalWins,
		totalKicks = profile.totalKicks,
		ownedCosmetics = profile.ownedCosmetics,
		equippedCosmetic = profile.equippedCosmetic,
	}
	local ok, err = pcall(function()
		(store :: DataStore):SetAsync(key, snapshot)
	end)
	if not ok then
		warn(string.format("[CrazyAmazy] SaveService: не удалось сохранить профиль %s: %s", player.Name, tostring(err)))
	end
end

function SaveService.init(): ()
	if initialized then
		return
	end
	initialized = true

	local storeName = tostring(GameConfig.Save.STORE_NAME or "CrazyAmazyProfile_v1")
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(storeName)
	end)
	if ok and result then
		store = result
	else
		warn(string.format("[CrazyAmazy] SaveService: DataStore недоступен (%s) — играем без сохранения", tostring(result)))
		store = nil
	end

	local function onPlayerAdded(player: Player): ()
		local stats = Instance.new("Folder") :: Folder
		stats.Name = "leaderstats"
		stats.Parent = player
		local crumbsValue = Instance.new("IntValue") :: IntValue
		crumbsValue.Name = "Crumbs"
		crumbsValue.Parent = stats
		local bestValue = Instance.new("IntValue") :: IntValue
		bestValue.Name = "BestKicks"
		bestValue.Parent = stats
		local levelValue = Instance.new("IntValue") :: IntValue
		levelValue.Name = "Level"
		levelValue.Parent = stats

		local profile = loadProfile(player)
		if player.Parent ~= Players then
			loadSucceeded[player] = nil
			return
		end
		profiles[player] = profile
		updateLeaderstats(player, profile)
		print(string.format("[CrazyAmazy] SaveService: профиль %s загружен (крошки %d, лучший %d, уровень %d)", player.Name, profile.crumbs, profile.bestKicks, profile.highestLevel))
	end

	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	Players.PlayerRemoving:Connect(function(player: Player)
		saveProfile(player)
		profiles[player] = nil
		loadSucceeded[player] = nil
	end)

	-- Автосохранение.
	task.spawn(function()
		while true do
			task.wait(GameConfig.Save.AUTOSAVE_SECONDS or 60)
			for player, _ in pairs(profiles) do
				saveProfile(player)
			end
		end
	end)

	game:BindToClose(function()
		for player, _ in pairs(profiles) do
			saveProfile(player)
		end
	end)

	print("[CrazyAmazy] SaveService: сохранения готовы")
end

function SaveService.getProfile(player: Player): Profile?
	return profiles[player]
end

function SaveService.getCrumbs(player: Player): number
	local p = profiles[player]
	if p then
		return p.crumbs or 0
	end
	return 0
end

function SaveService.addCrumbs(player: Player, amount: number, reason: string): number
	local profile = profiles[player]
	if not profile then
		return 0
	end
	local delta = amount or 0
	if typeof(delta) ~= "number" then
		delta = 0
	end
	profile.crumbs = math.max(0, (profile.crumbs or 0) + delta)
	updateLeaderstats(player, profile)
	print(string.format("[CrazyAmazy] SaveService: %s %+d крошек (%s), всего %d", player.Name, delta, reason or "", profile.crumbs))
	return profile.crumbs
end

function SaveService.recordKick(player: Player): ()
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.totalKicks = (profile.totalKicks or 0) + 1
end

function SaveService.recordWin(player: Player, kicks: number, levelNumber: number): ()
	local profile = profiles[player]
	if not profile then
		return
	end
	local k = kicks or 0
	if typeof(k) ~= "number" or k < 1 then
		k = 1
	end
	if profile.bestKicks == 0 or k < profile.bestKicks then
		profile.bestKicks = k
	end
	profile.totalWins = (profile.totalWins or 0) + 1
	profile.levelsCompleted = (profile.levelsCompleted or 0) + 1
	local lvl = levelNumber or 1
	if typeof(lvl) ~= "number" or lvl < 1 then
		lvl = 1
	end
	if lvl + 1 > (profile.highestLevel or 1) then
		profile.highestLevel = lvl + 1
	end
	updateLeaderstats(player, profile)
end

function SaveService.isCosmeticOwned(player: Player, id: string): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	for _, owned in ipairs(profile.ownedCosmetics or {}) do
		if owned == id then
			return true
		end
	end
	return false
end

function SaveService.buyCosmetic(player: Player, id: string): (boolean, string)
	local profile = profiles[player]
	if not profile then
		return false, "Профиль не загружен"
	end
	local item = GameConfig.getCosmetic(id)
	if not item then
		return false, "Нет такой косметики"
	end
	if SaveService.isCosmeticOwned(player, id) then
		return false, "Уже куплено"
	end
	local price = (item.Price or 0) :: number
	if (profile.crumbs or 0) < price then
		return false, "Не хватает крошек"
	end
	profile.crumbs = (profile.crumbs or 0) - price
	table.insert(profile.ownedCosmetics, id)
	updateLeaderstats(player, profile)
	return true, "Куплено: " .. tostring(item.Name or id)
end

function SaveService.equipCosmetic(player: Player, id: string): (boolean, string)
	local profile = profiles[player]
	if not profile then
		return false, "Профиль не загружен"
	end
	if not SaveService.isCosmeticOwned(player, id) then
		return false, "Сначала купи"
	end
	profile.equippedCosmetic = id
	return true, "Выбрано"
end

function SaveService.getEquippedColor(player: Player): Color3
	local profile = profiles[player]
	local id = "default"
	if profile and profile.equippedCosmetic then
		id = profile.equippedCosmetic
	end
	local item = GameConfig.getCosmetic(id)
	if item and item.Color then
		return item.Color
	end
	return Color3.fromRGB(255, 200, 50)
end

return SaveService
