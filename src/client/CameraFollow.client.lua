--!strict
-- CrazyAmazy — камера слежения и прицеливания (Этап 4 + взгляд на Лису)
-- Режимы: Ball (за Колобком, позади прицела) и Fox (у Лисы, вид на трассу).
-- Режим переключается кнопкой «Взгляд на Лису» (атрибут CameraMode).
-- Камера не сбрасывает выбранный угол/силу при обзоре.

local Players = game:GetService("Players") :: Players
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService") :: RunService
local Workspace = game:GetService("Workspace") :: Workspace

local PhysicsConfig = require(ReplicatedStorage:WaitForChild("PhysicsConfig"))

local localPlayer = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local CAMERA_DISTANCE = 23
local CAMERA_HEIGHT = 12
local LOOK_AHEAD = 3
local FOLLOW_SMOOTHNESS = 8
local FOX_CAMERA_POS = Vector3.new(14, 12, -88)
local FOX_CAMERA_TARGET = Vector3.new(0, 4, -100)

local function getAimDirection(): Vector3
	local angleAttr = localPlayer:GetAttribute("AimAngleDeg")
	local defaultAngle = PhysicsConfig.DEFAULT_KICK_ANGLE or 270
	local angleDeg = if typeof(angleAttr) == "number" then angleAttr else defaultAngle
	local rad = math.rad(angleDeg)
	return Vector3.new(math.cos(rad), 0, math.sin(rad))
end

RunService.RenderStepped:Connect(function(dt: number)
	if camera ~= Workspace.CurrentCamera then
		camera = Workspace.CurrentCamera
		if not camera then
			return
		end
	end

	if not camera then return end
	local mode = localPlayer:GetAttribute("CameraMode")
	if mode == "Fox" then
		camera.CameraType = Enum.CameraType.Scriptable
		local desired = CFrame.lookAt(FOX_CAMERA_POS, FOX_CAMERA_TARGET)
		local alpha = math.clamp(dt * FOLLOW_SMOOTHNESS, 0, 1)
		camera.CFrame = camera.CFrame:Lerp(desired, alpha)
		return
	end

	local kolobok = Workspace:FindFirstChild("Kolobok") :: BasePart?
	if not kolobok then
		return
	end

	camera.CameraType = Enum.CameraType.Scriptable

	local aimDir = getAimDirection()
	local ballPos = kolobok.Position

	local desiredPos = ballPos - aimDir * CAMERA_DISTANCE + Vector3.new(0, CAMERA_HEIGHT, 0) + Vector3.new(-aimDir.Z, 0, aimDir.X) * 3
	local lookTarget = ballPos + aimDir * LOOK_AHEAD + Vector3.new(0, 1, 0)
	-- Если аватар рядом, держим обоих в кадре, а не только центр шара.
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") and (root.Position - ballPos).Magnitude < 16 then
		lookTarget = lookTarget:Lerp(root.Position, 0.3)
	end
	local desiredCFrame = CFrame.lookAt(desiredPos, lookTarget)

	local alpha = math.clamp(dt * FOLLOW_SMOOTHNESS, 0, 1)
	camera.CFrame = camera.CFrame:Lerp(desiredCFrame, alpha)
end)

-- Стандартная камера Roblox иногда оставляет локальную прозрачность тела
-- после переключения режима. В режиме слежения восстанавливаем видимость
-- своего аватара (реальная Transparency и одежда не изменяются).
RunService:BindToRenderStep("CrazyAmazyAvatarVisibility", Enum.RenderPriority.Camera.Value + 1, function()
	if localPlayer:GetAttribute("CameraMode") == "Fox" then return end
	local character = localPlayer.Character
	if not character then return end
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and part.LocalTransparencyModifier ~= 0 then
			part.LocalTransparencyModifier = 0
		end
	end
end)
