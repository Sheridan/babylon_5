# Proposal

## Why

Оверлей `babylon_5` содержит ~16 пакетов с ~13 уникальными upstream'ами; сейчас проверка новых релизов — ручной обход каждого источника, а `update-package` работает только по запросу на один пакет. Нужен массовый read-only обзор «есть ли обновления по оверлею целиком» с отчётом (включая дайджест changelog'ов) и управляемым запуском обновлений — с подтверждением оператора на каждый пакет и выполнением в subagent'ах, чтобы основная сессия не блокировалась на длительных пайплайнах.

Дополнительно: процедура «дайджест changelog» сейчас инлайн в `update-package` (§5.1) и не покрывает источники, которые просит новый workflow (коммиты, issues/PR из release notes). Вынос её в общий рецепт `_shared/` (по образцу `package-recon.md`) делает процедуру единой для обоих workflow.

## What Changes

- Новый скилл `.opencode/skills/check-updates/` (SKILL.md + references/recipes.md): инвентарь оверлея → проверка upstream'ов (теги/релизы, bundled-эбилды, live-9999, commit-пины) → отчёт с дайджестами changelog → подтверждение каждого обновления оператором → запуск обновлений subagent'ами (по одному, последовательно) через пайплайн `update-package` с пред-подтверждённым контекстом → сводный отчёт с follow-up'ами. Фаза проверки — read-only: ebuild'ы, Manifest'ы и OpenSpec change'ы не создаются и не правятся.
- Новый общий рецепт `.opencode/skills/_shared/changelog-digest.md`: источники — релизы GitHub, сообщения коммитов, выборочно issues/PR, на которые ссылаются release notes (через `gh`, утилита аутентифицирована); fallback — diff тегов/журнал коммитов при отсутствии релизов; формат — русский дайджест с packaging-акцентами и указанием источника.
- Модификация скилла `update-package`: §5.1 («Разведка changelog») переписывается как ссылка на общий рецепт `_shared/changelog-digest.md` (по образцу ссылки на `package-recon.md`) — поведение не меняется, источник процедуры становится единым.
- Дайджест из отчёта `check-updates` НЕ передаётся subagent'у: тот выполняет полный пайплайн `update-package` независимо (собственный recon changelog/зависимостей/layout); его гейт «неожиданное breaking» сохраняется — при расхождении с картиной, по которой оператор подтвердил запуск, subagent останавливается и рапортует.

## Capabilities

### New Capabilities

- `package-check-workflow`: воспроизводимый пайплайн массового обновления-чека оверлея `babylon_5` — активация запросом «проверь обновления пакетов»; инвентарь пакетов с семействами/lockstep; проверка источников (релизы/теги, bundled-эбилды апстрима, live-ebuild'ы, commit-пины); отчёт с дайджестом changelog каждого пакета с новой версией; подтверждение запуска обновления оператором по каждому finding'у в главной сессии; выполнение подтверждённых обновлений subagent'ами по одному через `update-package`; сводный отчёт и follow-up'ы.

### Modified Capabilities

- `package-update-workflow`: требование «Разведка changelog и пересказ» — процедура чтения changelog/release notes и пересказа теперь задаётся общим рецептом `.opencode/skills/_shared/changelog-digest.md` (источники: релизы GitHub, сообщения коммитов, выборочные issues/PR из release notes); требование к результату (пересказ на русском, packaging-акценты, до любой правки файлов) сохраняется.

## Impact

- Новые файлы: `.opencode/skills/check-updates/SKILL.md`, `.opencode/skills/check-updates/references/recipes.md`, `.opencode/skills/_shared/changelog-digest.md`, спек `openspec/specs/package-check-workflow/spec.md` (после архивации).
- Правки: `.opencode/skills/update-package/SKILL.md` (§5.1 → ссылка на рецепт), дельта спека `package-update-workflow`.
- Рецепты проверяющих команд заимствуются по пути из `update-package/references/recipes.md` (§1 gh-разведка, §5 bundled-дифф) и `_shared/package-recon.md` — без дублирования фактов машины.
- Ebuild'ы, Manifest'ы, профили оверлея не затрагиваются; доктрина no-merge наследуется через `update-package`/`build-package`.