--!strict
-- CrazyAmazy — серверный модуль (ServerScriptService)
-- Этап 3: инициализация KolobokService (физика Колобка, удары, остановка)

local KolobokService = require(script.Parent:WaitForChild("KolobokService.lua"))

local function init(): ()
	print("[CrazyAmazy Server] init — Этап 3 physics sandbox")
	KolobokService.init()
end

init()
