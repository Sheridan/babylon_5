# Proposal

## Why

Оверлей отстаёт от upstream по обоим CLI-пакетам: `app-ai/openspec-bin` стоит на 2.4.1, последний стабильный релиз OpenSpec — 2.4.2 (21 Dec, patch); `app-ai/opencode-bin` стоит на 2.6.4, последний стабильный релиз opencode — 2.6.7 (22 Dec). Промежуточных версий в оверлее нет (одна версия на категорию), поэтому байп идёт сразу на последние. Изменения релизов — внутри бинарников; состав ассетов, лицензия и зависимости не менялись, так что это рутинный version bump двух пакетов одним изменением (по прецеденту `2026-12-18-bump-openspec-opencode-ebuilds`).

## What Changes

- Новый эбилд `app-ai/openspec-bin/openspec-bin-2.4.2.ebuild` (тег `v2.4.2`); `openspec-bin-2.4.1.ebuild` удаляется.
- Новый эбилд `app-ai/opencode-bin/opencode-bin-2.6.7.ebuild` (тег `v2.6.7`); `opencode-bin-2.6.4.ebuild` удаляется.
- Состав ассетов релизов сверен по API GitHub Releases: OpenSpec v2.4.2 — `openspec-linux-x64.tar.gz` / `openspec-linux-x64-musl.tar.gz`; opencode v2.6.7 — все четыре `opencode-linux-x64[-baseline][-musl].tar.gz`. Имена совпадают с SRC_URI обоих эбилдов, правок тела не требуется — меняется только версия (PV выводится из имени файла).
- Тексты лицензий по-прежнему берутся raw-файлом с тега релиза; доступность подтверждена: `https://raw.githubusercontent.com/Fission-AI/OpenSpec/v2.4.2/LICENSE` и `https://github.com/anomalyco/opencode/raw/v2.6.7/LICENSE` (обе 200, MIT).
- Manifest'ы обеих категорий пересобираются под новые distfiles (старые записи уходят вместе со старыми эбилдами). Размеры ассетов изменились: opencode x64 129 242 444 → 129 773 307 B, musl 128 712 646 → 129 238 646 B; openspec x64 42 667 513 → 42 695 799 B, musl 39 256 141 → 39 284 054 B.
- Наблюдение (не решается здесь): пары native/baseline и musl/baseline-musl в opencode 2.6.7 снова идентичны по sha256 (native/baseline `528ca8f3…`, musl/baseline-musl `18c3cc58…`) — тот же паттерн, что в 2.4.x/2.5.x/2.6.4; USE-флаг `baseline` остаётся content-neutral, вопрос о его удалении — отдельное изменение (Open Question предшественников).
- Мажорных и ломающих изменений нет: USE-флаги, `RDEPEND` и состав установленных файлов те же. Release notes 2.4.2 у OpenSpec — перестроенный Explore skill (шаги создания change переехали в reference-файлы, которые CLI ставит из своей поставки); release notes 2.6.5–2.6.7 у opencode новых внешних runtime-инструментов для CLI не объявляют.
- Пост-merge действие на машине (не часть оверлея): после обновления openspec-bin выполнить `openspec update` в проектах с OpenSpec — release notes 2.4.2 явно рекомендуют обновить установленные skills; фиксируется в tasks как follow-up.

## Capabilities

### New Capabilities

Нет.

### Modified Capabilities

- `openspec-packaging`: версия пакета и тег меняются с 2.4.1 на 2.4.2 в требовании «Пакет доступен из оверлея как бинарная поставка» (включая сценарий `--version`); в сценарии требования «Готовый бинарник не пересобирается и не изменяется» обновляется путь эбилда на 2.4.2; остальные требования без изменений.
- `opencode-packaging`: версия пакета и тег меняются с 2.6.4 на 2.6.7 в требовании «Пакет доступен из оверлея как бинарная поставка» (включая сценарий `--version`); остальные требования без изменений.

## Impact

- `app-ai/openspec-bin/`: `openspec-bin-2.4.1.ebuild` → `openspec-bin-2.4.2.ebuild` (только версия), пересборка `Manifest` (три distfiles 2.4.2: два ассета + LICENSE).
- `app-ai/opencode-bin/`: `opencode-bin-2.6.4.ebuild` → `opencode-bin-2.6.7.ebuild` (только версия), пересборка `Manifest` (пять distfiles 2.6.7: четыре ассета + LICENSE).
- Установленные системы: штатный `emerge -1av` переведёт оба пакета на новые версии; миграций данных нет. Незавершённые changes `add-gpu-unlock-ebuild` и `add-strata-model-calibrate` этим изменением не трогаются.
- Наблюдение вне оверлея (не чинится здесь): в `/etc/portage/package.accept_keywords/dev-util` остались протухшие записи `dev-util/opencode-bin` и `dev-util/openspec` (пакеты давно переехали в `app-ai/*-bin`) — безвредны, уборка по желанию владельца машины.