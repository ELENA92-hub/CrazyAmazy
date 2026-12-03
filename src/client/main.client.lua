--!strict
-- CrazyAmazy — точка входа клиента (StarterPlayerScripts)
-- Этап 3: physics sandbox. Интерфейс удара создаёт отдельный LocalScript KickInput.

local Players = game:GetService("Players") :: Players

print(string.format("[CrazyAmazy Client] Этап 3: physics sandbox (игрок %s)", Players.LocalPlayer.Name))
