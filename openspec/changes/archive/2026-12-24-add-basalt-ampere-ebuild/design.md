# Design — add-basalt-ampere-ebuild

Факты разведки (апстрим `dunkman/Basalt-Ampere`, тег `v0.10.0-ampere.2`, проверка 24.12.2026):

- Цепочка форков: `jesdga95/basalt` (Blackwell; упакован как `app-ai/basalt` 0.11.0) →
  `KurrynDev13/Basalt-Ada` → `dunkman/Basalt-Ampere` (дефолтная ветка `ampere-sm86`,
  «standalone NVIDIA Ampere (sm_86 / sm_80) fork», README: «rebases on upstream v0.10.0 and
  later»). Последний стабильный релиз — `v0.10.0-ampere.2` (2026-12-23, не prerelease);
  `project(basalt VERSION 0.10.0)` в CMakeLists форка.
- Релизная сборка форка (`.github/workflows/release.yml`): CUDA 13.0.2,
  `cmake -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF -DBASALT_MODELS=all
  -DBASALT_PYTHON_ENV=OFF -DBASALT_CUDA_RUNPATH=OFF -DCMAKE_CUDA_ARCHITECTURES=86`
  (linux-x64 и windows-x64; peer-опции не передаются).
- `cmake/target_arch.cmake` форка: `BASALT_CUDA_CC` принимает 80/86/89/120/121 (апстрим —
  только 120/121); для `<90` `BASALT_CUDA_ARCH_A="${CC}-real"`; дефолт по-прежнему 120 на
  x86-64 → эбилд передаёт `-DCMAKE_CUDA_ARCHITECTURES=86` явно. Root-`CMakeLists.txt`
  идентичен апстриму 0.10.0 (опции `PEER_ADA`/`PEER_AMPERE`/`WERROR` на месте, дефолты
  OFF; `BASALT_NVTX` — ON, header-only: без подключённого профайлера costs нет).
- Модели: `cmake/models.cmake` — `BASALT_BUILTIN_MODELS` те же 11 id, что у `app-ai/basalt`
  (`qwen4exp deepseek41 qwen35 qwen35moe hy4flash inkling2 ernie55 gemma4 glm5next mistral5
  museglimmer`); `BASALT_MODELS=all` или список через точку с запятой, пустой список →
  FATAL_ERROR.
- Состав релиза: `tools/package_release.py` форка **побайтово идентичен** апстриму 0.10.0
  (diff пуст): `EXECUTABLES = basalt, basalt-bench, basalt-device, basalt-vision`;
  `TOOLS = tools/tokenizer.py, tools/model_file.py, tools/migrations/config_v1_to_v2.py`;
  `FILES = pyproject.toml, uv.lock, LICENSE, THIRD_PARTY_LICENSES, README.md, data/flags.toml`;
  `TREES = serve, data/profiles, data/draft-vocab, data/bench, docs`; `SKIP_DIRS =
  __pycache__, tests, img, community, assets`. CUDA-библиотек и Python-окружения архив не несёт.
- `docs/models/models.json`: те же 14 id каталога, что у апстрима (сверено построчно); форк
  добавляет поле `recommend` у записей (в базе 0.10.0 его нет; хелперы читают его как
  `kv`/`context`).
- Python-сервер: `pyproject.toml` — те же 9 зависимостей, что у `app-ai/basalt` (numpy, jinja2,
  markupsafe, regex, pyyaml, tqdm, pillow, pypdf, psutil); `requires-python >=3.12,<3.15`;
  `src/platform/system.cpp` — тот же поиск `<root>/.venv/bin/python`, иначе `python3`.
- Движок: CMake ≥ 3.24 (ручная конфигурация; пресеты ≥ 3.30 не используются), C++20, Ninja;
  `find_package(CUDAToolkit REQUIRED)`; cudart **статически** (`CUDA::cudart_static`),
  cuBLAS/cuBLASLt — dlopen `libcublas.so.13` из системы при первом использовании
  (`BASALT_CUDA_RUNPATH` дефолт ON — RUNPATH тулкита в сборках из исходников; релизы форка
  передают OFF).
- Сборочные инструменты: nvcc ≥ `CUDA_VERSION` релизов форка (13.0.2), GCC ≥ 13 (Linux),
  CMake ≥ 3.24. `host_config.h` CUDA 13.5 на хосте: host-компилятор GCC ≤ 16.
- FFmpeg — только рантайм (dlopen, `src/vision/ffmpeg_api.cpp`); минимальный драйвер —
  `data/min-driver.txt` = 580 (R580); `serve/tests`, `data/min-driver.txt`, web-only подкаталоги
  `docs/` — вне релизного состава (удаляются при установке, как у `app-ai/basalt`).
- Лицензии: `LICENSE` — MIT (тот же автор, Jesús Gulfo); `THIRD_PARTY_LICENSES` — MIT-компоненты
  (ggml, llama.cpp и др.) и Apache-2.0 (ядра Infernix/NInfer). Бандла GPU-runtime нет.
- Хост сборки: RTX 5080 (sm_120), CUDA 13.5 (`/opt/cuda`, nvcc 13.5.79), CMake 4.3.6,
  Ninja 1.13.2, слоты gcc 14/15/16 (дефолт 16) — probe-сборка и `buildpkgonly` выполнимы;
  компиляция под sm_86 не требует устройства Ampere на хосте.

## Решения

### D1. Параллельное соседство с `app-ai/basalt` (решение пользователя 24.12.2026)

Пакет `app-ai/basalt-ampere` ставится **одновременно** с `app-ai/basalt`: ни одного общего пути,
blocker'ы не вводятся. Пути с суффиксом `-ampere`: дерево `/opt/basalt-ampere` (layout релиза),
wrapper `/usr/bin/basalt-ampere`, инструменты `basalt-ampere-{list-available,download-model,
list-installed,models-inspect,rm-model}`, хелпер+маркер `/usr/lib/basalt-ampere/`, юнит
`basalt-ampere@.service`, state `/var/lib/basalt-ampere/<slug>`, env-файлы
`/etc/basalt-ampere/<slug>/daemon.conf`. Мотивы: на хостах оверлея уже есть Blackwell-движок
(blocker ломал бы сборку binpkg на таком хосте и ставил под вопрос удаление рабочего движка);
state разделён — формат pack/run-конфигов форка (база 0.10.0) и апстрима 0.11.0 не сверялся,
смешивание недопустимо (детали — в D9). Цена — дублирование шести скриптов управления (D8).

### D2. PV `0.10.0_p2` ↔ тег `v0.10.0-ampere.2` (решение пользователя 24.12.2026)

Дефис в теге недопустим в PV (проверено: `catpkgsplit` → None для `0.10.0-ampere.2`; валидны
`_p<N>`-суффиксы). Маппинг: `<base>_p<rev>` ↔ `v<base>-ampere.<rev>`, где `<base>` — версия
апстрим-базы форка, `<rev>` — ревизия форка. Сортировка корректна для будущих тегов
(`0.10.0_p3`, `0.11.0_p1`). Маппинг документируется комментарием в эбилде и требованием спека;
`SRC_URI`/`S` выводятся из PV одной подстановкой (`${PV/_p/-ampere.}`), чтобы bump не рассинхронизровал
тег и PV.

### D3. Переиспользование `acct-user/basalt` + `acct-group/basalt` (указание пользователя)

Новых acct-пакетов нет: сервис работает под существующим пользователем `basalt` (группы
`basalt video` — `/dev/nvidia*` 0660 root:video, как у `app-ai/basalt`). Каталог state
`/var/lib/basalt-ampere` — **не** home пользователя, поэтому создаётся пакетом:
`fowners basalt:basalt`, `fperms 0750`. Инвариант оверлея (пакеты для `fowners`/`fperms` —
в `DEPEND`, прецеденты strata/maya): `acct-user/basalt` + `acct-group/basalt` в `DEPEND`;
в `RDEPEND` — потому что рантайм юнита (`User=`/`Group=`) в них нуждается и depclean их не тронет.

### D4. CUDA-архитектура фиксирована: sm_86; peer-флагов нет (решение пользователя 24.12.2026)

`-DCMAKE_CUDA_ARCHITECTURES=86` — релизная идентичность форка (release.yml; README: работает на
Ampere sm_86, также заявлена Ada sm_89 — бинарная совместимость в пределах major-8).
`peer-ada`/`peer-ampere` НЕ вводятся: релизы форка peer-ядра не компилируют (main уже Ampere),
поверхность флагов минимальна. Иные архитектуры (80/89/120) — вне scope change'а (отдельные
ebuild'ы при потребности). `BASALT_CUDA_RUNPATH` не передаётся (дефолт ON — как у
`app-ai/basalt`: на Gentoo путь тулкита стабилен `/opt/cuda`, RUNPATH гарантирует dlopen
cuBLAS даже без записи в loader cache; релизный OFF апстрима — ради переносимости архивов,
а не сценария установки пакетом).

### D5. Модели: те же 11 USE-флагов, дефолт «все» через `profiles/package.use`

Имена флагов = id моделей апстрима (совпадают с `app-ai/basalt` — `BASALT_BUILTIN_MODELS`
идентичен). Пустой набор → die в `src_configure` с текстом про `profiles/package.use`
(апстрим при пустом `BASALT_MODELS` падает FATAL_ERROR; REQUIRED_USE «хотя бы одна» не
вводится — прецедент basalt D2). `ffmpeg` — только RDEPEND (рантайм dlopen видеодекода).

### D6. Сборка — по образцу `app-ai/basalt`

`-DBASALT_PYTHON_ENV=OFF` (сборка без сети и без uv), `-DBASALT_BIN_DIR="${BUILD_DIR}/bin"`
(бинарники не в исходном дереве), `-DBASALT_MODELS=<список из USE через точку с запятой>`
(явный цикл-join — прецедент basalt tasks 3.1). GCC: baseline ≥ 13 (проверяет апстрим),
host-проход nvcc ≤ ceiling из `crt/host_config.h` установленного тулкита, выбор последнего
слота `gcc-${CHOST}` в диапазоне [13, ceiling], override `BASALT_CUDA_HOST_GCC`, die при
отсутствии слота — компактный перенос механизма `app-ai/basalt` (на хосте: ceiling 16,
слоты 14/15/16 → gcc-16). `CMAKE_CUDA_HOST_COMPILER` — тот же слот. CXXFLAGS пользователя
навременно не передаются в host-проходы nvcc (per-file ISA-дизайн апстрима — как у basalt).

### D7. `LICENSE="MIT NVIDIA-CUDA"`, `RESTRICT="bindist mirror"`

Статический cudart вкладывает объектный код NVIDIA в каждый бинарник (прецеденты
`app-ai/basalt`, `app-ai/strata-engine`); `mirror` — атрибут группы лицензий NVIDIA-CUDA
(требование pkgcheck), хотя сам distfile — чистый MIT-исходник.

### D8. Скрипты управления — адаптированные копии из `app-ai/basalt/files/`

Шесть скриптов (`basalt-catalog`, `list-available`, `download-model`, `list-installed`,
`models-inspect`, `rm-model`) копируются с переименованием `basalt-ampere-*` (кроме хелпера
каталога — он внутренний, имя `basalt-catalog` в `/usr/lib/basalt-ampere/`) и подменой
дефолтов путей: `BASEALT_CODE` → `/opt/basalt-ampere`, `BASEALT_BUILT` →
`/usr/lib/basalt-ampere/built-models`, `BASEALT_LIB` → `/var/lib/basalt-ampere`,
`BASEALT_ETC` → `/etc/basalt-ampere`; env-хуки (`BASEALT_*`) сохраняются (тестовые точки
входа). Таблица id→архитектура в каталоге — без изменений: 14 id форка идентичны апстримовым
(сверено); сверка id против каталога («расхождение → предупреждение») остаётся. Поле
`recommend` (в базе upstream 0.10.0 отсутствует, в каталоге форка присутствует — идентичен
0.11.0) хелперы читают как `kv`/`context` → run-конфиг инстанса; отсутствие поля ничего не
ломает (`model.get` с дефолтом).
Имена run-конфигов инстансов остаются `basalt-<slug>.json` внутри каталогов
`/var/lib/basalt-ampere/<slug>/` (разделённые каталоги снимают коллизии; минимальный diff
копий). Маркер `built-models` пишет эбилд из USE-флагов при merge (как у basalt D10).

### D9. Юнит `basalt-ampere@.service`

Шаблон — копия `basalt.template.service` с заменами: `Description` (Basalt-Ampere),
`ExecStart=/usr/bin/basalt-ampere serve --config /var/lib/basalt-ampere/%i/basalt-%i.json …`,
`Environment=HOME=/var/lib/basalt-ampere`, `EnvironmentFile=/etc/basalt-ampere/%i/daemon.conf`,
`ReadWritePaths=/var/lib/basalt-ampere`; `User=basalt`/`Group=basalt`/`SupplementaryGroups=video`
и sandboxing-блок — без изменений (доктрина no-auto-enable: merge ничего не включает).

### D10. Probe-сборка форка вне portage (ветка WRITE, до эбилда)

`/tmp/opencode/`: `cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DBASALT_PYTHON_ENV=OFF
-DBASALT_MODELS=qwen4exp -DBASALT_BIN_DIR=$PWD/build/bin -DCMAKE_CUDA_ARCHITECTURES=86` +
CC/CXX=gcc-16 (ceiling) → `cmake --build build`. Ожидания: configure печатает
`basalt: CUDA arch 86` и `basalt: models qwen4exp`, uv не загружается, четыре бинарника в
`build/bin/`. Провал — report пользователю с вариантами, эбилд не писать (SKILL add-package §9).

### D11. Проверка валидности — полный `emerge --buildpkgonly` со всеми 11 моделями

Тяжёлая CUDA-сборка (11 архитектур для sm_86) — только после явного разрешения пользователя
на этой машине (прецедент basalt D8, доктрина no-merge: merge не выполняется). Лестница —
скилл `build-package`: digest Manifest'ов → `pkgcheck scan` → `buildpkgonly` → инспекция
binpkg со сверкой состава и спека `basalt-ampere-packaging`.

### D12. Имена pack'ов: каталог форка не несёт `packs` — перечисление через hub API

Каталог `docs/models/models.json` форка (база upstream 0.10.0) содержит `pack`
(HF-репозиторий), но не `packs` (список имён published-файлов — поле появилось к upstream
0.11.0, на нём построены инструменты `app-ai/basalt`). Адаптация: `basalt-catalog` в
колонке PACKS печатает `-`, когда поля нет (имена из каталога приоритетны — будущий ребейз
форка на новый upstream продолжит работать без правок инструментов);
`basalt-ampere-download-model` при отсутствии имён в каталоге перечисляет `*.basalt`-файлы
репозитория через tree API (`https://huggingface.co/api/models/<repo>/tree/main` — тот же
хост и токен, что у скачивания; сортировка от меньшего к большему, как в каталоге 0.11.0);
явный `--pack FILE` принимается даже при сбое перечисления (имя оператор прочитал из
репозитория или docs/models форка). Остальные инструменты остаются офлайновыми по контракту.
В каталоге форка нет также `successor` (в upstream 0.11.0 он есть — у Qwen3.6-35B-A3B):
пометка «superseded by» у форка никогда не печатается, хелперы к отсутствию толерантны.
Проверено 24.12.2026: перечисление Qwen4-35B-A3B-Basalt → NVFP4/MXFP8 (от меньшего к
большему); гейт BUILT срабатывает до перечисления; GLM-5.3-Flash (без репозитория)
отклоняется как раньше.