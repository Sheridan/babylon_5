# Proposal

## Why

Апстрим выпустил `v0.2.30` (12.12): приложение 0.2.30, Control 0.1.79 и движки Qwen4 0.1.79 для NVIDIA/AMD/Intel (Windows и Linux; Mac 0.2.30 — позже). В оверлее стоит `strata-0.2.29`, и пользователи не получают: файлы `.strata` v3 (QAT, 2026-12-10) для Compact и Balanced, новый маршрут по умолчанию на NVIDIA, когда тир не влезает в карту (главный движок вместо `strata-q4-lite`, prompt processing в 2–2.2 раза быстрее), движок 0.1.79 с исправлением старта на AMD R9700 (`--kv-grow`, hipMemAddressReserve), исправлением обновления после падения/краша (известная проблема 0.2.29), split-движком на двух Arc Pro B70 и ~24 правками TUI/GUI от сообщества.

## What Changes

- Новый эбилд `app-ai/strata/strata-0.2.30` (тег `v0.2.30`), копия `strata-0.2.29`; старый эбилд удаляется (в оверлее одна версия пакета). Версии не захардкожены: `engine_pv` читается из `engine/CMakeLists.txt` → **0.1.79** (был 0.1.77); проверка `strata-q4-lite --version` эбилда остаётся истинной (Q4LITE_VERSION читается из того же файла).
- **Каталог: новая сборка GSQ-RCO-Q2_K_XL появляется в таблицах, но скрывается фильтром.** `GGUF_BUILDS` 9 → 10 (четвёртая сборка ISTA-DASLab, 3.00 bpw K-quant mix), однако её строка объявляет `backends: ("sycl",)` — только Intel Arc; апстрим сам скрывает её на cuda/hip (`gsq_hidden`: «its engine has no kernels for these files' expert types yet»). Движки пакета — только cuda/hip (Intel USE-флага нет), поэтому хелпер `strata-catalog` получает фильтр по полю `backends` строки: сборки, типы экспертов которых движки пакета не берут, не предлагаются (ни в списке, ни в парах). Каталог остаётся на **12 сборках** (тот же перечень, что и в 0.2.29), а `strata-download-model` отклоняет пару Q2_K_XL до скачивания ~37 ГБ. Остальные три GSQ-строки получают `sycl` в `backends` (на предложение не влияют), UD-строки поля `backends` не имеют (предлагаются всегда).
- **Размеры v3 для Compact/Balanced подхватываются сами**: таблица `FILES` теперь пинит v3 (то же локальное имя, новые размер/sha: Compact 15.26 ГБ, Balanced 24.87 ГБ; v2-файлы переехали в `FILES_V2`, на HF новые имена `...-v3.strata` через `REMOTE_NAMES`). Формула хелпера (модель + PLE-Q4 + Vision + MTP) не меняется → 28.1 / 37.7 ГБ (было 24.3 / 35.4); Ultra не менялся (40.9). Прогон старого хелпера над деревом 0.2.30 подтвердил: 13 строк, v3-размеры уже верны, лишняя только Q2_K_XL (37.1) — её и снимает фильтр.
- **Механизм обновления v2 → v3** (карточка «Update available: v3» на странице моделей, команда `strata models update`, `qwen4_update.py`) — рантайм апстрима, поставляет дерево терминала (`doins -r`), эбилд его не трогает; свежая установка сразу получает v3. Живой инстанс хоста — UD-Q4_K_XL (GGUF), карточка v3 к нему не относится.
- **Главный маршрут Qwen4 (Q4S)**: слово возможности `strata_on_main` package_engine.py 0.1.79 сам пишет в манифест компонента формы (q4_lite на cuda/hip) — эбилд `--feature` не передаёт; Q4S-маршрут компилируется в q4_lite-сборку по умолчанию (`STRATA_Q4S=ON`). Выбор маршрута (влезает тир в карту → `strata-q4-lite`, не влезает на NVIDIA → главный движок; обход `STRATA_QWEN4_ON_MAIN`) — решение рантайм-контрола, вне пакета.
- `files/README.gentoo`: пример пути лицензий → `strata-0.2.30`. Раздел «Models» — по-прежнему 12 сборок (перечень не изменился: Q2_K_XL скрыт фильтром).
- **Миграций и BREAKING-изменений нет**: компоновка инстансов, env-файлы и id-нейминг те же; версия движка в `BUILD.json` обоих компонентов поднимется сама (0.1.77 → 0.1.79); `engine-register` выбирает новейший компонент по mtime — от версии не зависит, повторная регистрация штатная.
- **Вне объёма**: Intel Arc/SYCL (у эбилда нет такого USE-флага; Intel-ассеты релиза — отдельные пакеты; Q2_K_XL скрыт фильтром); Mac (0.2.30 для Mac выйдет позже — эбилд пакует дерево тега); `STRATA_QWEN4_ON_MAIN` (рантайм-обход маршрута); карточка обновления v3 (рантайм); Control 0.1.79 и движки из release-ассетов (эбилд собирает дерево тега сам).

## Capabilities

### New Capabilities

(нет)

### Modified Capabilities

- `strata-packaging`:
  - «Пакет доступен из оверлея» — версия и исходный тег 0.2.29 → **0.2.30**.
  - «Компонент движка формы модели собирается локально» — версия движка в сценарии `BUILD.json` 0.1.77 → **0.1.79** (поведение требования не меняется).
- `strata-model-management`:
  - «Каталог доступных моделей доступен из командной строки» — сценарий семейства Qwen4: размер загрузки из таблиц апстрима **0.2.30** (v3-пины Compact/Balanced); новый сценарий — сборка, типы экспертов которой движки пакета не берут (GSQ-RCO-Q2_K_XL, только sycl), в каталоге отсутствует и её пара отклоняется до скачивания.

## Impact

- `app-ai/strata/`: `strata-0.2.30.ebuild` (копия + фильтр `backends` в инлайн-хелпере `strata-catalog`), удаление `strata-0.2.29.ebuild`, `Manifest`; `files/README.gentoo` (путь лицензий). `files/` ~43.7 КиБ при капе pkgcheck 50 КиБ — правка README компактная, хелпер инлайн в эбилде (прецедент 0.2.28/0.2.29).
- Проверено над тегами (drift-аудит верхнего среза, 13.12, деревья v0.2.29/v0.2.30 распакованы и сверены):
  - `engine/CMakeLists.txt` — версия проекта 0.1.77 → **0.1.79**; опции `STRATA_BUILD_TESTS/STRATA_PORTABLE/STRATA_ENABLE_CUDA/STRATA_ENABLE_HIP/STRATA_GEOMETRY` и цели `strata`/`strata-gguf`/`strata-dequant`/`strata-plan` на месте; новые бэкенды `STRATA_ENABLE_SYCL`/`STRATA_HIP_GFX906` взаимоисключающие с cuda/hip (эбилд их не использует); новая опция `STRATA_Q4S` (по умолчанию ON — Q4S-маршрут в q4_lite-сборках CUDA/HIP); новые тестовые цели только при `STRATA_BUILD_TESTS=ON` (эбилд передаёт OFF);
  - `engine/src/q4lite/CMakeLists.txt` — `Q4LITE_CUDA_ARCH/Q4LITE_HIP/Q4LITE_HIP_ARCH/Q4LITE_VENDORED_ZSTD/STRATA_GGUF_MAIN_DISABLED` на месте; `Q4LITE_VERSION` читается из `engine/CMakeLists.txt` → `strata-q4-lite --version` = `strata-q4-lite 0.1.79`, проверка эбилда выполняется;
  - `tools/packaging/package_engine.py` — набор CLI-аргументов идентичен 0.2.29 плюс новый `--feature` (append; эбилд не передаёт); q4_lite-пакет на cuda/hip/sycl автоматически получает `features: ["strata_on_main"]` в манифесте; новая проверка `.dynstr` ⊆ PT_LOAD (#7663) — проверится сборкой; `stage_tuning.py`, `binary_deps.py`, `notices/*.txt` — идентичны (совместимость с `files/library_check.py` сохранена);
  - порог драйвера: `build_cuda_linux.sh` cuda13 `mindriver=580.65` — как в 0.2.29; `driver_floor.py` идентичен → дефолт эбилда `STRATA_NVIDIA_DRIVER:-570.124.06` не правится;
  - `terminal/tools/vision/CMakeLists.txt` — побайтово идентичен (цели `strata-vision[-hip]`, все опции `STRATA_VISION_*`); `terminal/requirements.txt` и `requirements-monitor.txt` — идентичны → RDEPEND не меняется (включая `zstandard`);
  - `terminal/setup.py` — определения `FAMILIES`/`MODELS`/`QWEN4_FAMILIES` идентичны 0.2.29; CONTROL-флаги на месте (`--family/--model/--data-dir/--yes/--no-start`); отличия — логика Intel-маршрутов и импорт `qwen4_update`; `data/qwen4-sources.json` — `released: true`;
  - `terminal/strata_control/models.py` — `SUPPORTED_SELECTIONS` идентичен (22 пары); одна функция (`size_of` → `size_matches` — пины v2/v3);
  - `terminal/strata_control/qwen4_family.py` — 132.4 → 176.4 КБ: `GGUF_BUILDS` 9 → 10 (+`GSQ-RCO-Q2_K_XL`, `backends: ("sycl",)`); `FILES` Compact/Balanced → v3-пины (v2 → `FILES_V2`, `REMOTE_NAMES` → `...-v3.strata` на HF); у остальных трёх GSQ-строк `backends` += sycl; новые константы (главный маршрут: `QWEN4_ON_MAIN_ENV/MAIN_*`, `ENGINE_CAPABILITY_FLAGS`, `PLANNED_MAIN_ENGINE_MIN=0.1.79`; обновление v3: `FILES_V2/TIER_V2_NAME/TIER_V3_NAME/UPDATE_*`; Intel: `STRATA_SYCL_READY/INTEL_TIER_*`); все константы, которые читает хелпер, на месте (`FAMILY/BUILDS/GGUF_BUILDS/MODEL_FILES/PLE_FILES/FILES/VISION_FILE/MTP_FILE/BUILD_ABOUT` — с записью Q2_K_XL — `GGUF_FILES` mmproj/`GGUF_PLE_SHARDS/GGUF_DEFAULT_PLE`); `GGUF_QUANTS` по-прежнему не читается `literal_eval` целиком (`mtp_bytes: 576 * 2 ** 20` вычисляется) — поштучный разбор строк сохраняется, в него добавляется поле `backends`;
  - `terminal/strata_control/qwen4_fit.py` — `GGUF_MTP_DOWNLOAD_BYTES = 1_717_000_000` не изменился; новые `MAIN_*`-константы (fit главного маршрута) — хелпер их не читает;
  - новые модули терминала (`qwen4_update.py`, `tier_update_cmd.py`, `run_shortcuts.py`) поставляются деревом (`doins -r`) — правок эбилда не требуют;
  - пробный прогон хелпера 0.2.29 над деревом 0.2.30 (`STRATA_CODE=<дерево>/terminal models qwen4-35b-a3b`): 13 строк — Compact 28.1, Balanced 37.7, Ultra 40.9; UD 38.9/34.7/31.4/45.8/54.8/64.9; GSQ 36.0/**37.1 (Q2_K_XL — под фильтр)**/38.2/39.3; id-нейминг не изменился.
- Установленные системы: штатный `emerge --update` переводит на 0.2.30; инстансы продолжают работать на старом движке 0.1.77 до рестарта (повторная регистрация новейшего компонента — штатный поток `engine-register`, покрыт спеком). Хост разработки (RTX 5080, sm_120, CUDA 13.5, живой инстанс `strata@qwen4-35b-a3b-ud-q4_k_xl` — GGUF-сборка, карточка v3 к нему не относится; USE хоста `cuda vision monitor`) позволяет проверить реальную сборку `--buildpkgonly` с `USE=cuda`; merge под живым инстансом делает пользователь (практика bump'ов 0.2.28/0.2.29).