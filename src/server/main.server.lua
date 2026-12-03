--!strict
-- CrazyAmazy — серверный модуль (ServerScriptService)
-- Этап 3: инициализация KolobokService (физика Колобка, удары, остановка)

local function requireModule(parent, name)
    local obj = parent:FindFirstChild(name) or parent:FindFirstChild(name .. ".lua")
    if not obj then
        obj = parent:WaitForChild(name, 3) or parent:WaitForChild(name .. ".lua", 3)
    end
    if not obj then
        error(string.format("[CrazyAmazy] Module %q not found in %s", name, parent:GetFullName()))
    end
    return require(obj)
end

local KolobokService = requireModule(script.Parent, "KolobokService.server.lua")

local function init(): ()
	print("[CrazyAmazy Server] init — Этап 3 physics sandbox")
	KolobokService.init()
end

init()
