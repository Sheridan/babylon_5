# Proposal

## Why

Upstream выпустил `v0.2.28` (05.12): приложение и Terminal 0.2.28, Control 0.1.75.0, движок дерева 0.1.75.0. В оверлее стоит `strata-0.2.23-r4`, и пользователи не могут поставить семейство **Qwen4-35B-A3B**: линейка появилась в 0.2.26, но (1) её нет в списке `strata-list-available` — каталожный хелпер пакета читает только таблицу 22 пар (`FAMILIES`/`MODELS` + `SUPPORTED_SELECTIONS`), а Qwen4 живёт в отдельной таблице `QWEN4_FAMILIES` (setup.py) и модуле `strata_control/qwen4_family.py`; (2) все сборки Qwen4, включая GGUF, работают на компоненте движка формы `strata-q4-lite` (сборка дерева с `-DSTRATA_GEOMETRY=q4_lite`), которого эбилд не собирает. Решение пользователя: движок формы собирать локально (подход оверлея — локально-первый).

## What Changes

- Новый эбилд `app-ai/strata-0.2.28` (тег `v0.2.28`), собранный из исходного архива GitHub; старый `strata-0.2.23-r4.ebuild` удаляется (в оверлее одна версия пакета). Без изменений там, где drift-аудит не покажет расхождений: версии не захардкожены (`SRC_URI`, `S`, `engine_pv` читается из `engine/CMakeLists.txt` → 0.1.75.0).
- **Вторая сборка движка формы q4_lite**: при `USE=cuda|hip` эбилд дополнительно конфигурирует и собирает дерево с `-DSTRATA_GEOMETRY=q4_lite` (цель `strata` и host `strata-q4-lite`) и упаковывает его отдельным компонентом `strata-q4-lite` рядом с основным (`package_engine.py --shape q4_lite` — новая опция 0.2.28). Манифест целостности, лицензии, bundling рантаймов и refresh-фаза — те же механизмы, что у основного компонента.
- **Каталог: Qwen4 виден в списке**. `files/strata-catalog` расширяется: парсит (по-прежнему только `ast`, без импорта) `QWEN4_FAMILIES` в setup.py и константы `strata_control/qwen4_family.py` (`FAMILY`, `TAG`, `TITLE`, `BY`, `LICENSE_NOTE`, `BUILDS`, `GGUF_BUILDS`, `BUILD_ABOUT`, таблицы файлов `FILES`/`GGUF_QUANTS`) — семейство `qwen4-35b-a3b` с 9 сборками (Compact/Balanced/Ultra + 6 UD-квантов) появляется в выводе `strata-catalog models`, `strata-list-available`, в подкомандах `id`/`for-id`/`show`/`license`; `GATED` не трогается. Размеры загрузки считаются из закреплённых таблиц размеров/хэшей апстрима (`.strata`-сборки: файл модели + PLE-Q4; GGUF: шард 1 + PLE-шард 2 + MTP + mmproj), RAM/VRAM там, где апстрим вычисляет их функциями `qwen4_fit`, — `?` (как у существующей строки `unsloth-ud-iq4_xs-v31`).
- `strata-download-model qwen4-35b-a3b/<build>` работает через тот же механизм (проверка пары каталожным хелпером, id = `qwen4-35b-a3b-<build>` — апстримовый тег + модель, как у остальных семейств), инсталлятор вызывает `setup.py --family qwen4-35b-a3b --model <build>` в CONTROL-режиме. Аргументы `--family/--model/--data-dir/--yes/--no-start` и `STRATA_CONTROL_INSTALL`/`STRATA_INSTALL_DIR` в 0.2.28 на месте.
- **RDEPEND пополняется `dev-python/zstandard`** (новая зависимость `terminal/requirements.txt` 0.2.28: конвертеры `.strata`-файлов читают zstd-манифест).
- Distfile `strata-0.2.28.tar.gz` кладётся в DISTDIR, `app-ai/strata/Manifest` перегенерируется; `metadata/md5-cache/` — побочный продукт `emerge`, руками не правится.
- `files/README.gentoo`: версия в примере пути лицензий → `strata-0.2.28`; раздел «Models» упоминает семейство Qwen4 и его движок-компонент.
- **Migrаций и BREAKING-изменений нет**: компоновка инстансов, env-файлы и id-нейминг те же; версия движка в `BUILD.json` основного компонента поднимется сама (0.1.70 → 0.1.75.0), форма-компонент добавляется рядом. Примечание: повторная регистрация движка после bump'а — предмет отдельного change `engine-component-integrity-and-reregistration` (штамп регистрации глобальный), здесь не решается.

## Capabilities

### New Capabilities

(нет)

### Modified Capabilities

- `strata-packaging`:
  - «Пакет доступен из оверлея» — версия и исходный тег 0.2.23-r4 → **0.2.28** (текст главного спека до сих пор описывает 0.2.20: bumps 0.2.23/0.2.23-r2…r4 меняли только delta-спеки).
  - Новое требование: компонент движка формы модели (`strata-q4-lite`) собирается и упаковывается локально при `USE=cuda|hip`, самосогласован (манифест, лицензии, библиотеки) и доступен инстансам наравне с основным компонентом; без GPU-флагов его нет.
- `strata-model-management`:
  - «Каталог доступных моделей доступен из командной строки» — каталог дополнительно перечисляет семейства форм (сейчас — Qwen4-35B-A3B: 3 `.strata`-сборки + 6 UD-GGUF-квантов) с размерами из закреплённых таблиц апстрима; фильтр по family работает для `qwen4-35b-a3b`.
  - «Скачивание модели создаёт полное окружение инстанса» — пара `qwen4-35b-a3b/<build>` получает инстанс с id `qwen4-35b-a3b-<build>` и использует компонент формы `strata-q4-lite`.

## Impact

- `app-ai/strata/`: `strata-0.2.28.ebuild` (rename + вторая сборка q4_lite), удаление `strata-0.2.23-r4.ebuild`, `Manifest`; `files/strata-catalog` (поддержка Qwen4); `files/README.gentoo` (версия + Models). `files/` близок к капу pkgcheck (50 КиБ, сейчас ~49.96 КиБ) — рост хелпера требует компенсации (укрупнение/обрезка комментариев) и проверки `du -b app-ai/strata/files`.
- Проверено над тегами v0.2.23/v0.2.28 (drift-аудит, 05.12):
  - `engine/CMakeLists.txt` — версия проекта 0.1.70 → **0.1.75.0**, тестовые цели пополнились; опции `STRATA_BUILD_TESTS/PORTABLE/ENABLE_CUDA/ENABLE_HIP` и цели `strata-gguf`/`strata-dequant`/`strata-plan` на месте; появился `cmake/strata_geometry.cmake` (опция `STRATA_GEOMETRY`, у q4_lite только он добавляет include/definиции и Loop-адаптер, CUDA-ускорения q4_lite только в CUDA-сборке) и `cmake/strata_gpu_engine.cmake` c новыми служебными целями; точные цели q4_lite-сборки (`strata`, `strata-q4-lite`) закрепить в drift-аудите tasks;
  - `tools/packaging/package_engine.py` — прежний CLI (`--src/--backend/--version/--arch/--min-driver/--search/--out/--verify`) на месте; появились `--entrypoint`, `--platform`, `--variant`, `--build-id`, `--min-runtime`, `--notes`, `--tree`, `--include`, `--allow-lib`, `--stamp-vision/--vision-archs/--allow-stale-vision` и `--shape` («отдельный компонент strata-q4-lite, установленный рядом с основным»);
  - `terminal/requirements.txt` — + `zstandard==0.25.0` (единственное изменение; `requirements-monitor.txt` и остальное RDEPEND перепроверить в drift-аудите);
  - `terminal/setup.py` — `--family` принимает и `QWEN4_FAMILIES` (`qwen4-35b-a3b`); свои инсталляторы `install_qwen4[_gguf]`; CONTROL-режим (`STRATA_CONTROL_INSTALL=1`, `STRATA_INSTALL_DIR`), `--no-start` и запись ран-конфига поддержаны для qwen4-путей; `FAMILIES`/`MODELS`/`SUPPORTED_SELECTIONS` — те же 22 пары (0.2.23 == 0.2.28), поэтому вывод хелпера по ним не меняется;
  - `terminal/strata_control/qwen4_family.py` — чисто данные и маленькие хелперы: все нужные хелперу величины — константы, парсимые `ast` (`FAMILY`, `TAG`, `TITLE`, `BY`, `LICENSE_NOTE`, `BUILDS`, `GGUF_BUILDS`, `BUILD_ABOUT`, `FILES` — размеры и SHA-256, `GGUF_QUANTS`/`GGUF_FILES` — размеры шардов; RAM/VRAM апстрим вычисляет функциями `qwen4_fit` — статически не извлекается);
  - `terminal/data/qwen4-sources.json` — `released: true`, публичный Hugging Face-репозиторий (семейство в 0.2.28 в списках всегда; gated-механизм не задействован);
  - движок 0.2.28 (0.1.75.0) ≥ требуемого апстримом минимума `.strata`-сборок (`QWEN4_STRATA_ENGINE_MIN = 0.1.74`) и ≥ 0.1.74.1 (`metal_q5_q8` — неактуально для Linux).
- Не в рамках этого change: вопросы регистрации движка после bump'а (штамп — отдельный change `engine-component-integrity-and-reregistration`), расхождение текста требования «Предстартовая регистрация…» (`strata admin components add engine` vs `strata components add-build`), `AMD-GPU-PRO-EULA` в `metadata.xml`.
- Установленные системы: штатный `emerge --update` переводит на 0.2.28; инстансы продолжают работать на старом движке до перезапуска (см. выше про штамп). Хост разработки (RTX 5080, CUDA 13.5) позволяет проверить реальную сборку с `USE=cuda` и живой инстанс Qwen4.
