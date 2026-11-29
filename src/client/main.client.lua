--!strict
-- CrazyAmazy — клиентский модуль (StarterPlayerScripts)
-- Этап 3: точка входа клиента (ввод, UI, камера запускаются как отдельные LocalScripts)

local Players = game:GetService("Players")

local player = Players.LocalPlayer

print(string.format("[CrazyAmazy Client] init — Этап 3 physics sandbox (игрок %s)", player.Name))
