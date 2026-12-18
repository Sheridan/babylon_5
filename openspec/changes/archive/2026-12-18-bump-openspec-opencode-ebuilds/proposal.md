# Proposal

## Why

Оверлей отстаёт от upstream по обоим CLI-пакетам: `app-ai/openspec-bin` стоит на 2.3.0, последний стабильный релиз OpenSpec — 2.4.1 (12 Dec); `app-ai/opencode-bin` стоит на 2.5.1, последний стабильный релиз opencode — 2.6.4 (18 Dec). Промежуточные релизы (2.4.0 у OpenSpec, 2.6.0–2.6.3 у opencode) не упаковываются — в категории оверлея живёт одна версия, поэтому байп идёт сразу на последние. Изменения релизов — внутри бинарников; состав ассетов, лицензия и зависимости не менялись, так что это рутинный version bump двух пакетов одним изменением (по прецеденту `2026-12-07-bump-openspec-opencode-ebuilds-2-4-5`).

## What Changes

- Новый эбилд `app-ai/openspec-bin/openspec-bin-2.4.1.ebuild` (тег `v2.4.1`); `openspec-bin-2.3.0.ebuild` удаляется.
- Новый эбилд `app-ai/opencode-bin/opencode-bin-2.6.4.ebuild` (тег `v2.6.4`); `opencode-bin-2.5.1.ebuild` удаляется.
- Состав ассетов релизов сверен по API GitHub Releases: OpenSpec v2.4.1 — `openspec-linux-x64.tar.gz` / `openspec-linux-x64-musl.tar.gz`; opencode v2.6.4 — все четыре `opencode-linux-x64[-baseline][-musl].tar.gz`. Имена совпадают с SRC_URI обоих эбилдов, правок тела не требуется — меняется только версия (PV выводится из имени файла).
- Тексты лицензий по-прежнему берутся raw-файлом с тега релиза; доступность подтверждена: `https://raw.githubusercontent.com/Fission-AI/OpenSpec/v2.4.1/LICENSE` и `https://github.com/anomalyco/opencode/raw/v2.6.4/LICENSE` (обе 200, MIT).
- Manifest'ы обеих категорий пересобираются под новые distfiles (старые записи уходят вместе со старыми эбилдами).
- Наблюдение (не решается здесь): пары native/baseline и musl/baseline-musl в opencode 2.6.4 снова идентичны по sha256 (native `df2551f1…`, musl `44dce88b…`) — тот же паттерн, что в 2.4.x/2.5.1; USE-флаг `baseline` остаётся content-neutral, вопрос о его удалении — отдельное изменение (Open Question предшественника).
- Мажорных и ломающих изменений нет: USE-флаги, `RDEPEND` и состав установленных файлов те же. Release notes 2.6.x opencode не объявляют новых внешних runtime-инструментов для Linux; наблюдение о встроенном ripgrep (задача 1.5 предшественника) — тема отдельного изменения про `RDEPEND`.

## Capabilities

### New Capabilities

Нет.

### Modified Capabilities

- `openspec-packaging`: версия пакета и тег меняются с 2.3.0 на 2.4.1 в требовании «Пакет доступен из оверлея как бинарная поставка» (включая сценарий `--version`); остальные требования без изменений.
- `opencode-packaging`: версия пакета и тег меняются с 2.5.1 на 2.6.4 в требовании «Пакет доступен из оверлея как бинарная поставка» (включая сценарий `--version`); остальные требования без изменений.

## Impact

- `app-ai/openspec-bin/`: `openspec-bin-2.3.0.ebuild` → `openspec-bin-2.4.1.ebuild` (только версия), пересборка `Manifest` (три distfiles 2.4.1: два ассета + LICENSE).
- `app-ai/opencode-bin/`: `opencode-bin-2.5.1.ebuild` → `opencode-bin-2.6.4.ebuild` (только версия), пересборка `Manifest` (пять distfiles 2.6.4: четыре ассета + LICENSE).
- Установленные системы: штатный `emerge -1av` переведёт оба пакета на новые версии; миграций данных нет. `app-ai/strata`, `app-ai/maya` и незавершённый change `bump-strata-ebuild-0-2-32` этим изменением не трогаются.