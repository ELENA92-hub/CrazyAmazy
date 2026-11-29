--!strict
-- CrazyAmazy — общие константы (ReplicatedStorage, ModuleScript)
-- На Этапе 1 это заглушка. Баланс и константы добавляются начиная с Этапа 6.

local Shared = {}

Shared.Balance = {
	-- Все числа — гипотезы до плейтеста (Этап 3+)
	STOP_SPEED_THRESHOLD = 0.5,   -- X: порог скорости для остановки (studs/сек)
	STOP_HOLD_SECONDS = 1.0,      -- Y: время удержания порога для остановки (сек)
}

return Shared
