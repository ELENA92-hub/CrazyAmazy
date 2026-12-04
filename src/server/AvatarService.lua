--!strict
-- Видимый персонаж подходит к мячу и делает замах; физика удара остаётся на сервере.
local TweenService = game:GetService("TweenService")
local AvatarService = {}

function AvatarService.prepareKick(player: Player, ball: BasePart, angle: number)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return
	end
	local direction = Vector3.new(math.cos(math.rad(angle or 270)), 0, math.sin(math.rad(angle or 270)))
	local target = ball.Position - direction * 3.8
	local footTarget = Vector3.new(target.X, root.Position.Y, target.Z)
	-- При дальнем перемещении не заставляем игрока бежать через всю трассу.
	if (root.Position - footTarget).Magnitude > 12 then
		local start = footTarget - direction * 5
		root.CFrame = CFrame.lookAt(start, start + direction)
	end
	humanoid:MoveTo(footTarget)
	task.wait(0.65)
	if not root.Parent or not ball.Parent then return end
	humanoid:MoveTo(root.Position)
	local look = Vector3.new(ball.Position.X, root.Position.Y, ball.Position.Z)
	if (look - root.Position).Magnitude > 0.01 then root.CFrame = CFrame.lookAt(root.Position, look) end
	-- R15: RightHip; R6: Right Hip. Используем C0, не внешние asset ID.
	local hip = character:FindFirstChild("RightHip", true) or character:FindFirstChild("Right Hip", true)
	if hip and hip:IsA("Motor6D") then
		local original = hip.C0
		TweenService:Create(hip, TweenInfo.new(0.14), {C0 = original * CFrame.Angles(math.rad(-35), 0, 0)}):Play()
		task.wait(0.14)
		TweenService:Create(hip, TweenInfo.new(0.12), {C0 = original * CFrame.Angles(math.rad(45), 0, 0)}):Play()
		task.wait(0.12)
		if hip.Parent then TweenService:Create(hip, TweenInfo.new(0.2), {C0 = original}):Play() end
	else
		task.wait(0.26)
	end
end
return AvatarService
