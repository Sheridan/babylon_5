# Design

## Context

См. `proposal.md` — Why. Состояние оверлея, важное для подхода:

- `app-ai/opencode-bin/opencode-bin-2.4.1.ebuild` — бинарная поставка: `UPSTREAM_URI`/`LICENSE_URI` выводятся из `${PV}`, ассеты linux-x64 выбираются ветвлением `elibc_glibc`/`elibc_musl` × `baseline` (`IUSE="baseline"`), `RDEPEND` = `dev-vcs/git`, `sys-apps/ripgrep`, `RESTRICT="strip"`. Текст лицензии — raw-файл `LICENSE` с тега (ассета нет, проверено на 2.4.1).
- `app-ai/openspec-bin/openspec-bin-2.1.1.ebuild` — то же упрощённое: `UPSTREAM_URI` из `${PV}`, ветвление только по `elibc` (baseline-ассетов у OpenSpec нет), LICENSE — raw-файл с тега, `RESTRICT="strip"`, зависимостей нет.
- Прошлый bump (`openspec/changes/archive/2026-11-26-bump-strata-opencode-ebuilds/`) зафиксировал практику: одна версия пакета в категории, старый эбилд удаляется, `Manifest` пересобирается; в Non-Goals того изменения openspec-bin был помечен как «не трогаем, 2.1.1 == upstream» — upstream ушёл вперёд, ограничение снято.

Проверено по GitHub Releases API и HEAD-запросами перед plan'ом:

- `v2.4.3` (opencode, 2026-11-29) отдаёт те же четыре linux-x64-ассета, что и 2.4.1; LICENSE-ассета нет; `https://github.com/anomalyco/opencode/raw/v2.4.3/LICENSE` доступен (200).
- `v2.2.0` (OpenSpec, 2026-11-24) отдаёт те же `openspec-linux-x64.tar.gz` и `openspec-linux-x64-musl.tar.gz`; LICENSE-ассета нет и в 2.1.1 (у нас уже raw-путь); `https://raw.githubusercontent.com/Fission-AI/OpenSpec/v2.2.0/LICENSE` доступен (200, тот же объём, что и distfile 2.1.1).
- Release notes 2.4.2/2.4.3 (opencode) и 2.2.0 (OpenSpec) не объявляют ни новых внешних инструментов, ни смены имён ассетов, ни смены лицензии.

## Goals / Non-Goals

**Goals:**
- Оба эбилда отличаются от предыдущих версий ровно одной строкой (PV) — ноль дрейфа в SRC_URI, USE, зависимостях и `src_install`.
- Дать `app-ai/openspec-bin` собственную специфику, чтобы требование о версии проверялось так же, как у opencode (см. `specs/openspec-packaging/spec.md`).

**Non-Goals:**
- Не трогаем `app-ai/strata` (у него собственные открытые изменения) и `metadata.xml` обеих категорий.
- Не добавляем USE-флаги, shell-completion, systemd-юниты и прочую системную интеграцию — это противоречит требованию «только бинарник, без системной интеграции».
- Не переводим пакеты в стабильные KEYWORDS (`amd64` без `~`) — остаётся `~amd64`.
- Не заводим отдельной специфики для процесса bumps (процедурные шаги живут в `tasks.md`).

## Decisions

1. **Только PV, правок в теле эбилда нет.** Все URL и имена distfiles параметризованы `${PV}`/`${P}`, имена ассетов в новых релизах совпали. Альтернатива (переписать SRC_URI «на будущее» с SHA256SUMS-ассетом) отвергнута: digest и так фиксируется в Manifest, а расхождение имён видно на `ebuild ... manifest`.
2. **Старый эбилд удаляем, новая версия одна.** SLOT=0, Portage сам выберет старшую; второй эбилд плодит лишние distfiles в Manifest и двоичную поддержку. Пользователь подтвердил этот вариант.
3. **Новая capability называется `openspec-packaging`** — по образцу существующей `opencode-packaging` (плоская организация `openspec/specs/`, суффикс `-packaging` уже занят как имя контракта поставки пакета). Вариант `binary-delivery` для обоих пакетов отвергнут: он смешал бы два разных пакета в одной capability и потребовал бы переименования существующей специфики.
4. **Новая специфика описывает поведение 2.2.0 как текущее**, без раздела «история версий»: требование фиксирует версию и тег, как это делает `opencode-packaging`. Требование про установку skills из самого CLI включено потому, что это наблюдаемое поведение именно этого бинарника (2.1.1+ не требуют Git/сети для `openspec init`) и оно объясняет, почему пакету не нужны зависимости.
5. **`Manifest` пересобирается штатным `ebuild … clean manifest`.** Альтернатива — руками подставлять хеши из ассетов `SHA256SUMS` релиза: Portage считает BLAKE2B/SHA512 сам, а SHA256 в его Manifest не используется.

## Risks / Trade-offs

- [Имя или набор ассетов в новом релизе могли измениться] → `ebuild … clean manifest` для обоих эбилдов скачивает все distfile-варианты и падает на отсутствующем URL; это и есть проверка, она выполняется до коммита.
- [Отсутствующий или изменившийся LICENSE на теге] → raw-URL для обоих тегов проверен HEAD-запросом до применения; digest distfile фиксируется в Manifest, при смене текста `manifest` покажет новое содержимое — его нужно осознанно принять (лицензия MIT у обоих пакетов остаётся).
- [musl-сборка opencode не запускается на нашей glibc-машине] → musl-ассет проверяется только до фазы `install` (digest + распаковка + наличие бинарника); запуск — на glibc-ассете. Это ограничение известного окружения сборки, не регрессия.
- [Новые runtime-зависимости, не объявленные в notes] → smoke-тест после merge (`opencode --version`, `openspec --version`, `openspec init` во временном каталоге); при жалобах зависимость добавляется отдельным изменением.
- [Откат удалённого эбилда] → `git revert` коммита оверлея возвращает старый эбилд и его Manifest; distfiles старых версий остаются в `DISTDIR`.

## Migration Plan

1. Положить новые эбилды, удалить старые, `ebuild … clean manifest` в обеих категориях.
2. `pkgcheck scan app-ai/opencode-bin app-ai/openspec-bin` — без новых ошибок.
3. Пользователь обновляет оверлей и ставит: `emerge -1av app-ai/opencode-bin app-ai/openspec-bin`, затем smoke-команды из `tasks.md`.
4. Откат — `git revert` коммита оверлея + повторный `emerge` старых версий.

## Open Questions

(нет)
