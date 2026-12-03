--!strict
-- CrazyAmazy — общие константы физики и тестовой песочницы (Этап 3)
--
-- Все числа — временные гипотезы до плейтеста. Не менять без контрольного теста.
--
-- Оценка модели торможения dv/dt = −k·v − a (расчёт, НЕ измерение в Roblox Studio):
--   сила 10  → старт 14 studs/s → качение ≈ 2.4 с, ≈ 12 studs
--   сила 55  → старт 20 studs/s → качение ≈ 2.7 с, ≈ 18 studs
--   сила 100 → старт 26 studs/s → качение ≈ 3.0 с, ≈ 25 studs
-- Реальные значения печатает сервер при остановке — запишите их в docs/TEST_LOG.md.

local PhysicsConfig = {}

-- --- Остановка (критерий из дизайн-контракта) ------------------------------
-- X: порог скорости (studs/сек). Ниже него Колобок считается почти остановившимся.
PhysicsConfig.STOP_SPEED_THRESHOLD = 0.5
-- Y: сколько секунд подряд скорость должна быть ниже X, чтобы засчитать остановку.
PhysicsConfig.STOP_HOLD_SECONDS = 1.0

-- --- Удар ------------------------------------------------------------------
-- Угол в градусах: 0 = +X (вправо), 90 = +Z (к игроку), 270 = −Z (от игрока).
PhysicsConfig.MIN_KICK_ANGLE = 0
PhysicsConfig.MAX_KICK_ANGLE = 360
PhysicsConfig.DEFAULT_KICK_ANGLE = 270

-- Сила удара — условные единицы, которые выбирает игрок в интерфейсе.
PhysicsConfig.MIN_KICK_FORCE = 10
PhysicsConfig.MAX_KICK_FORCE = 100
PhysicsConfig.DEFAULT_KICK_FORCE = 55

-- Шаг изменения угла и силы кнопками «−» / «+».
PhysicsConfig.KICK_ANGLE_STEP = 15
PhysicsConfig.KICK_FORCE_STEP = 5

-- Скорость старта (studs/сек) при минимальной и максимальной силе удара.
-- Скорость задаётся напрямую (эквивалент импульса J = m·v), поэтому длительность
-- качения определяется только торможением и не зависит от массы и трения.
PhysicsConfig.MIN_KICK_SPEED = 14
PhysicsConfig.MAX_KICK_SPEED = 26

-- --- Торможение -----------------------------------------------------------
-- Горизонтальная скорость гасится по закону dv/dt = −k·v − a:
-- k — вязкое затухание (1/сек), a — постоянное замедление (studs/сек²).
-- Вместе они дают плавный разгон-замедление и полную остановку без «вечного» докатывания.
PhysicsConfig.BRAKE_VISCOUS = 0.8
PhysicsConfig.BRAKE_CONSTANT = 2.0

-- --- Колобок ---------------------------------------------------------------
PhysicsConfig.KOLOBOK_DIAMETER = 4
-- Масса в единицах Roblox. Плотность = масса / объём шара (считается на сервере).
-- Влияет на столкновения с бортиками и персонажами, но не на длительность качения.
PhysicsConfig.KOLOBOK_MASS = 20
PhysicsConfig.KOLOBOK_FRICTION = 0.3
PhysicsConfig.KOLOBOK_ELASTICITY = 0.3
-- Мягкая авто-фиксация: после остановки Колобок закрепляется (Anchored),
-- чтобы не докатывался и чтобы его нельзя было вытолкнуть персонажем.
PhysicsConfig.ANCHOR_WHEN_STOPPED = true

-- --- Тестовая песочница ----------------------------------------------------
-- ORIGIN — центр верхней грани площадки. Вся геометрия считается от него.
PhysicsConfig.World = {
	ORIGIN = Vector3.new(0, 1, -100),
	PLATFORM_SIZE = 64,
	PLATFORM_THICKNESS = 1,
	BUMPER_THICKNESS = 2,
	BUMPER_HEIGHT = 4,
	SPAWN_OFFSET = Vector3.new(0, 0, 18),
	-- Если Колобок упал ниже ORIGIN.Y − KILL_DEPTH, он возвращается на старт.
	KILL_DEPTH = 30,
}

return PhysicsConfig
