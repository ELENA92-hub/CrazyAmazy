--!strict
-- CrazyAmazy — общие константы физики (Этап 3)
-- Все числа — временные гипотезы до плейтеста. Не менять без контрольного теста.

local PhysicsConfig = {}

-- Остановка: порог скорости (studs/сек) — гипотеза X
PhysicsConfig.STOP_SPEED_THRESHOLD = 0.5
-- Остановка: время удержания порога подряд (сек) — гипотеза Y
PhysicsConfig.STOP_HOLD_SECONDS = 1.0

-- Диапазон угла удара (градусы, 0 = вправо, по часовой стрелке) — гипотезы
PhysicsConfig.MIN_KICK_ANGLE = 0
PhysicsConfig.MAX_KICK_ANGLE = 360

-- Диапазон силы удара — гипотезы
PhysicsConfig.MIN_KICK_FORCE = 10
PhysicsConfig.MAX_KICK_FORCE = 60 -- снижена, чтобы шар не улетал слишком далеко

-- Масса Колобка — гипотеза
PhysicsConfig.KOLOBOK_MASS = 8 -- увеличена, чтобы инерция была меньше

-- Интервал проверки остановки (сек) — не на каждый кадр
PhysicsConfig.STOP_CHECK_INTERVAL = 0.05

-- Трение материала Колобка (выше = быстрее затухает) — гипотеза
PhysicsConfig.FRICTION = 2.0

-- Коэффициент линейного затухания скорости в Heartbeat (1.0 = нет затухания, 0.9 = сильное) — гипотеза
PhysicsConfig.DAMPING = 0.97

return PhysicsConfig
