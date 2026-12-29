# Proposal

## Why

Оверлей отстаёт от upstream: `app-ai/openspec-bin` стоит на 2.4.2 (релиз 21.12.2026), последний стабильный релиз OpenSpec — 2.5.0 (29.12.2026, minor). Запуск обновления пред-подтверждён оператором по отчёту проверки обновлений. Изменения релиза — внутри бинарников (skills и CLI-логика); состав ассетов, layout, лицензия и зависимости не менялись, так что это рутинный version bump (прецеденты — `2026-12-23-bump-openspec-opencode-ebuilds`, `2026-12-24-bump-paho-mqtt-c-1-3-17`).

Changelog-дайджест (источник — release notes GitHub v2.5.0, единственный релиз в диапазоне 2.4.2 → 2.5.0):

- **Minor** (#2485, #2487): `openspec instructions apply --json` получил поле `trackingFiles` (имена файлов с задачами change); список `tasks` в том же выводе объявлен deprecated (возвращается как есть, удаление — в следующем мажоре). На эбилд не влияет — это контракт CLI-вывода, не packaging.
- **Patches**: placement настроек в `openspec/config.yaml` (#2475); восстановлены safeguards Explore skill, потерянные при сокращении в 2.4.2 (#2478); фикс standalone-инсталлера для curl, exiting 0 на 404 при `--retry` (#2499); edge cases preset-метаданных (#2507); сокращение skills Apply/Archive/Bulk archive/Propose/Sync/Update/Verify с выносом доп. инструкций в reference-файлы (#2484–#2511).
- **Breaking-изменений, влияющих на план правки ebuild'ов, нет**; новых зависимостей нет (standalone-ELF, `RDEPEND`/`DEPEND` пустые и в 2.5.0 не появляются); USE-флаги не меняются (опций сборки у готового бинарника нет). Release notes рекомендуют `openspec update` после апгрейда — follow-up пользователя, не часть оверлея.

## What Changes

- Новый эбилд `app-ai/openspec-bin/openspec-bin-2.5.0.ebuild` (тег `v2.5.0`) — побайтовая копия `openspec-bin-2.4.2.ebuild` (тело не содержит PV-литералов, версия выводится из имени файла; `SRC_URI`, `RESTRICT="strip"`, `src_install` без изменений).
- `openspec-bin-2.4.2.ebuild` **остаётся** в оверлее — правило проекта: рядом с текущей версией хранится ровно одна предыдущая, откат `emerge =app-ai/openspec-bin-2.4.2` должен оставаться возможным (в отличие от прецедента `2026-12-23-bump-openspec-opencode-ebuilds`, где старый эбилд удалялся — правило устарело).
- Состав ассетов релиза сверен по API GitHub Releases: v2.5.0 — `openspec-linux-x64.tar.gz` (42 719 368 Б) / `openspec-linux-x64-musl.tar.gz` (39 307 329 Б) + darwin/arm64/windows-варианты и `SHA256SUMS`. Имена linux-ассетов совпадают с SRC_URI эбилда, правок тела не требуется.
- Layout тарбола сверен: в корне `openspec-linux-x64.tar.gz` v2.5.0 — `openspec` и `LICENSE`; пути эбилда (`S="${WORKDIR}"`, `dobin openspec`) на месте. LICENSE из тарбола эбилд не использует — текст лицензии по-прежнему raw-файлом с тега; доступность подтверждена: `https://raw.githubusercontent.com/Fission-AI/OpenSpec/v2.5.0/LICENSE` (200, MIT).
- Manifest пакета пересобирается: три distfiles 2.5.0 (два linux-ассета + LICENSE); записи 2.4.2 остаются в Manifest вместе с предыдущим эбилдом.
- Проверка валидности — лестница скилла `build-package`: digest Manifest'ов → `pkgcheck scan` → `emerge --buildpkgonly` из рабочего дерева через `PORTDIR_OVERLAY` (установленный клон `/var/db/repos/babylon_5` версию 2.5.0 ещё не содержит; ручной rsync/копий в клон запрещены — `context` в `openspec/config.yaml`) → инспекция binpkg со сверкой состава установки с действующим спек `openspec-packaging`. Merge не выполнялся (доктрина no-merge). Тяжёлых сборок нет (бинарный пакет), гейт разрешения не применяется; BDEPEND у пакета нет — гейт зависимостей `--buildpkgonly` проходит автоматически.

## Capabilities

### New Capabilities

Нет.

### Modified Capabilities

- `openspec-packaging`: версия пакета и тег меняются с 2.4.2 на 2.5.0 в требовании «Пакет доступен из оверлея как бинарная поставка» (включая сценарий `--version`); в требовании «Готовый бинарник не пересобирается и не изменяется» сценарий с путём эбилда обновляется на `openspec-bin-2.5.0.ebuild`; остальные требования без изменений.

## Impact

- `app-ai/openspec-bin/`: новый `openspec-bin-2.5.0.ebuild`, пересобранный `Manifest` (три distfiles 2.5.0 + сохранённые три distfiles 2.4.2); `openspec-bin-2.4.2.ebuild` и `metadata.xml` не меняются.
- Установленные системы: до штатного `emerge -1av app-ai/openspec-bin` (follow-up пользователя) не меняются; миграций данных нет. После обновления — `openspec update` в проектах с OpenSpec (рекомендация release notes).
- Незакоммиченные изменения отдельного change `bump-basalt-ampere-0-11-0-p4` (`app-ai/basalt-ampere`) в этом change не трогаются и в его коммит не входят.
- README оверлея версию не фиксирует (только строка каталога пакетов) — не обновляется.