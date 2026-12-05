# Design

## Context

Оверлей держит одну версию `app-ai/strata`; предыдущий bump (0.2.23) установил практику: копия-эбилд без содержательных правок там, где drift-аудит не показал расхождений; версии не захардкожены; проверяемые интерфейсы апстрима перечисляются в proposal и не перепроверяются с нуля. Хост разработки: RTX 5080, CUDA 13.5, живой инстанс `strata@unsloth-ud-q4_k_xl`.

Существенный new-fact 0.2.26–0.2.28 относительно 0.2.23: семейство **Qwen4-35B-A3B** живёт вне основной таблицы каталога — setup.py (`QWEN4_FAMILIES`, ключ = константа `qwen4_family.FAMILY`) + модуль `strata_control/qwen4_family.py` (чистые данные: `FAMILY`, `TAG`, `TITLE`, `BY`, `LICENSE_NOTE`, `BUILDS`, `GGUF_BUILDS`, `BUILD_ABOUT`, `FILES` — размеры и SHA-256, `GGUF_QUANTS`/`GGUF_FILES`/`GGUF_PLE_SHARDS`) + `qwen4_fit.py` (подгонка памяти). Все сборки Qwen4 работают на компоненте движка формы `strata-q4-lite` — отдельная сборка дерева с `-DSTRATA_GEOMETRY=q4_lite`; `package_engine.py` 0.2.28 упаковывает её новой опцией `--shape` («свой компонент strata-q4-lite, установленный рядом с основным»). Установленный `strata-catalog` этого не знает, поэтому решение пользователя «собирать локально» затрагивает и эбилд, и каталожный хелпер.

## Goals / Non-Goals

**Goals:**
- Эбилд собирает обе сборки движка (основная flash_next + форма q4_lite) при `USE=cuda|hip` и упаковывает два компонента штатным `package_engine.py`.
- `strata-list-available` и вся модельная обвязка видят `qwen4-35b-a3b` и его 9 сборок; `strata-download-model` ставит инстанс `qwen4-35b-a3b-<build>`.
- Все прежние требования спеков остаются истинными (манифест, лицензии, bundling, изоляция инстансов).

**Non-Goals:**
- Починка повторной регистрации основного движка после bump'а (штамп) — отдельный change `engine-component-integrity-and-reregistration`.
- SYCL/Intel Arc, Metal, сборка `strata-inkling`/`strata-hy4`, `AMD-GPU-PRO-EULA` в metadata.xml, расхождение `strata admin components add engine` vs `strata components add-build` в тексте спека.
- Подгонки RAM/VRAM для Qwen4 в списке: апстрим вычисляет их функциями `qwen4_fit`, статический парсинг их не воспроизводит — печатаем `?` (прецедент: строка `unsloth-ud-iq4_xs-v31`).

## Decisions

**1. Вторая сборка дерева — отдельный CMAKE_USE_DIR-подобный каталог, по образцу vision.** Эбилд уже умеет второй configure/build: `VISION_BUILD="${WORKDIR}/${P}_vision_build"`. Тот же приём для `Q4LITE_BUILD="${WORKDIR}/${P}_q4lite_build"`: configure с `-DSTRATA_GEOMETRY=q4_lite` и тем же набором (`STRATA_PORTABLE=ON`, `-DSTRATA_BUILD_TESTS=OFF`, флаги CUDA/HIP, архитектуры, host-компилятор, флаги пользователя), compile целевых программ. Цели закрепить в drift-аудите (в 0.2.28 `strata`-движок собирается в под-cmake: `cmake/strata_gpu_engine.cmake` собирает `strata`, host `strata-q4-lite` — по `PACKAGE_PROGRAMS` cuda/hip-пакеты держат обе программы; точный список `add_executable` и условие его появления — первый пункт аудита). Альтернатива — не собирать (отклонена пользователем: установщик тогда тянет движок из сети, что противоречит локально-первому подходу оверлея). Альтернатива «одна сборка,geometry как параметр» невозможна: геометрия — компиляция ядер, один бинарник не обслуживает обе формы.

**2. Упаковка формы-компонента — второй вызов `package_engine.py --shape q4_lite`.** Тот же `--src` (staging), те же `--backend/--version/--arch/--min-driver/--search`, что у основного вызова; `--shape` даёт свой каталог компонента и свой `BUILD.json` (форма видна апстриму через `shape_engine.installed(SHAPE)`). Существующий цикл `--verify` обходит все каталоги `engine/*/` автоматически. Стартовые условия: staging для второй сборки собирается из `Q4LITE_BUILD` (бинарники) по той же процедуре `library_check.py`→бандл→LICENSE-BUNDLED→BUILD.json; `vision_field`/`vision_archs` при `USE=vision` — как у основного. Альтернатива — писать BUILD.json руками: отклонено, апстрим уже реализовал `--shape`.
  Правка по результатам drift-аудита 1.2 (05.12): `--out` НЕ тот же — имя каталога у `--shape` форму не включает (`<ver>-<platform>-<backend>`, как у основного), поэтому форма-компонент ставится в собственный корень `${ED}/usr/lib/strata/shapes/q4_lite/engine/` — layout апстримовского hand-install (`shape_engine.root(shape)` = `shapes/<shape>`, `ec.scan` ходит по `engine/<пакет>/`); в `engine/` он был бы коллизией имён и «mistake» из `shape_engine.hand_install_note`. Аудит также нашёл, что форма — ДВЕ сборки (главное дерево с `-DSTRATA_GEOMETRY=q4_lite` → `strata` и standalone `engine/src/q4lite` → `strata-q4-lite`), и что при `backend=hip` `package_engine.py` требует `hipblaslt_version` + таблицы `tuning/` (`stage_tuning.py` для обоих stagings). `--verify` и manifest-refresh в `pkg_preinst` расширены на `shapes/*/engine`. Регистрация формы — расширение `files/strata-engine-register` (копия в `<components>/shapes/<shape>/engine/<каталог>`, путь hand-install; `components add-build` форму не регистрирует).

**3. Каталог: расширяем `strata-catalog`, а не заводим второй хелпер.** Хелпер уже парсит setup.py `ast`-ом без импорта; для Qwen4 добавляется второй источник: `strata_control/qwen4_family.py` — его константы (`FAMILY`, `TAG`, `TITLE`, `BY`, `LICENSE_NOTE`, `BUILDS`, `GGUF_BUILDS`, `BUILD_ABOUT`, `FILES`, `GGUF_QUANTS` с `shard1`-кортежами) — чистые литералы, читаемые тем же `_dict_fields`/`literal`-подходом; ключ `QWEN4_FAMILIES` в setup.py — `ast.Name` (`qwen4_family.FAMILY`), резолвится по константе модуля. Семантика вывода:
- `models` / `strata-list-available`: пара `qwen4-35b-a3b/<build>`, id = `qwen4-35b-a3b-<build>` (апстримовый ран-конфиг `strata-<TAG><build-lower>.json` — та же формула `tag+model`, что у остальных; тег `qwen4-35b-a3b-` уже с дефисом, проверка формулы — задача аудита на распакованном дереве);
- `download_gb`: `.strata`-сборки — размер файла модели + PLE-Q4 (по `FILES`), GGUF — `shard1` + PLE-шард 2 (`GGUF_FILES["shard2"]`) + MTP + mmproj (по `GGUF_QUANTS`/`GGUF_FILES`); RAM/VRAM — `?`;
- `license qwen4-35b-a3b` — `LICENSE_NOTE`; `GATED` не расширяется (семейство свободно, `released: true` в `data/qwen4-sources.json` 0.2.28);
- `for-id`/`show`/`check_pair` — те же функции, просто с парами из нового источника.
Альтернативы: печатать qwen4 отдельной секцией вне каталога (ломает `strata-download-model`, который проверяет пару хелпером), импортировать модуль (запрещено: setup.py при импорте — интерактивный установщик; qwen4_family.py при импорте тянет `qwen4_fit`), вычислять RAM парсингом `qwen4_fit` (хрупко и бессмысленно).

**4. Размер файла хелпера: кап pkgcheck.** `files/` сейчас ~49.96 КиБ при капе 50 КиБ (TotalSizeViolation, упомянут в самом эбилде). Добавка в `strata-catalog` (~2–3 КиБ кода) обязана быть компенсирована: правка пишется компактно (стиль файла — плотные комментарии), при превышении капа лишние КиБ снимаются обрезкой устаревших комментариев хелпера (не логики) — `du -b app-ai/strata/files` контролируется задачей. Инлайн-перенос хелпера в эбилд (как `manifest-refresh`) — запасной план, если компенсация не выйдет; это +12 КиБ к эбилду, делается только при реальной нужде.

**5. RDEPEND: `dev-python/zstandard`.** Новая строка `terminal/requirements.txt` 0.2.28 — единственное изменение зависимостей; добавляется в `python_gen_cond_dep`-блок RDEPEND (`[${PYTHON_USEDEP}]`). `PYTHON_COMPAT`, `requirements-monitor.txt` и прочие зависимости перепроверяются в drift-аудите.

**6. README.gentoo — минимальная правка.** Версия в примере пути лицензий → `strata-0.2.28`; раздел «Models» упоминает семейство `qwen4-35b-a3b` и его компонент движка (одно предложение, чтобы не раздувать файл — там тот же кап на files/). Остальное (сервис, конфиги) не менялось — bump не трогает.

**7. Стартовый источник загрузки Qwen4** (`STRATA_SOURCE`/`--set-source`, Hugging Face vs ModelScope) в обвязку не встраивается: `strata-download-model` не передаёт источник, инсталлятор берёт автоматический; настройка остаётся руками (`STRATA_SOURCE` в daemon.conf инстанса) — фиксируется в README одним предложением только если drift-аудит покажет, что без неё что-то ломается.

## Risks / Trade-offs

- [Цели q4_lite-сборки отличаются от ожидаемых (имена/условия в cmake)] → первый пункт drift-аудита: найти `add_executable` формы-компонента в дереве 0.2.28 (`cmake/strata_gpu_engine.cmake` и ниже), убедиться в цели/условиях до правки эбилда; при расхождении — править эбилд, а не bump.
- [`package_engine.py --shape` требует иных аргументов/порядка (например, отдельного staging)] → аудитор прогоняет упаковку на распакованном дереве до merge; CLI 0.2.28 уже прочитан (`--shape` есть, прежние аргументы на месте), но фактический прогон — задача.
- [Рост `files/` превышает кап pkgcheck] → см. решение 4: компенсация обрезкой комментариев, контроль `du -b`, запасной план — инлайн.
- [Регистрация формы-компонента не покрыта `engine-register`] → сценарий спека требует штатной работы без ручной регистрации; аудитор проверяет, что `strata components add-build` (helper) регистрирует каталог формы (у него свой manifest/BUILD.json с формой); если форма регистрируется тем же механизмом — ничего не менять, иначе — правка `files/strata-engine-register` в объёме этого change'а.
- [Инсталлятор Qwen4 в CONTROL-режиме ведёт себя не как остальные (GPU-опрос, подвыбор PLE/слоёв)] → отложенная live-проверка (согласие пользователя): `strata-download-model qwen4-35b-a3b/Compact` — 9+ ГБ `.strata`-сборки + PLE; до согласия проверяется только статически (флаги, `--yes`, `--no-start`, запись ран-конфига в `STRATA_INSTALL_DIR`).
- [Инстанс Qwen4 занимает другой порт/память] → не в объёме: изоляция инстансов уже гарантирована спеком; live-проверка подтверждает.

## Migration Plan

Штатный `emerge --update`: старый инстанс `strata@unsloth-ud-q4_k_xl` продолжает работать на загруженном коде до `systemctl restart` (рестарт переведёт на 0.1.75.0; повторная регистрация после bump'а — отдельный change, см. Non-Goals). Форма-компонент добавляется рядом, ничего не удаляется; откат — обратный merge на 0.2.23-r4 (эбилд сохраняется в git-истории).

## Open Questions

Нет: расхождения, которые могли бы изменить подход (цели q4_lite, поведение `--shape`, регистрация формы), закреплены как первые пункты drift-аудита с явной остановкой при расхождении.
