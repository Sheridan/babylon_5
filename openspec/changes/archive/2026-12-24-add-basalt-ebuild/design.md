# Design — add-basalt-ebuild

Факты разведки (апстрим `jesdga95/basalt`, тег `v0.11.0`, проверка 24.12.2026):

- Состав релиза (`tools/package_release.py`): `bin/{basalt,basalt-bench,basalt-device,basalt-vision}`,
  `serve/`, `data/{profiles,draft-vocab,bench}` + `data/flags.toml`, `tools/{tokenizer.py,model_file.py,
  migrations/config_v1_to_v2.py}`, `docs/` (без `img/community/assets`), `pyproject.toml`, `uv.lock`,
  `LICENSE`, `THIRD_PARTY_LICENSES`, `README.md`. CUDA-библиотек и Python-окружения архив не несёт.
- `basalt serve` (src/program/cli/serve.cpp): корень = каталог-родитель бинарника (`bin/`), в него
  делается chdir, запускается `<python> -m serve.server --engine-bin <exe>`; интерпретатор
  (src/platform/system.cpp): `<root>/.venv/bin/python` если исполняемый, иначе `python3`;
  есть переопределение `--python`. Вывод: `bin/`, `serve/`, `data/` обязаны быть соседями.
- Движок: CMake ≥ 3.24 (`project(basalt VERSION 0.11.0 LANGUAGES C CXX CUDA)`), C++20, Ninja/MSVC;
  `CUDAToolkit REQUIRED`; cudart **статически** (`CUDA::cudart_static`), cuBLAS/cuBLASLt — dlopen
  `libcublas.so.13` из системы при первом использовании (RUNPATH тулкита в исходниковых сборках).
- Архитектуры GPU: ровно одна capability — 120 (x64) или 121 (Arm64); `cmake/target_arch.cmake`
  отказывает при списках и смешениях. Peer-ядра (Q8_1/Q2_0 expert rows) отдельно: `PEER_ADA` (sm_89),
  `PEER_AMPERE` (sm_86/80), дефолт OFF.
- Модели: `BASALT_MODELS` = `all` (дефолт) или список id из `BASALT_BUILTIN_MODELS`
  (cmake/models.cmake): `qwen4exp deepseek41 qwen35 qwen35moe hy4flash inkling2 ernie55 gemma4
  glm5next mistral5 museglimmer` (11 id; Qwen3.8-Flash-Next и Qwen4-35B-A3B делят `qwen4exp`).
  Исключённая модель не компилируется вовсе («most of the build time» — DeepSeek).
- Python-сервер: `requires-python >=3.12,<3.15`; зависимости `pyproject.toml`: numpy, jinja2,
  markupsafe, regex, pyyaml, tqdm, pillow, pypdf (чтение PDF-документов в чате,
  `serve/api/documents.py`), psutil. Апстрим пинит версии через `uv.lock`; portage-сборка берёт
  `::gentoo` без пинов (прецеденты strata/maya).
- Сборочные инструменты: nvcc ≥ `CUDA_VERSION` релизов (`13.0.2` в `.github/workflows/release.yml`),
  GCC ≥ 13 (Linux), CMake ≥ 3.24 (ручная конфигурация; пресеты — ≥ 3.30, не используются).
  `host_config.h` CUDA 13.5: host-компилятор GCC ≤ 16.
- Минимальный драйвер: `data/min-driver.txt` = `580` (R580). FFmpeg — только рантайм (dlopen,
  `src/vision/ffmpeg_api.cpp`; «nothing is linked»).
- Лицензии: `LICENSE` — MIT; `THIRD_PARTY_LICENSES` — MIT-компоненты (Strata, Maya, ggml, llama.cpp,
  stb…) и Apache-2.0 (ядра Infernix, NInfer — адаптированы в дерево). Бандла GPU-runtime нет.
- Хост сборки: RTX 5080 (sm_120), драйвер 595.112.07, CUDA 13.5 (`/opt/cuda`), CMake 4.3.6,
  GCC 16.2 (слоты 14/15/16), Ninja 1.13.2 — probe-сборка и полный `buildpkgonly` выполнимы.

## Решения

### D1. Один ebuild, не семейство (вопрос пользователя: «может, несколько, как strata?»)

Аналогия со strata не держится по всем трём осям их разделения:

| Ось strata | basalt |
|---|---|
| Два взаимозаменяемых движка (геометрии `flash_next` / `q4_lite`), `^^ ( main-engine q4lite )` | Один бинарник; модели — опции компиляции, не пакеты |
| Бандл CUDA/ROCm runtime в компонент → `NVIDIA-CUDA` в LICENSE движка, `RESTRICT bindist mirror` | Бандла нет: cudart статический, cuBLAS — из системы |
| Регистрация компонентов per-user (`components add-build`, штампы, `engine-register`) | Нет: путь к pack'у прямо в `basalt_config.json` |
| База полезна без движка (каталог, загрузка моделей) | Сервер без движка бесполезен; движок без `serve/` — без API |

Ближайший прецедент оверлея — `app-ai/maya` (тот же класс: C++-движки + Python-сервер +
OpenAI/Anthropic API): один monolith-ebuild, дерево в `/opt`. Разделение только создало бы
искусственную связность между пакетами и сломало бы sibling-layout `bin/`+`serve/`.
Решение принято с пользователем 24.12.2026.

### D2. 11 модельных USE-флагов, дефолт «все» через `profiles/package.use`

Имена флагов = id апстрима (`qwen4exp`…`museglimmer`) — прямое сопоставление с `BASALT_MODELS`
и документацией апстрима. Дефолт включается оверлеем (`app-ai/basalt qwen4exp deepseek41 …` —
прецедент `app-ai/strata monitor`), хост режет в `package.use` по своей карте/задачам
(сборка DeepSeek — самая тяжёлая). `BASALT_MODELS` апстрим трактует как ошибку конфигурации (FATAL_ERROR, cmake/models.cmake),
поэтому REQUIRED_USE «хотя бы одна модель» не вводится, а минимум обеспечивает die в
src_configure с внятным текстом (эбилд, README.gentoo и спека согласованы). Альтернатива
«без флагов, всегда all» отклонена: лишает хост контроля над временем сборки.

### D3. `LICENSE="MIT NVIDIA-CUDA"`, `RESTRICT="bindist mirror"`

cudart статически слинкован → объектный код NVIDIA внутри каждого бинарника. Прецедент оверлея —
`strata-engine` (бандл runtime → `NVIDIA-CUDA` + `bindist`). `mirror` добавлен по требованию
pkgcheck (`MissingLicenseRestricts`): у группы лицензий NVIDIA-CUDA в gentoo есть
mirror-removal-атрибут, и пакет с ней обязан не миморироваться — даже несмотря на то, что сам
distfile (MIT-исходник апстрима) ничего запретного не несёт. Принято с пользователем 24.12.2026
(объём LICENSE/RESTRICT), mirror — следствие конвенции pkgcheck.

### D4. Layout `/opt/basalt` = релизный архив; `.venv/bin/python` — symlink

Дерево ставится по составу `tools/package_release.py` (список выше) — это единственный layout,
проверенный апстримом (`uv sync` в нём же делает `.venv`). `/opt` — прецедент maya (записываемое
дерево не требуется: рантайм только читает `data/`, конфиг — снаружи). Интерпретатор: symlink
`/opt/basalt/.venv/bin/python` → `${EPREFIX}/usr/bin/python3.XX` (выбранный python-single-r1),
чтобы `serve` и `doctor` нашли его без аргументов (бинарник проверяет исполняемость именно этого
пути; каталог `.venv` без `pyvenv.cfg` не считается venv, sys.prefix разрешается в системный).
Альтернатива — wrapper с дописыванием `--python`: отклонена (краевой разбор аргументов:
повторный `--python`, если его уже указал пользователь; doctor/serve парсят по-разному). Wrapper
`/usr/bin/basalt` остаётся как точка входа в PATH (конвенция strata) и просто exec'ит бинарник дерева.

### D5. Управление моделями: инстансы по образцу strata/maya (ревизия 24.12)

Первоначальный план v1 — только manual-запуск без юнита. Пользователь расширил scope
(24.12.2026): «конфиги для разных моделей должны быть независимы» + «скрипты + юнит».
Итог — инстанс-модель strata/maya, адаптированная к апстриму basalt (см. D9–D12):
`basalt@<id>.service`, `/var/lib/basalt/<id>/`, `/etc/basalt/<id>/daemon.conf`,
`acct-user/basalt`/`acct-group/basalt`. Merge ничего не включает и не стартует
(доктрина no-auto-enable). Отличие от strata: у апстрима нет control-режима установки
и регистрации компонентов — run-конфиг инстанса пишет сам `basalt-download-model`,
движок берёт модель из пути в конфиге.

### D6. Одна GPU-архитектура, без pkg_pretend-детекта карты

`cmake/target_arch.cmake` принимает ровно одну capability (120 x64 / 121 Arm64) и отказывает при
списках; на x64 дефолт и так 120. Механизм strata (чтение карты в pkg_pretend, `STRATA_CUDA_ARCHS`,
PTX-суффиксы) нерелевантен: не-Blackwell карта не запускает движок вообще (peer-ядра — только
expert-tier доборки). `CMAKE_CUDA_ARCHITECTURES` не передаётся — дефолт апстрима.

### D7. GCC: требуется ≥ 13, host-проход nvcc ≤ ceiling тулкита

Компактный перенос логики `strata_cuda_gcc_ceiling`/`strata_cuda_host_gcc` (чтение
`#if __GNUC__ > N` из `crt/host_config.h` установленного nvcc, выбор последнего слота gcc ≤ N,
fallback warning): baseline-требование апстрима GCC ≥ 13, CUDA 13.5 на хосте принимает ≤ 16.
Переопределение — `BASALT_CUDA_HOST_GCC` (имя сохранено по образцу strata для предсказуемости).

### D8. Проверка валидности — полный `emerge --buildpkgonly` со всеми 11 моделями

Явное разрешение пользователя на тяжёлую CUDA-сборку на этой машине дано 24.12.2026
(доктрина build-package: тяжёлые сборки — только по разрешению). Probe-сборка апстрима вне
portage — подмножество моделей (`qwen4exp`, покрывает vision-sidecar) для быстрой валидации
тулчейна до написания эбилда.

### D9. Каталог — `docs/models/models.json` апстрима, хелпер `basalt-catalog` по образцу strata-catalog

Машиночитаемый каталог существует у апстрима: `docs/models/models.json` (14 записей:
`id`, `name`, `type`, `maxContext`, `input`, `maxGpus`, `expertsInRam`, `pack` (HF-репозиторий
или null), `packs` (имена файлов pack'ов, от меньшего к большему), `guide`, `recommend{kv,context}`,
`successor`) — `docs/models/index.md`: «lists the same models for programs to read». Поставляется
в дереве (`docs/` — часть релизного layout), парсится stdlib `json` хелпером `basalt-catalog`
(прецедент `strata-catalog`/`maya-catalog`: ast/json-парсер каталога установленного дерева,
ничего не исполняет). Подкоманды по образцу strata: `models [filter]`, `show <id>`, `packs <id>`,
`id <slug>` (обратный), `arch <id>` (архитектура из статической таблицы — см. D10).

Статической таблице id→архитектура в каталоге апстрима нет (маппинг живёт в prose-таблице
`docs/models/index.md` и в `src/models/registry_table.cpp`, который в дерево не входит):
хелпер носит её сам (14 строк, источник указан в комментарии) и сверяет список id с
`models.json` при каждом запуске — расхождение (апстрим добавил/переименовал модель)
даёт громкое предупреждение, а не молча устаревшие данные.

### D10. Отметка «скомпилировано» — маркер `/usr/lib/basalt/built-models`, пишет эбилд

Единственный точный источник списка архитектур, реально вошедших в сборку, — USE-флаги
эбилда (движок не умеет печатать свой реестр: `--list-flags` — про флаги запросов, не про
модели). Эбилд в `src_install` пишет `/usr/lib/basalt/built-models` (одна архитектура на
строку, тот же список, что ушёл в `-DBASALT_MODELS`). `basalt-catalog` сопоставляет
архитектуру модели (D9) с маркером и отвечает `built=yes/no`; инструменты управления
показывают это в `basalt-list-available`/`basalt-models-inspect`, а
`basalt-download-model` отказывает скачивать модель незакомпилированной архитектуры
(иначе — десятки ГБ впустую: апстрим при загрузке pack'а всё равно отказывает: «architecture is
'X', a Basalt model this build left out»). Маркер — файл пакета (не конфиг): пересборка
с другим набором USE обновляет его при merge.

### D11. Скачивание — curl с resume и HF_TOKEN; инстанс-каталог `/var/lib/basalt/<slug>/`

Upstream-инсталлятора загрузки у basalt нет (в отличие от strata `setup.py`), поэтому
`basalt-download-model` качает сам: `curl -L --fail -C -` (resume прерванного) с
`https://huggingface.co/<repo>/resolve/main/<pack>`; токен — из `/etc/basalt/<slug>/daemon.conf`
или окружения вызывающего (`HF_TOKEN`/`HUGGING_FACE_HUB_TOKEN`); приоритет — файл перед
окружением (домашняя конвенция strata/maya: сохранённое решение оператора осознаннее;
gated-репо: ERNIE-5.5-Flash — `florian862-art/...`). Временный файл `<pack>.part` в каталоге
инстанса, переименование в `<pack>` только при успехе (`.part` — сигнал «незавершено»,
повторный запуск докачивает). Права: каталог инстанса `0750 basalt:basalt` (создаётся со
`-o basalt -g basalt`, затем `chown -R` — всё созданное принадлежит сервисному пользователю,
как в прецеденте strata), pack и run-конфиг `0640 basalt:basalt` (читаются сервисом
`User=basalt`); daemon.conf — `0640 root:basalt` (скрипт создаёт под umask 137 и печатает
напоминание держать права при добавлении токена; жёсткого отказа от world-readable копии,
в отличие от ранней редакции этого дизайна, нет — так же, как у strata/maya). Инстанс-каталоги
0750: инструменты управления для не-root вне группы `basalt` деградируют честно
(`?`/`-`/`unreadable`), а не падают под pipefail.

### D12. Run-конфиг инстанса пишет `basalt-download-model`; юнит `basalt@<slug>`

Конфиг инстанса `/var/lib/basalt/<slug>/basalt-<slug>.json` — формат v2 апстрима
(`{"version": 2, "models": [{"model": "<абсолютный путь к pack>", "alias": "<slug>",
"kv": ..., "max-context": ...}]}`), пишет его скрипт: `kv` — первое значение
`recommend.kv` каталога, `max-context` — `recommend.context` (оба «suggested defaults
for programs that write a config», цитата `docs/models/index.md`). Порт в конфиг не
входит: юнит передаёт `--host`/`--port` из daemon.conf инстанса, ручной `basalt serve
--config` использует дефолт сервера (8080).
Юнит `basalt@<slug>` по образцу strata/maya: `User=basalt`, `EnvironmentFile` —
`/etc/basalt/%i/daemon.conf` (`BASALT_HOST`/`BASALT_PORT`/`BASALT_API_KEY`), `ExecStart=/usr/bin/basalt
serve --config /var/lib/basalt/%i/basalt-%i.json` (+ `--host`/`--port`/`--api-key` из
env-файла), sandboxing (`ProtectSystem=strict`, `ProtectHome`, `PrivateTmp`,
`NoNewPrivileges`), `SupplementaryGroups=video` (узел `/dev/nvidia*` — `0660 root:video`
на штатном NVIDIA-стеке; render не нужен — это DRI/ROCm-группа), `OOMPolicy=stop`,
`[Install] WantedBy=multi-user.target` (enable работает per-instance, merge ничего не
включает; `pkg_postinst` делает guarded `daemon-reload`, чтобы менеджер увидел юнит-файл
сразу — паттерн strata/maya). Один порт — один инстанс: дефолтный `BASALT_PORT=8080`
в генерируемом скриптом daemon.conf, второй инстансу — другой порт (как у strata).