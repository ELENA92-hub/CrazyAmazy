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

## Экспериментальная сборка (поверх Этапа 4; не релиз v1.0)
- `default.project.json`: неразрывные пробелы заменены обычными для корректного JSON; структура не менялась. Все запускающие скрипты: `main.server.lua`, `main.client.lua`, `KickInput.client.lua`, `CameraFollow.client.lua`; вспомогательные — `*.lua`. В `require`/`WaitForChild` — имена без суффиксов. `PhysicalProperties.new` — только 3 аргумента.
- `src/shared/GameConfig.lua` (новый): трасса, уровни, энергия, Лиса, препятствия, косметика, колесо, сохранения, имена Remote/Value.
- `src/server/TrackService.lua` (новый): трасса Печь → берёзы → овраг → Лиса, бортики, безопасные зоны/чекпоинты, спавн.
- `src/server/FoxService.lua` (новый): Лиса с головой по фиксированному ритму, зона пасти, `FoxPhase`/`FoxMouthOpen` для HUD.
- `src/server/ObstacleService.lua` (новый): батут, жвачка, паутина, паук (телеграф → захват), бревно, гильотина, скалка-блин, энергетические и коллекционные крошки. Триггеры — серверные проверки дистанции с кулдаунами.
- `src/server/KolobokService.lua` (переработан): шар на старте трассы, торможение/остановка как в Этапе 3, чекпоинты, падение с возвратом, `Stuck` для паутины. `KickRequest` теперь обрабатывает `RoundService`.
- `src/server/SaveService.lua` (новый): DataStore-профиль (крошки, лучший счёт, уровни, косметика), leaderstats, автосохранение, `BindToClose`, fallback без падения при недоступности DataStore.
- `src/server/RoundService.lua` (новый): энергия и цена удара, победа (пасть) / поражение (энергия 0, паук), уровни, колесо Фортуны, витрина, Remote `ResetRequest`/`SpinWheelRequest`/`BuyCosmeticRequest`/`EquipCosmeticRequest`, Value `EnergyValue`/`LevelValue`/`RoundPhase` и др.
- `src/client/KickInput.client.lua` (расширен): энергия и цена удара, фаза Лисы, уровень/крошки/рекорд, сообщения, колесо, витрина, экраны победы/поражения, кнопка «Взгляд на Лису».
- `src/client/CameraFollow.client.lua` (расширен): режим камеры у Лисы.
- `README.md`: структура, запуск, как играть, чек-лист теста.
- Статус: синтаксис Luau проверен компилятором; запуск в Roblox Studio не выполнялся — нужен реальный тест и запись в `docs/TEST_LOG.md`.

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
