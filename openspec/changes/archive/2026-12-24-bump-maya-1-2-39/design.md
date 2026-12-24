# Design

## Decisions

### 1. LLAMA_COMMIT — не меняется

Подтверждённый оператором объём включал «обновить LLAMA_COMMIT, если он изменился». Проверка по тарболу `v1.2.39`:

- `third_party/ggml/VERSION.txt` → `3cf03257f219afbe7334045ff7c6a06ac68c627d`;
- `setup.py` → `LLAMA_CPP_COMMIT = "3cf03257f219afbe7334045ff7c6a06ac68c627d"`;
- текущий эбилд 1.1.93 → тот же коммит.

Пин не изменился — distfile llama.cpp перекачивается только под новым именем (`llama.cpp-1.2.39.tar.gz`), байт-тот же коммит. `src_prepare` эбилда self-check'ит пин в обеих копиях (`VERSION.txt` и `setup.py`) и падает при расхождении — расхождение версий пина и эбилда невозможно молча.

### 2. Новые движки — в списке сборки под гейтом `cuda || hip`

`maya-qwen4moe` и `maya-nemochonk` апстрим конфигурирует **дефолтно и без GPU-флагов** (`MAYA_QWEN4MOE`/`MAYA_NEMOCHONK=ON`, include в CMakeLists unconditional; у обоих есть CPU-ветка — qwen4 официально работает на CPU). Эбилд добавляет их в `wanted` только при `USE=cuda || USE=hip`:

- спека-сценарий «Сборка без GPU-флагов — движки не установлены» и предупреждение `pkg_postinst` «Maya has no CPU-only engine» остаются правдивыми;
- в GPU-сборках оба движка получают свои CUDA/HIP-ветки (`cmake/qwen4moe.cmake`, `cmake/nemochonk.cmake` — branches для CUDA и HIP на месте);
- пересечение wanted×configured в `src_compile` и молчаливый пропуск ненайденных бинарников в `src_install` делают список безопасным для любой USE-комбинации;
- CPU-only сборки (`MAYA_QWEN4MOE_ONLY`, каталог `build-cpu`) не паковются — follow-up (требовал бы правки спека и postinst).

Альтернатива (паковать CPU-движки безусловно) изменила бы поведение пакета за пределами bump'а и ломала бы два существующих сценария спека — отклонена.

### 3. Лицензия — `LICENSE="MIT"` сохраняется; attribution-лицензия документируется

С v1.2.0 каталоги движков (`src/qwen4moe`, `src/nemochonk`, `tools/qwen4*`, `tools/nemochonk*`, `tests/qwen4moe`, `tests/nemochonk`, `docs/qwen4moe`, `cmake/qwen4moe.cmake`, `cmake/nemochonk.cmake`, `include/maya/sycl_compat/nemochonk/`, `tools/qwen4moe_*.py`, `tools/test_*`) — под **Project Maya Attribution License 1.0** (SPDX `LicenseRef-Maya-Attribution-1.0`): MIT плюс условия — (1) notices во всех копиях, (2) prominent attribution в первом разделе README/главной documentation, в UI (About/`--version`), в release notes каждого релиза, добавляющего части Derived Work, (3) no misrepresentation. Корневой `LICENSE` — по-прежнему MIT (текст обновлён апстримом, суть та же).

Обработка в эбилде:

- дерево ставится целиком (`doins -r "${S}"/.`) — все per-каталожные `LICENSE` движков и `LICENSES.md` (индекс) едут с деревом в нетронутом виде → условие (1) выполнено;
- `LICENSES.md` добавлен в `dodoc` (индекс лицензий пакета);
- `files/README.gentoo` (собственная документация пакета — «announcement»-поверхность для условия (2c)) получает оба текста Attribution Notice («Qwen4 engine by Peasant Smith / Project Maya - …», «Mistral 5 Nano engine by Peasant Smith / Project Maya - …») и описание лицензионного статуса каталогов движков;
- условие (2a) для самого апстрим-текста выполнено его README (notices в первой секции, строки 51/53), который эбилд ставит как documentation; (2b) — нетронутым кодом апстрима (`maya-qwen4moe --version`/`--licence` печатают notice и лицензию);
- (3) — пакет ничего не присваивает: DESCRIPTION/HOMEPAGE/metadata указывают на Project Maya.

`LICENSE="MIT"` сохраняется сознательно: attribution-лицензия — MIT с notice-условиями; в Gentoo нет токена для `LicenseRef-*`, а формальная декларация потребовала бы создать каталог `licenses/` оверлея — структурное решение для мейнтейнера, не принимаемое молча в рамках bump'а (follow-up в отчёте; спека-требование «лицензией MIT» при этом остаётся правдивым для корневого LICENSE).

### 4. SYCL/Metal/CPU-бэкенды — не паковались и не пакуются

`MAYA_ENABLE_SYCL` (Intel GPU, default OFF) существует со времён 1.1.93 и намеренно не паковался (зафиксировано в change `bump-maya-1-1-93`); `MAYA_ENABLE_METAL` — Apple Silicon (не применимо к `~amd64`); `cpu`-бэкенд (`build-cpu`) — для CPU-only сборок qwen4moe (см. решение 2). `IUSE="cuda hip vision"` и `REQUIRED_USE` не меняются; новых опций сборки, требующих USE-флагов, у 1.2.39 нет (`MAYA_NC_*`/`HY4_*` — runtime-env переключатели).

### 5. Каталог оверлея — qwen4-кванты в него не попадают

`files/maya-catalog` статически парсит `QUANTS`/`*_IDS`/`MODELS`. Кванты Qwen4-35B-A3B в `QUANTS` не лежат (отдельная апстрим-таблица/модуль) → в `maya-list-available` не появятся; nemochonk-строки появляются автоматически (лежат в QUANTS, `tools/nemochonk/download.json` заполнен — smoke-проверка парсинга на дереве 1.2.39 выполнена при разведке: все id 1.1.93 сохранены, `nemochonk-maya-{s,m,l}` на месте). Расширение каталога qwen4-квантами — функциональность за пределами bump'а, отдельный change (follow-up).