# Proposal

## Why

Upstream выпустил `v1.1.93` → `v1.2.39` (47 релизов, 1531 коммитов, декабрь 2026; журнал compare API усечён 250 коммитами — выводы по полноте не делаются). Главное:

- **v1.2.0 — движок `maya-qwen4moe`** (Qwen4-35B-A3B, MoE 35B/A3B): NVIDIA от V100, AMD Radeon (Linux) и CPU; все 23 GGUF-кванта unsloth в пикере; drafter/n-gram/vision-проектор из репозитория Maya. Каталоги `src/qwen4moe`, `tests/qwen4moe`, `tools/qwen4`, `docs/qwen4moe` — под новой **Project Maya Attribution License 1.0** (MIT + условие attribution); остальная Maya — по-прежнему MIT.
- **Движок `maya-nemochonk`** (Mistral 5 Nano / NemoChonk-Nano-95B-A7B-Preview, 95B A7B): каталоги `src/nemochonk`, `tools/nemochonk`, `tests/nemochonk` — той же attribution-лицензией; `tools/nemochonk/download.json` заполнен (Maya-S/M/Lofferятся в пикере).
- **v1.2.39 — мульти-GPU/concurrency-волна** для NemoChonk и Hy4-Flash: `--parallel N`, 4-bit latent KV (`--kv nvfp4|rq4`), DFly2 streamed-KV drafting, per-GPU `--reserve-gb` во всех движках, ускорение холодного старта до 2.39x, общие prefix-KV между диалогами; новые opt-in-переключатели `MAYA_NC_*`/`HY4_*` — **runtime-env, не опции сборки** (на USE/DEPEND эбилда не влияют).
- Новые сетапы `deepseek-1214-*` в QUANTS (проходят в каталог оверлея автоматически).
- Бэкенды: SYCL (`MAYA_ENABLE_SYCL`, default OFF) существует ещё с 1.1.93 и намеренно не паковался; Metal — Apple-only; новый `cpu`-бэкенд (`build-cpu`) — для CPU-only сборок qwen4moe (`MAYA_QWEN4MOE_ONLY`). Ни один не меняет компоновку эбилда.

Оверлей стоит на 1.1.93 — пользователи не получают новые движки и исправления.

## What Changes

- Новый эбилд `app-ai/maya-1.2.39.ebuild` (тег `v1.2.39`) — копия `maya-1.1.93.ebuild` с:
  - новыми движками `maya-qwen4moe` и `maya-nemochonk` в списке сборки — **под гейтом `cuda || hip`** (апстрим конфигурирует их дефолтно и без GPU-флагов, есть CPU-ветка; гейт сохраняет инвариант «движки только при GPU-флаге» — см. design.md, решение 2);
  - `LICENSES.md` (апстримский индекс лицензий) в documentation;
- **`LLAMA_COMMIT` не меняется**: `third_party/ggml/VERSION.txt` и `setup.py` 1.2.39 пинят тот же коммит `3cf03257f219afbe7334045ff7c6a06ac68c627d`, что и 1.1.93 (подтверждённый оператором пункт «обновить пин, если изменился» — не сработал; эбилд сверяет пин в обеих копиях при каждой сборке в `src_prepare`); distfile llama.cpp перекачивается под новым именем `llama.cpp-1.2.39.tar.gz` (байт-тот же коммит);
- Старый `maya-1.1.93.ebuild` **остаётся** (правило оверлея: одна предыдущая версия, откат `emerge =app-ai/maya-1.1.93` возможен);
- `files/README.gentoo` — согласованность документации: список движков, раздел лицензий (attribution-лицензия каталогов qwen4moe/nemochonk, индекс LICENSES.md, тексты Attribution Notice), пометка про floors архитектур новых движков;
- `metadata.xml` — список моделей в longdescription (добавлены Mistral 5 Nano, Qwen4-35B-A3B);
- `LICENSE`, `IUSE`, `REQUIRED_USE`, `DEPEND`, `RDEPEND`, `PYTHON_COMPAT`, `SLOT`, `KEYWORDS` **не меняются**: `PY_PACKAGES` setup.py идентичен 1.1.93 (numpy, jinja2, regex, pyyaml, tqdm, requests, cmake, ninja, pillow, psutil, jsonschema>=4.18,<5 — все в RDEPEND или покрыты eclass сборки); CMake-зависимости новых движков (CUDAToolkit, hip, Threads, Python3, Git QUIET) покрыты существующими DEPEND; корневой `LICENSE` — по-прежнему MIT (attribution-лицензия базирована на MIT, формальный LicenseRef-декларационный путь — follow-up, см. design.md, решение 3).

## Capabilities

### New Capabilities

(нет)

### Modified Capabilities

- `maya-packaging`:
  - «Пакет доступен из оверлея» — версия и исходный тег 1.1.93 → **1.2.39**;
  - «Сборка движков выбирается GPU USE-флагами» — в список движков добавлены `maya-qwen4moe` и `maya-nemochonk` (те же правила: только при `cuda` или `hip`).

## Impact

- `app-ai/maya/`: `maya-1.2.39.ebuild` (новый), `Manifest` (новые DIST/EBUILD-записи), `files/README.gentoo`, `metadata.xml`.
- Дрейф-аудит 1.1.93 → 1.2.39 (тарболы тегов, diff деревьев):
  - **Layout**: корень распаковки тот же (`project-maya-1.2.39/`), все пути эбилда на месте (`third_party/ggml/VERSION.txt`, `setup.py`, `tools/vision/{glm5next,inkling2v}_patch.py`, `LICENSE`, `LICENSE.*`, `VERSION` → `1.2.39`, `README.md`); `tools/vision/CMakeLists.txt` и оба patch-скрипта **байт-идентичны** 1.1.93 — vision-поток не меняется (новые башни qwen2vl/qwen3vl компилируются из mtmd самого llama.cpp, дефолт `MAYA_VISION_TOWERS`);
  - **CMake**: все опции, передаваемые эбилдом, на месте (`MAYA_BUILD_TESTS`, `MAYA_PORTABLE`, `MAYA_ENABLE_CUDA/HIP`, `MAYA_PREFILL_MMQ`, `MAYA_GGML_DIR`, `CMAKE_CUDA_ARCHITECTURES`, `CMAKE_CUDA_HOST_COMPILER`, `CMAKE_HIP_*`); новые цели `maya-qwen4moe`/`maya-nemochonk` конфигурируются дефолтно (`MAYA_QWEN4MOE`/`MAYA_NEMOCHONK=ON`, include unconditional) — поэтому в эбилде гейт; floors архитектур: qwen4moe/nemochonk — sm_70+ (на Pascal-only машинах sm_60), механика пересечения wanted×configured это обрабатывает;
  - **Механика штампов**: `ENGINE_SOURCES` и `PY_PACKAGES` setup.py идентичны 1.1.93; сравнения `build_step`/`vision_step` (cuda: `src`/`archs`/`targets`/`nvcc`/`host_compiler`; hip: `backend`/`rocm`/`archs`/`targets`) полностью покрыты полями seed-хелпера эбилда — посев остаётся корректным; `rename_programs` и `exe_for_target` совместимы (добавлены лишь две ветки новых движков);
  - **Лицензии**: новые файлы `LICENSES.md` (индекс), `LICENSE.qwen4` (Apache-2.0 модели Qwen4-35B-A3B), per-каталожные `LICENSE` движков (attribution); ставятся вместе с деревом как есть; `LICENSES.md` добавлен в `dodoc`;
  - **Каталог оверлея**: `files/maya-catalog` (AST-парсер) проверен на дереве 1.2.39 — все setup-id 1.1.93 сохранены, строки `nemochonk-maya-{s,m,l}` появляются автоматически (они в QUANTS, download.json заполнен); **кванты qwen4 в QUANTS не лежат** (отдельная апстрим-таблица) — в каталог оверлея не попадают (follow-up отдельным change, по образцу `add-maya-model-calibrate`); CLI калибровки (`--calibrate`/`--speed-calibration`/`calibrate_config`) на месте;
  - **HIP-нюанс** (best-effort, как и раньше): в полной HIP-сборке ядра qwen4moe берут свой расширенный список архитектур (`Q4_HIP_ARCHITECTURES` default, фильтруется компилятором), а не `MAYA_HIP_ARCHS` эбилда; nemochonk наследует `CMAKE_HIP_ARCHITECTURES` эбилда. На корректность не влияет, хост — CUDA.
- Не в рамках этого change (follow-up'ы в отчёте): паковка SYCL-бэкенда; CPU-only сборки qwen4moe; кванты qwen4 в `maya-catalog`; формальная LicenseRef-декларация в `licenses/` оверлея (решение мейнтейнера).
- Установленные системы: штатный `emerge --update` переводит на 1.2.39; миграций нет, `pkg_postinst`-сообщения прежние; предыдущая версия 1.1.93 остаётся в оверлее для отката.