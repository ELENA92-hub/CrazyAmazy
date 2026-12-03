# CrazyAmazy — CHANGELOG

## v0.0 — Этап 0 (контракт)
- `docs/decisions.md`: дизайн-контракт утверждён
  - Основной цикл: пинок Колобка до пасти Лисы, минимум ударов
  - Неизменяемые правила: удары до исчерпания энергии, удар после остановки, серверная валидация, фиксированный ритм Лисы
  - Все числа баланса помечены как гипотезы

## v0.1 — Этап 1 (в работе)
- Rojo-каркас проекта: `default.project.json`, `src/`, `README.md`
- Проверка подключения Rojo к папке CrazyAmazy (Windows)

## v0.2 — Этап 3 (чистая сборка physics sandbox)
- Удалены дубликаты и несовместимые с Rojo имена (`PhysicsConfig.shared.lua`, `main.shared.lua`, `KolobokService.server.lua`, `CameraFollow.client.lua`).
- `src/shared/PhysicsConfig.lua`: конфиг-гипотезы Этапа 3 (порог остановки `STOP_SPEED_THRESHOLD = 0.5`, удержание `STOP_HOLD_SECONDS = 1.0`, угол/сила, торможение `BRAKE_VISCOUS = 0.8` / `BRAKE_CONSTANT = 2.0`, геометрия площадки и бортиков).
- `src/server/KolobokService.lua` + `src/server/main.server.lua`: серверная песочница (площадка 64×64, бортики, `SandboxSpawn`, шар Колобка), обработка `KickRequest` с валидацией и анти-спамом, плавное торможение по `Heartbeat`, возврат состояния `"Moving"` → `"ReadyToKick"` после остановки, защита от падения с площадки.
- `src/client/KickInput.client.lua` + `src/client/main.client.lua`: UI-панель с кнопкой «ПИНКНУТЬ КОЛОБКА», регулировкой угла и силы, отображением статуса и счётчика ударов.

## Планируемые контрольные точки
- v0.1-rojo-scaffold
- v0.2-physics-stop
- v0.3-aim-camera
- v0.4-fox-target
- v0.5-energy
- v0.6-bumper
- v0.7-hazards
- v0.8-crumbs-meta
- v0.9-mobile-playtest
- v1.0-private-test
