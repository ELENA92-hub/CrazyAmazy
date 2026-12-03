--!strict
-- CrazyAmazy — камера слежения и прицеливания (Этап 4)
-- Показывает персонажа, Колобка и направление прицела; плавно следует за шаром в движении.

local Players = game:GetService("Players") :: Players
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService") :: RunService
local Workspace = game:GetService("Workspace") :: Workspace

local PhysicsConfig = require(ReplicatedStorage:WaitForChild("PhysicsConfig"))

local localPlayer = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local CAMERA_DISTANCE = 18
local CAMERA_HEIGHT = 10
local LOOK_AHEAD = 3
local FOLLOW_SMOOTHNESS = 8

local function getAimDirection(): Vector3
	local angleAttr = localPlayer:GetAttribute("AimAngleDeg")
	local defaultAngle = PhysicsConfig.DEFAULT_KICK_ANGLE or 270
	local angleDeg = if typeof(angleAttr) == "number" then angleAttr else defaultAngle
	local rad = math.rad(angleDeg)
	return Vector3.new(math.cos(rad), 0, math.sin(rad))
end

RunService.RenderStepped:Connect(function(dt: number)
	if not camera then
		camera = Workspace.CurrentCamera
		if not camera then
			return
		end
	end

	local kolobok = Workspace:FindFirstChild("Kolobok") :: BasePart?
	if not kolobok then
		return
	end

	camera.CameraType = Enum.CameraType.Scriptable

	local aimDir = getAimDirection()
	local ballPos = kolobok.Position

	-- Камера располагается позади направления прицела и сверху, чтобы были видны и игрок, и Колобок, и стрелка
	local desiredPos = ballPos - aimDir * CAMERA_DISTANCE + Vector3.new(0, CAMERA_HEIGHT, 0)
	local lookTarget = ballPos + aimDir * LOOK_AHEAD + Vector3.new(0, 1, 0)
	local desiredCFrame = CFrame.lookAt(desiredPos, lookTarget)

	local alpha = math.clamp(dt * FOLLOW_SMOOTHNESS, 0, 1)
	camera.CFrame = camera.CFrame:Lerp(desiredCFrame, alpha)
end)
