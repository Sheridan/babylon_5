# Design

## Context

Motivация — в proposal.md (Why). Здесь — состояние фактов, собранных при разведке репозитория `mw00/project-maya` (v1.1.90), которые определяют решения ниже:

- Maya — потомок Strata: те же наработки, но **без механики engine-компонентов** (`package_engine.py`, `BUILD.json`, реестра движков). Движки — обычные бинарники, которые `maya.py` ищет в дереве программы и помечает билд-штампами.
- Upstream рассчитан на «живое дерево»: пишет конфиги `maya-<model>.json`, логи, `.venv`, `third_party/llama.cpp` и файлы измерений `data/hy4-*.txt|bin` рядом с `maya.py`. При этом сервер пишет своё состояние (shared-settings, `token-savings.json`, vision-memory) **рядом с ран-конфигом** (`config_path.parent`; есть и `MAYA_SAVINGS_PATH`), а `models_dir`, `cwd` и `log` настраиваются в конфиге.
- Headless-режим есть: `maya.py --setup --model <id> --yes --no-start --models-dir DIR` и запуск `maya.py --config <путь>`; движок поднимается как `<exe> --serve` c аргументами из конфига.
- ggml собирается из checkout llama.cpp на пиннутом коммите `3cf03257f219afbe7334045ff7c6a06ac68c627d`: через `-DMAYA_GGML_DIR`, иначе CMake сам делает FetchContent (git clone на configure). `gguf-py` ищется по `MAYA_GGUF_PY`. В релизном tarball `third_party/ggml` — только заголовки-вендор (240 KiB), полный ggml обязателен. `USE=vision`: `maya-vision` — это mtmd из того же checkout (`-DLLAMA_DIR=...`).
- HIP-сборка требует `MAYA_PREFILL_MMQ=ON`; CUDA+HIP вместе — `FATAL_ERROR`. `MAYA_PORTABLE=ON` даёт ggml базовый AVX2; CUDA по умолчанию `CMAKE_CUDA_ARCHITECTURES=120` — наивный дефолт upstream.
- Каталог моделей — структуры внутри `maya.py`; pip-зависимости: `numpy jinja2 regex pyyaml tqdm requests cmake ninja pillow psutil jsonschema` (cmake/ninja — инструментарий апстрима, в RDEPEND не идут).

Оверлей уже делает всё это для strata (`app-ai/strata`, `acct-user/strata`, `files/strata-*`, `strata@.service`) — там, где форматы совпадают, решение копируется с переименованием `strata→maya`.

## Goals / Non-Goals

**Goals:**
- Один эбилд, собираемый в песочнице без сети, дающий полностью рабочую на хосте установку (спеки `maya-packaging`).
- Strata-подобный контур управления моделями поверх headless-режима upstream, без патчей python-кода upstream (спеки `maya-model-management`).
- Нулевое расхождение с ожидаемыми upstream путями/штампами — оверлей подстраивается под апстрим, а не наоборот.

**Non-Goals:**
- Бандлинг CUDA/ROCm-библиотек в стиле компонента strata (у maya нет ни формата комплекта, ни верификатора) — линковка динамическая, рантайм-зависимость выражается RDEPEND.
- SYCL/Intel, Metal, Windows; `USE=monitor` (у Maya монитор — часть веб-дашборда, textual не нужен).
- Патчи upstream-кода (пусть и мелкие) — сначала исчерпаны env-переменные и поля конфига.

## Decisions

### D1. `/opt/maya` вместо `/usr/share/maya`
Дерево программы записываемое по замыслу апстрима: `data/hy4-*` пишет сам сервер, штампы сборки обновляет `--setup`. Read-only-размещение потребовало бы патчей python-кода (risk: отставание от быстрых релизов upstream — они выходят еженедельно). Решение: `insinto /opt/maya` всё дерево; владелец `root:maya`, `data/` — `0775` с групповой записью (`fowners`/`fperms` в эбилде). Ран-конфиг и стейт инстансов при этом уходят в `/var/lib/maya/<model>` (сервер пишет рядом с `--config`), так что в `/opt/maya` пишутся только файлы измерений. Альтернатива — `/usr/share/maya` + патч путей — отвергнута: поддержание патча против плотных апстрим-релизов дороже неидеального пути; `/opt` для «программного дерева, ожидающего записи» — признанное исключение FHS.

### D2. Пиннутый llama.cpp вторым SRC_URI
`SRC_URI` += `https://github.com/ggml-org/llama.cpp/archive/3cf03257….tar.gz -> llama.cpp-1.1.90.tar.gz`; сборка: `-DMAYA_GGML_DIR=${WORKDIR}/llama.cpp-<pin>` (FetchContent не срабатывает), `gguf-py` из того же tarball ставится в `/opt/maya/third_party/llama.cpp/gguf-py` — штатный путь поиска, `MAYA_GGUF_PY` не нужен. Системный ggml/llama.cpp как зависимость отвергнут: пин бинарников критичен (ядра сверяются с ggml бит-в-бит), линковка статическая, в дереве Gentoo пакета нет. Коммит пина вычитывается эбилдом из `third_party/ggml/VERSION.txt` distfile'а и сверяется с именем distfile — bump не «забудет» пин.

### D3. Пред-сборка движков + посев штампов upstream-форматом
`src_compile` собирает цели `maya maya-ds4 maya-mm3 maya-hy4 maya-ling maya-ik2` (+утилиты `strata-gguf strata-dequant strata-plan`, как у strata; тесты — `MAYA_BUILD_TESTS=OFF`, в tarball их всё равно нет). Бинарники укладываются в `/opt/maya/build/` — туда, где `maya.py` ждёт артефакты. Штампы (`STAMP`, `VSTAMP`) пишутся install-фазой python-сниппетом, который импортирует `setup.py`/`maya.py` и вызывает штатную запись штампа (формат — json «как его пишет сама программа»: `exe`, `nvcc`, `llama`, `archs`, …). Так `--setup` видит движки собранными и не трогает компилятор/pip/git. Альтернатива — хардкод json-схемы штампа в скрипте оверлея — отвергнута: схема внутренняя и дрейфует; через саму программу она не разъедется.

### D4. USE-флаги и флаги CMake
`IUSE="cuda hip vision"`; `REQUIRED_USE="?? ( cuda hip )"`. `mycmakeargs`: `MAYA_PORTABLE=ON`, `MAYA_ENABLE_{CUDA,HIP}` по флагу, `MAYA_PREFILL_MMQ="$(usex hip ON OFF)"`, rpath `$ORIGIN` и GCC-ceiling/хост-компилятор — как в strata-эбилде. CUDA-архи — перенос механизма strata (`pkg_pretend` читает карту, env `MAYA_CUDA_ARCHS` / `MAYA_CUDA_PTX` / `MAYA_CUDA_HOST_GCC`, `-real` без PTX); HIP-архи — `MAYA_HIP_ARCHS` (по умолчанию `gfx1100 gfx1201`). `PYTHON_COMPAT=( python3_{13..14} )` — профильные дефолты, upstream требует ≥3.10.

### D5. Лицензия и RESTRICT
`LICENSE="MIT"` без `NVIDIA-CUDA` и без `RESTRICT`: в отличие от strata мы не бандлим EULA-библиотеки — движки линкуются с `CUDA::cudart` динамически (`CUDA::cudart` на Linux в CMakeLists upstream), рантайм закрывается `cuda? ( >=dev-util/nvidia-cuda-toolkit-12.8 )` в RDEPEND. Тексты `LICENSE.*` моделей из репо — лицензии моделей, на пакет не влияют, ставятся в `/usr/share/doc/${PF}` для сведения. Проверка бинарного пакета на отсутствие вшитого cudart — задача apply-фазы (`ldd`); если upstream переведёт линковку на статический cudart, возвращаемся к `cuda? ( NVIDIA-CUDA )` + `RESTRICT="cuda? ( bindist mirror )"`.

### D6. Обёртки моделей — поверх upstream, каталог через ast
`files/maya-catalog` — python-хелпер, читающий каталог из `/opt/maya/maya.py` модулем `ast` (по образцу `strata-catalog`, без исполнения кода upstream); `maya-list-available` — тонкая надстройка. `maya-download-model <setup-id>` = `runuser maya -- maya --setup --model <id> --yes --no-start --models-dir /var/lib/maya/models`, затем перенос ран-конфига в `/var/lib/maya/<model>/maya-<model>.json` с правкой `log`/`cwd`, генерация `/etc/maya/<model>/daemon.conf` (`MAYA_HOST=127.0.0.1`, `MAYA_PORT=8080`, `MAYA_API_KEY=<сгенерированный>`, `0640 root:maya`) и env-файла для юнита. `maya-list-installed`/`-models-inspect`/`-rm-model` — по образцу strata-аналогов (диагностика читает ран-конфиг и последние строки лога). Свой python-даунлоадер отвергнут: upstream-`--setup` уже даёт возобновляемое скачивание и каталог — дублировать только вредить.

### D7. `maya@.service`
Копия стратовского шаблона с адаптацией: `User=maya`, `Group=maya`, `WorkingDirectory=/opt/maya`, `StateDirectory=maya`, `EnvironmentFile=/etc/maya/%i/daemon.conf`, `ExecStart=/usr/bin/maya --config /var/lib/maya/%i/maya-%i.json`, `ProtectSystem=strict` + `ReadWritePaths=/opt/maya/data /var/lib/maya`, без `[Install]`, `daemon-reload` в `pkg_postinst`. Ничего не включается и не стартует автоматически (тот же принцип явного согласия, что у strata).

## Risks / Trade-offs

- [Формат штампов/каталога upstream дрейфует между релизами (выпуски еженедельно)] → штампы пишутся кодом самой программы (D3), каталог читается ast-парсером с явной ошибкой при смене структуры; bump-задача всегда включает smoke-проверку `maya-list-available` + `--setup --no-start`.
- [`--setup` на установленной системе всё-таки захочет строить движок (штамп не совпал)] → спецификация требует детерминированного отказа от компиляции; apply-фаза проверяет это на живой установке первым же прогоном, до публикации.
- [Динамическая линковка cudart: версия тулкита в рантайме должна быть ≥ сборочной] → RDEPEND с нижней границей слота; в `README.gentoo` — примечание о mismatch.
- [`/opt/maya` group-writable для `data/` — отход от гентушных конвенций] → ограничено одним каталогом `data/` (0775), остальное дерево read-only для `maya`; риск повышений привилегий снижен владельцем `root:maya` и `ProtectSystem=strict` вне WritePaths.
- [HIP-режим upstream валидирует на волне релизов позже CUDA] → `~amd64`, keyword-маски не нужны, но HIP-сборка объявлена best-effort в metadata.xml longdescription.
- [Объ ассеты дерева (web, данные) крупнее strata-аналога] → размер дерева проверяется на `du` при apply; `files/` остаётся под pkgcheck-лимитом 50 KiB (все скрипты — новые файлы по образцу, не разросшийся strata-файл).

## Migration Plan

Новый пакет — миграции нет. Откат = `emerge -C app-ai/maya` (данные моделей в `/var/lib/maya` и конфиги в `/etc/maya` portage не трогает, удаляются вручную или `maya-rm-model`).

## Open Questions

- Точное поле/флаг `--setup`, которым ран-конфиг можно задать сразу вне `ROOT` (обнаружен перенос post-hoc; если найдётся нативный — упростит `maya-download-model`, но не меняет задач).
- Нужен ли `dev-python/tokenizers` в RDEPEND (упаковщик MTP/Engram на него опирается) или это путь только для dev-задач — решается инвентаризацией импортов при apply; на спецификации не сказывается. **Решено при apply:** инвентаризация (`ast`) показала, что `tokenizers` импортируют только dev-скрипты упаковщиков в `tools/` (в рантайм-наборе `PY_PACKAGES` из `setup.py` его нет); отдельного эбилда `dev-python/tokenizers` ни в `::gentoo`, ни в `::guru` нет — в RDEPEND не включаем,DeepSeek-упаковку ограничиваем документированием (README.gentoo).
