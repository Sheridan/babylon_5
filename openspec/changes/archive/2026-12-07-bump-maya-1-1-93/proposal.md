# Proposal

## Why

Upstream выпустил `v1.1.91`–`v1.1.93` (1–3 декабря, недельный цикл): Inkling 2 на AMD ускорен на десятки процентов, GLM-5.3-Flash запущен экспериментально на Intel Arc (Windows и WSL2), исправлены падения и стоп-загрузки (Ling-3.2-air с drafting, Hy4-Flash drafting на Radeon, GLM/Inkling 2 на Windows с NVIDIA, Arc A-серия на нативном Linux, «spinning disk»-предупреждение WSL2), добавлена страница Token usage и десятки новых opt-in-переключателей в `docs/SETTINGS.md`. Оверлей стоит на 1.1.90 — пользователи не получают исправления падений, о которых уже сообщали апстриму.

## What Changes

- Новый эбилд `app-ai/maya-1.1.93` (тег `v1.1.93`), собранный из исходного архива GitHub. Это копия `maya-1.1.90.ebuild` без содержательных правок: версии не захардкожены (`PV` из имени, коммит llama.cpp читается из `third_party/ggml/VERSION.txt` установленного дерева).
- Старый `maya-1.1.90.ebuild` удаляется (в оверлее живёт одна версия пакета).
- Distfiles: `maya-1.1.93.tar.gz` (27 302 785 Б, тег-тарбол GitHub) кладётся в DISTDIR; `llama.cpp-1.1.93.tar.gz` — тот же пин `3cf03257f219afbe7334045ff7c6a06ac68c627d` (`third_party/ggml/VERSION.txt` 1.1.93 не менялся), архив llama.cpp перекачивается под новым именем; `app-ai/maya/Manifest` перегенерируется; `metadata/md5-cache/` — побочный продукт `emerge`.
- Штампы сборки (`MAYA-BUILD.json`) засеиваются заново хелпером эбилда — `source_hash()` установленного `setup.py` 1.1.93 пересчитывается над новым деревом (`ENGINE_SOURCES` = `CMakeLists.txt, cmake, src, include, third_party/ggml` не изменились, но хеши — да, из-за новых файлов).
- `files/`, USE-флаги, `LICENSE`, `RDEPEND`, `PYTHON_COMPAT` НЕ меняются: проверено по дрейфу 1.1.90→1.1.93 (см. Impact).
- Миграций и BREAKING-изменений нет: компоновка инстансов, скрипты и systemd-шаблон те же; движки `maya`/`maya-ds4`/`maya-mm3`/`maya-hy4`/`maya-ling`/`maya-ik2` в CMakeLists названы как прежде.

## Capabilities

### New Capabilities

(нет)

### Modified Capabilities

- `maya-packaging`:
  - «Пакет доступен из оверлея» — версия и исходный тег 1.1.90 → **1.1.93** (основная спека появится при архивации change `add-maya-ebuild`, дельта bump пишется по её тексту).

## Impact

- `app-ai/maya/`: `maya-1.1.93.ebuild` (rename + ничего), удаление `maya-1.1.90.ebuild`, `Manifest`.
- Дрейф-аудит над деревьями 1.1.90/1.1.93 (tarболы тегов, `diff -rq`, 93 различающихся файла — только апстрим-код движков и web UI):
  - `third_party/ggml/VERSION.txt` — **тот же** коммит llama.cpp (`3cf03257…`), `LLAMA_COMMIT` и SRC_URI меняются только версией в имени файла;
  - `tools/maya_quants.py` — **байт-в-байт идентичен**: `files/maya-catalog`, `maya-list-available` и каталог моделей не меняются;
  - `setup.py` — только добавлено определение WSL2 (`wsl_windows_drive()`); `PY_PACKAGES` (numpy, jinja2, …) и `ENGINE_SOURCES` совпадают ⇒ `RDEPEND`, `PYTHON_COMPAT`, pip-штамп venv не меняются;
  - `CMakeLists.txt` — добавлен бэкенд Intel (`MAYA_ENABLE_SYCL`, отдельный `build-sycl`, собственные исходники SYCL-копий GLM-движка); опции, которые передаёт эбилд (`MAYA_BUILD_TESTS`, `MAYA_PORTABLE`, `MAYA_ENABLE_CUDA/HIP`, `MAYA_PREFILL_MMQ`, `MAYA_GGML_DIR`, `CMAKE_CUDA_ARCHITECTURES`), на месте; бэкенды CUDA/HIP не затронуты — сборка эбилда не меняется;
  - `maya.py` — 471 строка дельты: Intel-путь GLM (`INTEL_GLM_*`, `build-sycl`), WSL2-подсказки, страница Token usage (`serve/usage*`), десятки новых opt-in env-переключателей; механика штампов (`MAYA-BUILD.json`, `rename_programs`, `select_build_backend`) и сравнение «engine already compiled» не меняются — засев штампов эбилда (`source_hash(S.ENGINE_SOURCES)`, `S.PY_PACKAGES`) остаётся корректным;
  - `files/maya-catalog` читает `maya_quants.py` ast-парсером — структура QUANTS/`*_IDS` не менялась, ошибок парсинга не будет;
  - калибровка, на которую опирается новый скрипт отдельного change (`maya --config <cfg> --calibrate --no-start`, `--speed-calibration --no-start`, `calibrate_config()` с dispatch по `config_family`), в 1.1.93 на месте.
- Не в рамках этого change: новый скрипт `maya-model-calibrate` — отдельный change `add-maya-model-calibrate` (пользователь просил оформить раздельно).
- Установленные системы: штатный `emerge --update` переводит на 1.1.93; миграций нет, `pkg_postinst`-сообщения прежние.
