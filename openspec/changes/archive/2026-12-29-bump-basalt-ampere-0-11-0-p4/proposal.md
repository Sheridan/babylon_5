# Proposal

## Why

Апстрим dunkman/Basalt-Ampere выпустил линейку 0.11.0 — четыре релиза
(`v0.11.0-ampere.1`…`v0.11.0-ampere.4`, 24–27.12.2026): крупная синхронизация
с upstream Basalt v0.11.0 (через Basalt-Ada `v0.11.0-ada.1` → `v0.11.0-ada.4`)
плюс оптимизации Ampere-ядер (sm_86/sm_80). Оверлей стоит на 0.10.0_p2
(тег `v0.10.0-ampere.2`), спек запинен на неё же. Bump 0.10.0_p2 → 0.11.0_p4
подтверждён оператором в отчёте проверки обновлений (28.12.2026); тяжёлая
CUDA-сборка (11 моделей, sm_86) разрешена явно.

## Что изменилось на апстриме (диапазон v0.10.0-ampere.2...v0.11.0-ampere.4)

Источники: release notes четырёх релизов (`gh release view`) и compare-журнал
(1005 коммитов — **журнал усечён**, limit API 250; полноту не гарантируем).

- **Синхронизация с upstream Basalt v0.11.0** (Baseline: Basalt-Ada
  `v0.11.0-ada.1`, затем `v0.11.0-ada.4` — 167 upstream-коммитов): 2-карточный
  tensor parallelism (`--gpu 0,1 --gpu-mode tensor`), streamed INT8 KV
  (`--kv-disk`), `--spec 32`, двухступенчатый output head Mistral 5,
  QSA prompt union, LPTune-адаптеры, NVFP4 KV cache и пр. — **runtime/CLI-фичи,
  на эбилд не влияют**.
- **Ampere-оптимизации ядер** (packaging-нейтральны): per-row symmetric int8
  `m16n8k32` NVFP4 MoE/dense prefill (2.6× на Muse Glimmer 1.5 NVFP4,
  `v0.11.0-ampere.4`), column-major MXFP4 `W_down` (2.27× decode Mistral 5
  Nano, `+64%` 16K prefill), dedicated scaled-FP16 dense MXFP8 kernel
  (~39% prefill Mistral 5, `v0.11.0-ampere.1`) и десятки фиксов sm_86.
- **Релизные архивы**: с `v0.11.0-ampere.4` наряду со sm_86 поставляется
  отдельный sm_80-архив (A100/A30) + SLSA build provenance. Пакет оверлея
  по-прежнему строит единственный sm_86 target (design D4, требование спеки
  «CUDA-архитектура фиксирована sm_86») — противоречия нет; README.gentoo
  поправляется (см. ниже).
- **Breaking-изменений layout/артефактов НЕ найдено** (сверено по тарболу
  `v0.11.0-ampere.4`, sha256 `4eec62e2…`, 19 264 678 Б):
  - корень распаковки `Basalt-Ampere-0.11.0-ampere.4` = `S` эбилда
    (`MY_FORK_PV="${PV/_p/-ampere.}"`: 0.11.0_p4 → тег `v0.11.0-ampere.4`);
  - все пути src_install на месте: `serve/`, `data/`, `docs/`,
    `tools/{tokenizer,model_file}.py`, `tools/migrations/config_v1_to_v2.py`,
    `pyproject.toml`, `uv.lock`, `LICENSE`, `THIRD_PARTY_LICENSES`, `README.md`,
    `data/min-driver.txt` (580 — не менялся);
  - цели бинарников на месте: `basalt`, `basalt-bench`
    (`cmake/programs.cmake`), `basalt-device` (`cmake/core_libs.cmake`),
    `basalt-vision` (sidecar);
  - cmake-опции эбилда не менялись: `BASALT_PYTHON_ENV` (дефолт ON — пакет
    передаёт OFF), `BASALT_BIN_DIR` (`cmake/platform.cmake`), `BASALT_MODELS`,
    `CMAKE_CUDA_ARCHITECTURES` (`cmake/target_arch.cmake`: принимает
    80/86/89/120/121, дефолт 120 на x86-64 — передача 86 по-прежнему явная),
    `BASALT_CUDA_RUNPATH` (дефолт ON — не трогаем); `PEER_ADA`/`PEER_AMPERE`
    существуют, дефолт OFF — спек запрещает peer-флаги, не вводим;
  - `SKIP_DIRS` `tools/package_release.py` не менялся
    (`__pycache__, tests, img, community, assets`) — фильтрация установки
    актуальна;
  - каталог `docs/models/models.json`: тот же формат (dict `models`), те же
    **14 записей** с теми же id (таблица ARCH хелпера `basalt-catalog`
    совпадает); НОВОЕ: у 13 из 14 записей появилось поле `packs`
    (в 0.10.0 не было ни одной) — `basalt-catalog` и
    `basalt-ampere-download-model` уже читают `packs` первым делом и падают в
    fallback hub-API (GLM-5.3-Flash) — правок скриптов не требуется;
  - `BASALT_BUILTIN_MODELS` (`cmake/models.cmake`) не менялся — те же 11
    архитектур в том же порядке → `IUSE`/`BASALT_MODELS_ALL`/
    `profiles/package.use`/`use.local.desc`/`metadata.xml` не меняются;
  - зависимости Python (`pyproject.toml`): те же 9 пакетов
    (numpy, jinja2, markupsafe, regex, pyyaml, tqdm, pillow, pypdf, psutil),
    `requires-python >=3.12,<3.15` → `PYTHON_COMPAT python3_{13..14}` в силе;
  - минимумы тулкита/компилятора: CUDA ≥ 13 (`cmake/requirements.cmake`
    читает `CUDA_VERSION` release.yml, проверка `VERSION_LESS 13`),
    GCC ≥ 13 → `DEPEND >=dev-util/nvidia-cuda-toolkit-13` и floor gcc-13
    в src_configure в силе;
  - `.venv/bin/python`-логика (`src/platform/system.cpp:280`), pypdf
    (`serve/api/documents.py`), dlopen cuBLAS (`src/platform/cublas_library.cpp`)
    — на месте; ggml вендорен (`include/basalt/ggml`), сборка офлайн.

## Зависимости (сверка с RDEPEND/DEPEND ebuild)

Новых и удалённых зависимостей нет: 9 python-пакетов сервера — `::gentoo`
(те же), `>=dev-util/nvidia-cuda-toolkit-13` — `::gentoo`,
`acct-user/basalt`/`acct-group/basalt` — оверлей (переиспользуются с
app-ai/basalt), `media-video/ffmpeg` — `::gentoo` (USE `ffmpeg`).
Гипотеза USE-флагов: новых опций сборки, требующих флага, нет
(`PEER_*` — запрещены спек-ом; runtime-фичи TP=2/--lora/--kv-disk — не
build-опции).

## Что меняется в оверлее

- **`app-ai/basalt-ampere/basalt-ampere-0.11.0_p4.ebuild`** — копия
  `basalt-ampere-0.10.0_p2.ebuild` без правок содержимого (PV/SRC_URI/S
  производны от `MY_FORK_PV`); старый ebuild остаётся (правило оверлея —
  ровно одна предыдущая версия, откат `emerge =app-ai/basalt-ampere-0.10.0_p2`).
- **`app-ai/basalt-ampere/files/README.gentoo`** — три устаревших утверждения
  (инвариант «Документация согласована с комплектом и обновлением»):
  1. «fork (upstream base 0.10.0) … app-ai/basalt (0.11.0)» — база форка
     теперь 0.11.0 (та же, что у app-ai/basalt); формулировка про
     несравненные форматы остаётся, версионные скобки убираются;
  2. «каталог форка … не несёт опубликованных имён pack'ов; … перечисляет
     .basalt-файлы репозитория через hub API» — каталог 0.11.0 несёт `packs`
     у 13 из 14; инструмент читает их первыми, hub-API — fallback
     (записи без `packs`, например GLM-5.3-Flash);
  3. «релизы форка компилируют единственный sm_86 target» — с ampere.4
     релизы несут и sm_80-архив; пакет по-прежнему строит единственный
     sm_86 target (design D4), формулировка уточняется.
- **Manifest** — новый distfile `basalt-ampere-0.11.0_p4.tar.gz`
  (sha256 `4eec62e223884aaf678653f7696d57b2ca8ffaeb2605df383b98fe6ea14f2ee8`,
  19 264 678 Б) + EBUILD-запись; fetch в DISTDIR под sudo.
- **Спек-дельта** `basalt-ampere-packaging`: требование «Пакет доступен из
  оверлея» → версии 0.11.0_p4 / тег `v0.11.0-ampere.4`; сценарий «Имена
  pack'ов вне каталога» — обобщение «(база 0.10.0) не несёт поля `packs`» →
  «запись каталога не несёт поля `packs`» (поведение fallback'а не менялось).
- design.md намеренно пропущен: рутинный bump, кросс-катинговых изменений,
  новых зависимостей и миграций нет (практика bump'ов 0.2.28–0.2.41).

## Capabilities

- `basalt-ampere-packaging`: MODIFIED — «Пакет доступен из оверлея»
  (версия/тег), «Управление моделями по образцу app-ai/basalt» (сценарий
  fallback'а pack'ов — без версионной привязки).

Вне scope: sm_80-сборка пакета (design D4), peer-флаги (запрещены спек-ом),
правка flat-скриптов `files/` (версионно-независимы, fallback-комментарии
остаются как историческое обоснование).