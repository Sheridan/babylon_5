# Proposal

## Why

Апстрим dunkman/Basalt-Ampere выпустил `v0.12.0-ampere.4` (стабильный,
31.12.2026): синхронизация с `Basalt-Ada v0.12.0-ada.3` (`f0a841c90`) плюс
11 community-PR — `--no-ui`, Qwen4 L2 read-ahead и register-held GDN ниже
sm_90, Mistral 5 4-bit KV-кэши (`k8v4`/`nvfp4`) и dual-GPU MXFP4
peer-prompts, EXL3 sm_86 row-kernel фикс, Muse Glimmer `zha` на Ampere,
фиксы `/v1/responses`; проверено end-to-end на RTX 3090 (sm_86). Оверлей
стоит на 0.12.0_p3 (тег `v0.12.0-ampere.3`), спек запинен на неё же. Bump
0.12.0_p3 → 0.12.0_p4 подтверждён оператором на чекпоинте (01.01.2027);
тяжёлая CUDA-сборка разрешена явно.

## Что изменилось на апстриме (диапазон v0.12.0-ampere.3...v0.12.0-ampere.4)

Источники: release notes `v0.12.0-ampere.4` (`gh release view`) и полное
сравнение деревьев тегов (`/git/trees` обоих тегов: +26 / −2 файла,
журнал не усечён).

- **Синхронизация с Basalt-Ada `v0.12.0-ada.3`** + 11 community-PR:
  `--no-ui` (рантайм-флаг CLI serve, не опция сборки), Qwen4 decode/prefill
  ниже sm_90 (register-held GDN commit, L2 read-ahead — новый
  `src/models/qwen4exp/kernels/l2_read.cu`), DeepSeek V4.1 prompts/attention
  (trailing-chunk folding, MXFP8 attention pieces), фиксы флагов/LoRA/
  GLM-5-Next/stability — всё в C++-исходниках, компилируется текущим cmake.
- **Mistral 5**: 4-bit KV-кэши `--kv k8v4`/`nvfp4` (experimental,
  рантайм-флаги; `src/models/mistral5/{kernels/kv_reference.hpp,
  prompt_slices.cpp}`, `common/kv4_scale_ref.hpp`), dual-GPU MXFP4
  peer-prompts (#228 — рантайм; peer USE-флаги спек-ом не вводятся),
  routed-vs-pass sizing фикс (#238), GGUF-доки (#227).
- **Ampere-ядра и API**: EXL3 sm_86 row-kernel фикс (#236), Muse Glimmer
  `--kv zha` host-page backing (#241), документ/file parts фикс
  `/v1/responses` (#216), новые заголовки `include/basalt/kernels/e2m1.cuh`,
  `include/basalt/models/gemma4/vram_room.hpp`; удалены
  `src/models/qwen4exp/cli/refusal.{cpp,hpp}` (cmake апстрима синхронен,
  пути эбилда на них не ссылаются).
- **Дашборд Community Benchmarks** — web-only контент внутри `docs/`
  (`docs/ampere-community/`, `docs/bench/fonts/`, `docs/index.html`,
  `docs/img/basalt-ada-console.gif`, `docs/precision/mistral5-kv4.md`).
  **Влияет на план (проверено)**: `SKIP_DIRS` `tools/package_release.py`
  не менялся (`__pycache__, tests, img, community, assets`) — новые
  каталоги входят в релизный архив апстрима, эбилд ставит их в составе
  `docs/` (фильтрация top-level `img/community/assets` не меняется);
  согласуется с требованием «layout релиза», `files/` не меняются.
- **Breaking-изменений layout/артефактов НЕ найдено** (сверено по тарболу
  `v0.12.0-ampere.4`, sha256
  `b457730435f0edec2db6e934be34636e9bbc88377257a924c4c085ad43392840`,
  19 567 842 Б):
  - корень распаковки `Basalt-Ampere-0.12.0-ampere.4` = `S` эбилда
    (`MY_FORK_PV="${PV/_p/-ampere.}"`: 0.12.0_p4 → тег `v0.12.0-ampere.4`);
  - все пути src_install на месте: `serve/` (с `tests/` — удаляется;
    новый `serve/tests/test_no_ui.py` удаляется вместе ними), `data/`
    (`min-driver.txt` — без изменений; profiles, draft-vocab, bench,
    `flags.toml`), `docs/` (`models/models.json` — без изменений: 15
    записей, `packs` у 14 из 15, GLM-5.3-Flash без поля; web-only
    `img/community/assets` на месте), `tools/{tokenizer,model_file}.py`,
    `tools/migrations/config_v1_to_v2.py`, `pyproject.toml`, `uv.lock`,
    `LICENSE`, `THIRD_PARTY_LICENSES`, `README.md`;
  - `pyproject.toml`, `uv.lock`, `cmake/models.cmake`, `data/min-driver.txt`,
    `docs/models/models.json`, `tools/package_release.py` — **без diff
    между тегами** (посимвольное сравнение raw-контента): python-зависимости
    (те же 9 пакетов), `IUSE`/`BASALT_MODELS_ALL` (те же 11 архитектур),
    каталог моделей и `SKIP_DIRS` не менялись;
  - цели бинарников не менялись (`EXECUTABLES` `package_release.py`:
    `basalt`, `basalt-bench`, `basalt-device`, `basalt-vision`);
  - cmake-опции эбилда не менялись (`BASALT_PYTHON_ENV`, `BASALT_BIN_DIR`,
    `BASALT_MODELS`, `CMAKE_CUDA_ARCHITECTURES`, `BASALT_CUDA_RUNPATH`);
  - **релизные архивы**: sm_86 + sm_80 + windows (sm_80-архив был уже в
    ampere.3) + SLSA provenance — CI-артефакты; пакет оверлея по-прежнему
    строит единственный sm_86 target из исходников (design D4; прецедент
    `5823ba3`: «sm_80-архивы — вне scope пакета»).

## Зависимости (сверка с RDEPEND/DEPEND ebuild)

Новых и удалённых зависимостей нет: 9 python-пакетов сервера — `::gentoo`
(тот же набор; `pyproject.toml`/`uv.lock` без diff),
`>=dev-util/nvidia-cuda-toolkit-13` — `::gentoo`, `acct-user/basalt`/
`acct-group/basalt` — оверлей (переиспользуются с app-ai/basalt),
`media-video/ffmpeg` — `::gentoo` (USE `ffmpeg`). Гипотеза USE-флагов:
новых опций сборки, требующих флага, нет (`--no-ui`, `--kv k8v4/nvfp4/zha` —
рантайм-флаги CLI; dual-GPU peer — рантайм, peer-флаги спек-ом запрещены).

## Что меняется в оверлее

- **`app-ai/basalt-ampere/basalt-ampere-0.12.0_p4.ebuild`** — копия
  `basalt-ampere-0.12.0_p3.ebuild` без правок содержимого (PV/SRC_URI/S
  производны от `MY_FORK_PV`; прецеденты: bump'и `5823ba3`, `5098cc7` —
  побайтовые копии, EBUILD-хеши Manifest совпадали).
- **`app-ai/basalt-ampere/basalt-ampere-0.11.0_p4.ebuild` — удаляется**:
  правило оверлея «ровно одна предыдущая версия» — рядом с 0.12.0_p4
  остаётся только 0.12.0_p3 (откат `emerge =app-ai/basalt-ampere-0.12.0_p3`).
  Прецедент: на bump'е 0.12.0_p3 удалён 0.10.0_p2.
- **`files/` НЕ меняются**: `models.json`/`min-driver.txt`/
  `package_release.py` без diff → drift'а таблицы ARCH `basalt-catalog`
  нет; `README.gentoo` остаётся точным (база форка 0.12.0, каталог 14 из
  15, формулировка про sm_80-архивы уже обобщена на bump'е 0.12.0_p3).
- **`profiles/package.use`, `metadata.xml`, `profiles/use.local.desc` НЕ
  меняются**: `cmake/models.cmake` без diff → IUSE/дефолты не меняются.
- **Manifest** — fetch DISTDIR под sudo + digest: +DIST/EBUILD `0.12.0_p4`,
  записи `0.11.0_p4` исчезают (ebuild удалён); AUX/MISC-записи не меняются
  (files/ не тронут).
- **Спек-дельта `basalt-ampere-packaging`**: требование «Пакет доступен из
  оверлея» → версии 0.12.0_p4 / тег `v0.12.0-ampere.4`. Остальные
  требования не версионно-закреплены и остаются точными (каталог 15
  записей / packs 14 из 15, layout релиза, sm_86, python-набор).
- Корневой `README.md` — без версионных упоминаний пакета, не меняется.
- design.md намеренно пропущен: рутинный bump, кросс-катинговых изменений,
  новых зависимостей и миграционных развилок нет.

## Capabilities

- `basalt-ampere-packaging`: MODIFIED — «Пакет доступен из оверлея»
  (версия/тег).

Вне scope: sm_80-сборка пакета (design D4), peer-флаги (запрещены спек-ом),
правка `files/` (дрейфа нет), корневой README (без версии).