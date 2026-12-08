# Proposal

## Why

Апстрим выпустил `v0.2.29` (08.12): приложение и Terminal 0.2.29, Control 0.1.77, движки Qwen4 0.1.77 для NVIDIA. В оверлее стоит `strata-0.2.28`, и пользователи не получают: новый MTP-слой черновиков от Qwen (обновлён 2026-12-07, +6…13% decode при идентичных ответах), opt-in DFlash2, три сборки GSQ-RCO от ISTA-DASLab (IQ2_S/IQ3_XXS/IQ3_S — в 0.1.76 были только в терминале, теперь и в списке приложений), чтение pictures на Compact/Balanced/Ultra на NVIDIA и ряд исправлений (#7622, #7418, #7905, #8261, #7804 и др.).

## What Changes

- Новый эбилд `app-ai/strata/strata-0.2.29` (тег `v0.2.29`), собранный из исходного архива GitHub; старый `strata-0.2.28.ebuild` удаляется (в оверлее одна версия пакета). Без изменений там, где drift-аудит не покажет расхождений: версии не захардкожены (`SRC_URI`, `S`, `engine_pv` читается из `engine/CMakeLists.txt` → 0.1.77, был 0.1.75.0).
- **Каталог: три сборки GSQ-RCO появляются сами** — `qwen4_family.GGUF_BUILDS` в 0.2.29 насчитывает 9 записей (шесть UD-квантов + `GSQ-RCO-IQ2_S`, `GSQ-RCO-IQ3_XXS`, `GSQ-RCO-IQ3_S`), а пары хелпера идут по `BUILDS + GGUF_BUILDS` → 12 пар qwen4, id вида `qwen4-35b-a3b-gsq-rco-iq2_s`.
- **Но формула размера загрузки в хелпере устарела для 0.2.29 и переприсчитывается** (drift-аудит проследил фактический набор загрузок setup.py 0.2.29): (1) формула `.strata`-сборок (модель + PLE-Q4) не учитывает два файла, которые свежая установка качает всегда — `Vision.strata` (0.89 ГБ, «always downloaded with the model») и новый `MTP.strata` (0.375 ГБ, черновик Qwen от 2026-12-07; единственное отличие записи в таблице `FILES` между тегами); (2) плоская константа `GGUF_MTP_TENSORS_GB = 5.0` не соответствует схеме черновика 0.2.29: UD-сборки при свежей установке вычитывают 1.717 ГБ BF16-тензоров (`qwen4_fit.GGUF_MTP_DOWNLOAD_BYTES`, замерено «1.72 GB»; плоские 5.0 ошибочны были и в 0.2.28 — константа та же), рантайм черновика строится локально; (3) у GSQ-RCO `mtp_in_file: True` — черновик это blk.40 шарда 1, пакуется локально, загрузки MTP нет; PLE-шард Q8_0 (21.8 ГБ) и mmproj — файлы Unsloth, а `ple_extra` BF16 (40.96 ГБ) «Strata never downloads it». Старая формула дала бы для IQ2_S ~41 ГБ вместо фактических ~36 ГБ (shard1 13.4 + Q8_0-шард 21.8 + mmproj 0.9; «13.4 ГБ» в релизе — только размер shard 1, а не сумма загрузок). Формулы хелпера правятся по аудиту (нечестно не посчитать — `?`, прецедент RAM/VRAM); попутно вскрылся дрейф разбора: таблица `GGUF_QUANTS` с 0.2.29 не читается `literal_eval` целиком (GSQ-строка вычисляет `mtp_bytes` как `576 * 2 ** 20`) — хелпер берёт поля строк поштучно.
- `files/README.gentoo`: версия в примере пути лицензий → `strata-0.2.29`; раздел «Models» — 12 сборок qwen4 (упоминание GSQ-RCO).
- **Migrаций и BREAKING-изменений нет**: компоновка инстансов, env-файлы и id-нейминг те же; версия движка в `BUILD.json` обоих компонентов поднимется сама (0.1.75.0 → 0.1.77); `engine-register` выбирает новейший компонент по mtime — от версии не зависит, повторная регистрация штатная.
- **Вне объёма**: движок Intel Arc 0.1.78 / Control 0.1.78 (ассеты релиза из отдельных коммитов `d097421`/`3c18849` и др.; у эбилда нет Intel USE-флага, он пакует дерево тега — движок 0.1.77); DFlash2 как runtime-опция (драфтер `RadixArk/Qwen4-35B-A3B-Dflash2`, 0.8 ГБ, скачивается при первом использовании — не пара каталога, хелпер его не касается); pictures на AMD («stay off, as in 0.2.28» — сторона движка); источник загрузки ModelScope (`STRATA_SOURCE` руками — прецедент решения 7 bump'а 0.2.28).

## Capabilities

### New Capabilities

(нет)

### Modified Capabilities

- `strata-packaging`:
  - «Пакет доступен из оверлея» — версия и исходный тег 0.2.28 → **0.2.29**.
  - «Компонент движка формы модели собирается локально» — версия движка в сценарии `BUILD.json` 0.1.75.0 → **0.1.77** (поведение требования не меняется).
- `strata-model-management`:
  - «Каталог доступных моделей доступен из командной строки» — сценарий семейства Qwen4: 9 сборок → **12** (три GSQ-RCO GGUF ISTA-DASLab добавлены к UD-квантам), размеры загрузок — из таблиц 0.2.29.

## Impact

- `app-ai/strata/`: `strata-0.2.29.ebuild` (копия + правка каталожного хелпера), удаление `strata-0.2.28.ebuild`, `Manifest`; `files/README.gentoo`. `files/` ~43.6 КиБ при капе pkgcheck 50 КиБ — правка README компактная.
- Проверено над тегами (drift-аудит верхнего среза, 08.12, raw-файлы v0.2.29 vs v0.2.28):
  - `engine/CMakeLists.txt` — версия проекта 0.1.75.0 → **0.1.77**; опции `STRATA_BUILD_TESTS/PORTABLE/ENABLE_CUDA/ENABLE_HIP/GEOMETRY` и цели `strata-gguf`/`strata-dequant`/`strata-plan` на месте;
  - `tools/packaging/package_engine.py` — набор CLI-аргументов идентичен 0.2.28 (`--shape`, `--include`, `--verify`, `--no-picture-reader`, …); `stage_tuning.py` (`--stage/--archs/--rocm`) на месте;
  - `engine/src/q4lite/CMakeLists.txt` — `Q4LITE_CUDA_ARCH/Q4LITE_HIP/Q4LITE_HIP_ARCH/Q4LITE_VENDORED_ZSTD/STRATA_GGUF_MAIN_DISABLED` на месте;
  - `terminal/tools/vision/CMakeLists.txt` — побайтово идентичен 0.2.28 (цели `strata-vision[-hip]`, все опции `STRATA_VISION_*`);
  - `terminal/requirements.txt` и `requirements-monitor.txt` — идентичны → RDEPEND не меняется (включая `zstandard`);
  - `terminal/setup.py` — определения `FAMILIES`/`MODELS`/`QWEN4_FAMILIES` побайтово идентичны 0.2.28; `data/qwen4-sources.json` — `released: true`;
  - `terminal/strata_control/models.py` — `SUPPORTED_SELECTIONS` идентичен (22 пары);
  - `terminal/strata_control/qwen4_family.py` — 92.8 → 132.4 КБ: `GGUF_BUILDS` 6 → 9 (добавлены три GSQ-RCO), новые константы (`GSQ_BUILDS`, `GGUF_MTP_RT_FILE`, `GGUF_MTP_FILE_TOOL`, `GGUF_PLE_EXTRA`, `ENGINE_FEATURE_MIN`/`APP_FEATURE_MIN`, `STRATA_DFLASH2_FLAGS`, `STRATA_VISION_FLAGS` и др.); все константы, которые читает хелпер (`MODEL_FILES`, `PLE_FILES`, `FILES`, `BUILD_ABOUT`, `GGUF_FILES`, `GGUF_PLE_SHARDS`, `GGUF_DEFAULT_PLE`), на месте; `GGUF_QUANTS` на месте, но целиком `literal_eval`-ом больше не читается (GSQ-строка вычисляет `mtp_bytes: 576 * 2 ** 20`) — хелпер берёт его поля поштучно; `BUILD_ABOUT` имеет записи GSQ; из записей таблицы `FILES` между тегами отличается только запись MTP-файла (новый черновик Qwen).
- Установленные системы: штатный `emerge --update` переводит на 0.2.29; инстансы продолжают работать на старом движке 0.1.75.0 до рестарта (повторная регистрация новейшего компонента — штатный поток `engine-register`, покрыт спеком). Хост разработки (RTX 5080, sm_120, CUDA 13.5) позволяет проверить реальную сборку с `USE=cuda` и живой инстанс Qwen4; live-проверка GSQ-RCO (~36 ГБ: shard1 13.4 + Q8_0-шард 21.8 + mmproj 0.9) — только с согласия пользователя.