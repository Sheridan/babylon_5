# Proposal

## Why

Оверлей отстаёт от upstream по обоим бинарным пакетам: `app-ai/opencode-bin` стоит на 2.4.1 (upstream — 2.4.3), `app-ai/openspec-bin` — на 2.1.1 (upstream — 2.2.0, с новым `/openspec` skill router). При этом `app-ai/openspec-bin` до сих пор не описан ни одной спецификацией, в отличие от `opencode-packaging`, — контракт его поставки нигде не зафиксирован.

## What Changes

- Новый эбилд `app-ai/opencode-bin-2.4.3` (тег `v2.4.3`); `opencode-bin-2.4.1.ebuild` удаляется — в категории живёт одна версия.
- Новый эбилд `app-ai/openspec-bin-2.2.0` (тег `v2.2.0`); `openspec-bin-2.1.1.ebuild` удаляется.
- Состав ассетов релизов для linux-x64 не изменился (`opencode-linux-x64[-baseline][-musl].tar.gz`, `openspec-linux-x64[-musl].tar.gz`), текст лицензии по-прежнему берётся raw-файлом с тега — содержимое эбилдов меняется только в версии.
- `app-ai/openspec-bin` получает собственную специфику `openspec-packaging` (новая capability) — по образцу `opencode-packaging`.
- Manifest обеих категорий пересобираются под новые distfiles (старые записи уходят вместе со старыми эбилдами).
- Мажорных и ломающих изменений нет: оба перехода — patch/minor в рамках текущих 2.x-линий, USE-флаги, зависимости и состав установленных файлов те же.

## Capabilities

### New Capabilities

- `openspec-packaging`: наблюдаемое поведение пакета `app-ai/openspec-bin` — бинарная поставка из ассетов GitHub Releases (glibc/musl), получение текста MIT-лицензии с тега релиза, состав установленного пакета и отказ от системной интеграции.

### Modified Capabilities

- `opencode-packaging`: версия пакета и тег меняются с 2.4.1 на 2.4.3 в требовании «Пакет доступен из оверлея как бинарная поставка» (включая сценарий `--version`); остальные требования без изменений.

## Impact

- `app-ai/opencode-bin/`: `opencode-bin-2.4.1.ebuild` → `opencode-bin-2.4.3.ebuild` (только PV), пересборка `Manifest` (пять distfiles 2.4.3 вместо 2.4.1).
- `app-ai/openspec-bin/`: `openspec-bin-2.1.1.ebuild` → `openspec-bin-2.2.0.ebuild` (только PV), пересборка `Manifest` (три distfiles 2.2.0 вместо 2.1.1).
- `openspec/specs/openspec-packaging/spec.md` — появляется при архивации этого изменения.
- Release notes 2.4.2/2.4.3 opencode и 2.2.0 OpenSpec не объявляют ни новых внешних runtime-инструментов, ни смены имён ассетов, ни смены лицензии; известные нам изменения (`/openspec` router у OpenSpec, плавающие правки CLI/TUI у opencode) живут внутри бинарника и на эбилды не влияют.
- Установленные системы: штатный `emerge --update --newuse --deep @world` или `emerge -1av` переведёт на новые версии; миграций данных нет. Эбилд `app-ai/strata` этим изменением не трогается.
