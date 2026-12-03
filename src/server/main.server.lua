--!strict
-- CrazyAmazy — точка входа сервера (ServerScriptService)
-- Этап 3: physics sandbox. Вся логика Колобка — в модуле KolobokService.

local serverContainer = assert(script.Parent, "main.server.lua: отсутствует script.Parent")
local KolobokService = require(serverContainer:WaitForChild("KolobokService"))

KolobokService.init()
