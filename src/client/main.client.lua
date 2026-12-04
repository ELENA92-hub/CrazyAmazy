--!strict
-- CrazyAmazy — точка входа клиента (StarterPlayerScripts)
-- Полная игра: HUD создаёт KickInput, камера — CameraFollow.

local Players = game:GetService("Players") :: Players

print(string.format("[CrazyAmazy Client] Полная игра (игрок %s)", Players.LocalPlayer.Name))
