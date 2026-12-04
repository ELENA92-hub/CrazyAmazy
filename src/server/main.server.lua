--!strict
-- CrazyAmazy — точка входа сервера (ServerScriptService)
-- Полная игра: трасса, Лиса, препятствия, энергия, уровни, сохранения.
-- Порядок важен: сначала геометрия, затем шар, затем сохранения и раунд.

local serverContainer = assert(script.Parent, "main.server.lua: отсутствует script.Parent")

local TrackService = require(serverContainer:WaitForChild("TrackService"))
local FoxService = require(serverContainer:WaitForChild("FoxService"))
local ObstacleService = require(serverContainer:WaitForChild("ObstacleService"))
local KolobokService = require(serverContainer:WaitForChild("KolobokService"))
local SaveService = require(serverContainer:WaitForChild("SaveService"))
local RoundService = require(serverContainer:WaitForChild("RoundService"))

TrackService.init()
FoxService.init()
ObstacleService.init()
KolobokService.init()
SaveService.init()
RoundService.init()

print("[CrazyAmazy Server] Полная игра запущена: трасса, Лиса, препятствия, энергия, уровни, сохранения")
