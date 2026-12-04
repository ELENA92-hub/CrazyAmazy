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

-- Локальная метка и тонкий контур позволяют найти своего персонажа даже за
-- декорациями; они не заменяют тело или внешность Roblox-аватара.
local avatarMarker: BillboardGui? = nil
local avatarHighlight: Highlight? = nil
local function markCharacter(character: Model)
	if avatarMarker then avatarMarker:Destroy() avatarMarker = nil end
	if avatarHighlight then avatarHighlight:Destroy() avatarHighlight = nil end
	local head = character:WaitForChild("Head", 10)
	if localPlayer.Character ~= character or not head or not head:IsA("BasePart") then
		warn("[CrazyAmazy Avatar] Не найдена голова персонажа")
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui", 10)
	if not playerGui or localPlayer.Character ~= character then return end
	local marker = Instance.new("BillboardGui")
	marker.Name = "CrazyAmazyAvatarMarker"
	marker.Adornee = head
	marker.AlwaysOnTop = true
	marker.Size = UDim2.fromOffset(90, 26)
	marker.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
	marker.MaxDistance = 80
	marker.Parent = playerGui
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(61, 89, 55)
	label.BackgroundTransparency = 0.2
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 15
	label.Text = "ВЫ ▼"
	label.Parent = marker
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label
	avatarMarker = marker
	local highlight = Instance.new("Highlight")
	highlight.Name = "CrazyAmazyAvatarOutline"
	highlight.Adornee = character
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillTransparency = 1
	highlight.OutlineColor = Color3.fromRGB(255, 246, 160)
	highlight.OutlineTransparency = 0.15
	highlight.Parent = character
	avatarHighlight = highlight

	-- Одна строка диагностики после того, как камера и место появления успели
	-- обновиться; не требует от игрока искать скрытые свойства в Studio.
	task.delay(3, function()
		local currentCamera = Workspace.CurrentCamera
		if localPlayer.Character ~= character or not head.Parent or not currentCamera then return end
		local screenPosition, onScreen = currentCamera:WorldToViewportPoint(head.Position)
		print(string.format("[CrazyAmazy Avatar] Head=%s, Transparency=%.2f, LocalTransparency=%.2f, onScreen=%s, viewport=(%.0f,%.0f), depth=%.1f", tostring(head.Position), head.Transparency, head.LocalTransparencyModifier, tostring(onScreen), screenPosition.X, screenPosition.Y, screenPosition.Z))
	end)
end
localPlayer.CharacterAdded:Connect(function(character) task.spawn(markCharacter, character) end)
if localPlayer.Character then task.spawn(markCharacter, localPlayer.Character) end
