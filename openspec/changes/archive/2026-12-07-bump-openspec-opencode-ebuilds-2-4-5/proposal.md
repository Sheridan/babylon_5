# Proposal

## Why

Оверлей снова отстаёт от upstream по обоим бинарным пакетам: `app-ai/opencode-bin` стоит на 2.4.3 (upstream — 2.4.5 от 04 Dec), `app-ai/openspec-bin` — на 2.2.0 (upstream — 2.3.0 от 02 Dec, lifecycle actions). Изменения релизов — внутри бинарника; состав ассетов, лицензия и зависимости не менялись, так что это рутинный patch/minor bump.

## What Changes

- Новый эбилд `app-ai/opencode-bin-2.4.5` (тег `v2.4.5`); `opencode-bin-2.4.3.ebuild` удаляется — в категории живёт одна версия.
- Новый эбилд `app-ai/openspec-bin-2.3.0` (тег `v2.3.0`); `openspec-bin-2.2.0.ebuild` удаляется.
- Состав ассетов релизов для linux-x64 не изменился (`opencode-linux-x64[-baseline][-musl].tar.gz`, `openspec-linux-x64[-musl].tar.gz`); текст лицензии по-прежнему берётся raw-файлом с тега — наличие `LICENSE` на тегах `v2.4.5` и `v2.3.0` проверено. Содержимое эбилдов меняется только в версии.
- Manifest обеих категорий пересобираются под новые distfiles (старые записи уходят вместе со старыми эбилдами).
- Мажорных и ломающих изменений нет: USE-флаги, зависимости и состав установленных файлов те же.
- Пререквизит: заархивировать завершённое изменение `bump-openspec-opencode-ebuilds` (все задачи выполнены) — дельта-спеки этого изменения написаны поверх его архивного состояния (`opencode-packaging` на 2.4.3, `openspec-packaging` на 2.2.0). `openspec validate --strict` этого изменения проходит уже сейчас, но c INFO-предупреждением: `openspec archive` откажет MODIFIED-дельте `openspec-packaging`, пока спеки-цели нет в main — поэтому архивация предшественника выполняется первой (задача 0.1).

## Capabilities

### New Capabilities

Нет — capability `openspec-packaging` вводит prerequisite-изменение `bump-openspec-opencode-ebuilds` при своей архивации.

### Modified Capabilities

- `opencode-packaging`: версия пакета и тег меняются с 2.4.3 на 2.4.5 в требовании «Пакет доступен из оверлея как бинарная поставка» (включая сценарий `--version`); остальные требования без изменений.
- `openspec-packaging`: версия пакета и тег меняются с 2.2.0 на 2.3.0 в требовании «Пакет доступен из оверлея как бинарная поставка» (включая сценарий `--version`), и в сценарии требования «Готовый бинарник не пересобирается и не изменяется» обновляется имя файла эбилда (2.2.0 → 2.3.0).

## Impact

- `app-ai/opencode-bin/`: `opencode-bin-2.4.3.ebuild` → `opencode-bin-2.4.5.ebuild` (только PV), пересборка `Manifest` (пять distfiles 2.4.5 вместо 2.4.3).
- `app-ai/openspec-bin/`: `openspec-bin-2.2.0.ebuild` → `openspec-bin-2.3.0.ebuild` (только PV), пересборка `Manifest` (три distfiles 2.3.0 вместо 2.2.0).
- Release notes 2.4.4/2.4.5 opencode и 2.3.0 OpenSpec не объявляют ни новых внешних runtime-инструментов, ни смены имён ассетов, ни смены лицензии. Известные наблюдения, влияющие на оверлей не сейчас: opencode 2.4.4/2.4.5 обновляют bundled ripgrep (15.2.0 → 16.0.0) и кладут его на PATH shell-инструмента (потенциальный повод для пересмотра `RDEPEND`/`sys-apps/ripgrep` — отдельное изменение, вне scope этого bump'а); у OpenSpec 2.3.0 skills и workflows ставит сам CLI через `openspec update` — поведение, уже зафиксированное в `openspec-packaging`.
- Установленные системы: штатный `emerge --update --newuse --deep @world` или `emerge -1av` переведёт на новые версии; миграций данных нет. Эбилды `app-ai/strata` и `app-ai/maya` этим изменением не трогаются.