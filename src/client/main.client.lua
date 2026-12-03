--!strict
-- CrazyAmazy — клиентский модуль (StarterPlayerScripts)
-- Этап 3: точка входа клиента.
-- KickInput.client.lua — отдельный LocalScript в той же папке, Rojo запустит его автономно.

local Players = game:GetService("Players")

local player = Players.LocalPlayer

print(string.format("[CrazyAmazy Client] init — Этап 3 physics sandbox (игрок %s)", player.Name))
