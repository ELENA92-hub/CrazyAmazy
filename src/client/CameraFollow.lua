--!strict
-- CrazyAmazy — камера следует за Колобком (Этап 3)
-- При обзоре не сбрасывает угол/силу (на Этапе 3 угол/сира задаются в UI).

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local kolobok: BasePart? = nil
local offset = Vector3.new(0, 14, 18)

local function findKolobok(): BasePart?
	for _, obj in ipairs(Workspace:GetChildren()) do
		if obj:IsA("BasePart") and obj.Name == "Kolobok" then
			return obj
		end
	end
	return nil
end

kolobok = findKolobok()

RunService.RenderStepped:Connect(function()
	if not kolobok then
		kolobok = findKolobok()
		if not kolobok then
			return
		end
	end

	-- Камера следует за Колобком с фиксированным смещением
	camera.CFrame = CFrame.lookAt(kolobok.Position + offset, kolobok.Position)
end)

print("[CrazyAmazy] CameraFollow.client — камера следует за Колобком")
