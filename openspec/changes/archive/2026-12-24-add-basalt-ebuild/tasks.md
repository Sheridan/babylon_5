# Tasks

## 1. Probe-сборка апстрима (ветка WRITE, до эбилда)

- [x] 1.1 Probe-сборка `v0.11.0` вне portage в `/tmp/opencode/basalt-probe/`:
  `cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DBASALT_PYTHON_ENV=OFF -DBASALT_MODELS=qwen4exp
  -DBASALT_BIN_DIR=$PWD/build/bin && cmake --build build -j $(nproc)`.
  Проверка: configure прошёл без загрузки uv (`BASALT_PYTHON_ENV=OFF`), собрани `bin/basalt`,
  `bin/basalt-bench`, `bin/basalt-device`, `bin/basalt-vision`; в выводе configure —
  `basalt: CUDA arch 120` и `basalt: models qwen4exp`. Провал — report пользователю с вариантами,
  эбилд не писать (SKILL add-package §9). *2026-12-24: выполнено — RC=0, 520 целей; все четыре
  бинарника в `build/bin/`; configure: `CUDA arch 120`, `models qwen4exp`, uv не загружался.*

## 2. Ebuild: скелет и метаданные

- [x] 2.1 Создать `app-ai/basalt/basalt-0.11.0.ebuild`: EAPI=8,
  `PYTHON_COMPAT=( python3_{13..14} )`, inherit `cmake multiprocessing python-single-r1`;
  `SRC_URI="https://github.com/jesdga95/basalt/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"`,
  `S="${WORKDIR}/basalt-${PV}"`; `LICENSE="MIT NVIDIA-CUDA"`, `SLOT="0"`, `KEYWORDS="~amd64"`,
  `RESTRICT="bindist mirror"` (`mirror` — атрибут группы NVIDIA-CUDA по требованию pkgcheck,
  design D3); `IUSE` — 11 модельных флагов + `peer-ada peer-ampere ffmpeg`;
  DEPEND (`${PYTHON_DEPS}`, `>=dev-util/nvidia-cuda-toolkit-13`, `sys-devel/gcc`,
  `${PYTHON_DEPS}`-конвенция python-single-r1); RDEPEND (python-пакеты из `::gentoo` через
  `python_gen_cond_dep`, `>=dev-util/nvidia-cuda-toolkit-13` — рантайм `libcublas.so.13`,
  `ffmpeg? ( media-video/ffmpeg )`); `REQUIRED_USE="${PYTHON_REQUIRED_USE}"`.
  Проверка: `ebuild … clean manifest` и `pkgcheck scan app-ai/basalt` без ERROR (рецепты —
  `../../build-package/references/recipes.md`). *2026-12-24: Manifest сгенерирован (distfile
  12895866 Б), pkgcheck RC=0; warning-остатки by-design: `NonsolvableDepsInDev` (musl dev-профиль —
  nvidia-cuda-toolkit `-* ~amd64 ~arm64`, musl-сборка невозможна by design) и `PythonCompatUpdate`
  python3_15 (апстрим пинит `<3.15`, тот же остаток, что у strata/maya).*
- [x] 2.2 `metadata.xml`: longdescription (локальный движок инференса LLM, Blackwell),
  `<remote-id type="github">jesdga95/basalt</remote-id>`, `<use>`-описания всех 14 флагов
  (имя модели — продукты апстрима; peer-ядра; ffmpeg), согласованных с `profiles/use.local.desc`.

## 3. Сборка

- [x] 3.1 `src_configure`: список включённых модельных флагов в `-DBASALT_MODELS=` (список через
  точку с запятой; если выключены все флаги — die'нуть в эбилде с внятным текстом: апстрим при
  пустом `BASALT_MODELS` падает с FATAL_ERROR, а REQUIRED_USE «хотя бы одна» не вводится — D2);
  `-DBASALT_PYTHON_ENV=OFF`, `-DBASALT_BIN_DIR="${BUILD_DIR}/bin"`, `-DPEER_ADA/PEER_AMPERE` по
  флагам; CUDA-архитектура — дефолт апстрима (120 на x64, D6). Проверка: в configure-логе
  `basalt: models …` совпадает с USE, `CUDA arch 120`. *2026-12-24: реализовано; первый прогон
  buildpkgonly упал на configure — join через `IFS=';' echo "${models[*]}"` раскрывает массив под
  IFS родительского шелла (пробелы вместо точек с запятой), cmake читает один составной model id;
  исправлено явным циклом, проверка join отдельно.*
- [x] 3.2 GCC: baseline ≥ 13 (проверку выполняет сам апстрим — `basalt_check_host_compiler`),
  host-проход
  nvcc ≤ ceiling из `crt/host_config.h` установленного тулкита; выбор последнего слота
  `gcc-${CHOST}` ≤ ceiling (компактный перенос `strata_cuda_gcc_ceiling`/`strata_cuda_host_gcc`,
  переопределение `BASALT_CUDA_HOST_GCC`, D7); при отсутствии подходящего слота — die с текстом.
  Проверка: на хосте (gcc 16, CUDA 13.5 ceiling 16) сборка идёт дефолтным gcc;
  `BASALT_CUDA_HOST_GCC=99` → die.

## 4. Установка

- [x] 4.1 `src_install` дерева `/opt/basalt` по составу `tools/package_release.py`:
  `bin/{basalt,basalt-bench,basalt-device,basalt-vision}` (0755), `serve/`, `data/{profiles,
  draft-vocab,bench}` + `data/flags.toml`, `tools/{tokenizer.py,model_file.py,migrations/
  config_v1_to_v2.py}`, `docs/` (без `img/community/assets`), `pyproject.toml`, `uv.lock`,
  `LICENSE`, `THIRD_PARTY_LICENSES`, `README.md`; `dodoc files/README.gentoo`; лицензии в
  `/usr/share/licenses/${PF}`. Проверка: `find ${ED}/opt/basalt -name 'libcublas*' -o -name
  'libcudart*'` пусто; sibling-layout `bin/`+`serve/`+`data/` на месте.
  *2026-12-24: src_install реализован; проверка — по инспекции binpkg (6.3).*
- [x] 4.2 Symlink интерпретатора: `/opt/basalt/.venv/bin/python` → `${EPREFIX}/usr/bin/python3.XX`
  (выбранный python-single-r1; D4); wrapper `/usr/bin/basalt` (exec бинарника дерева, конвенция
  strata). Проверка: `basalt --version` печатает `v0.11.0`; `readlink /opt/basalt/.venv/bin/python`
  указывает на системный интерпретатор. *2026-12-24: реализовано; `basalt --version` probe-сборки
  печатает `v0.11.0` (формат сверен с version_flag_test апстрима); symlink/wrapper — по инспекции
  binpkg (6.3).*

## 5. Profiles и документация

- [x] 5.1 `profiles/package.use`: `app-ai/basalt qwen4exp deepseek41 qwen35 qwen35moe hy4flash
  inkling2 ernie55 gemma4 glm5next mistral5 museglimmer` (комментарий по образцу strata monitor);
  `profiles/use.local.desc`: 14 записей (имя флагов — описание, согласовано с metadata.xml).
  Проверка: `pkgcheck scan profiles/` без ошибок; grep-контроль совпадения описаний.
  *2026-12-24: выполнено; `pkgcheck scan profiles/` — только preexisting `UnknownCategoryDirs`
  (openspec/ — не категория пакета, есть и до change'а).*
- [x] 5.2 `files/README.gentoo`: состав пакета и почему один (D1), layout `/opt/basalt`, запуск
  (`basalt serve --config`, скачивание pack'ов с HF — на хосте), требования (Blackwell sm_120,
  драйвер ≥ R580, glibc ≥ 2.38 как у релизов апстрима), урезание моделей через package.use,
  peer-ядра, ffmpeg, overrides сборки (`BASALT_CUDA_HOST_GCC`). Проверка: `du -b app-ai/basalt/files`
  < 50 KiB; шаги повторены вручную на хосте. *2026-12-24: текст написан, `du -b files/` = 6125 Б;
  ручное повторение шагов запуска (serve/doctor с реальной моделью) — после merge на хосте,
  доктрина no-merge merge не выполняет (заметка в отчёте).*
- [x] 5.3 `README.md` оверлея: строка `app-ai/basalt` в таблицу пакетов (правило проекта об
  отслеживании README).

## 6. Проверка валидности (скилл build-package, рецепты по пути)

- [x] 6.1 Digest Manifest'ов и `pkgcheck scan app-ai/basalt profiles/` — без ERROR
  (by-design/preexisting findings — как есть, в отчёт). *2026-12-24: Manifest'ы сгенерированы;
  pkgcheck RC=0, остатки by-design: `NonsolvableDepsInDev` (musl dev-профиль, toolkit без musl
  ключей — by design) и `PythonCompatUpdate` python3_15 (апстрим пинит `<3.15`; тот же остаток,
  что у strata/maya). Повтор после раздела 7 — чисто (те же остатки).*
- [x] 6.2 Полный `emerge --buildpkgonly app-ai/basalt` со всеми 11 моделями (явное разрешение
  пользователя на тяжёлую CUDA-сборку дано 24.12.2026, D8); binpkg в PKGDIR, без merge.
  *2026-12-24: три полных прогона RC=0 (второй — после правок src_install: wrapper в `/usr/bin`
  через dobin, исключён `data/min-driver.txt`; третий — финальный, со скриптами/юнитом/маркером
  + acct-user/acct-group/basalt; binpkg app-ai/basalt-0.11.0.tbz2 119 МБ, QA Notice нет).*
- [x] 6.3 Инспекция бинарного пакета: сверка состава установки со спек-дельтой
  `specs/basalt-packaging/spec.md` (состав `/opt/basalt`, отсутствие GPU-библиотек в дереве,
  symlink `.venv/bin/python`, wrapper в `/usr/bin`). *2026-12-24: выполнено по обоим binpkg;
  расхождения (dosbin→sbin, min-driver.txt) исправлены в эбилде и подтверждены повторной
  инспекцией; stripped-бинарник из binpkg печатает `v0.11.0`.*

## 7. Управление моделями: скрипты, юнит, acct-пакеты (расширение scope, 24.12)

Решения пользователя: «конфиги для разных моделей должны быть независимы» + «скрипты + юнит»
(D5 ревизия, D9–D12). Каталог — `docs/models/models.json` установленного дерева.

- [x] 7.1 `acct-group/basalt` + `acct-user/basalt` (по образцу `acct-*/strata`: `ACCT_*_ID=-1`,
  home `/var/lib/basalt`, shell `nologin`; группы — без video/render: comment в ebuild — это
  DRI/ROCm-группы, basalt NVIDIA-only, /dev/nvidia* world-accessible); Manifest'ы;
  `pkgcheck scan acct-group/basalt acct-user/basalt` — чисто. *2026-12-24: выполнено.*
- [x] 7.2 `files/basalt-catalog` (python3, stdlib json): чтение `/opt/basalt/docs/models/models.json`
  (`BASEALT_CODE` — хук тестов), статическая таблица id→архитектура (14 строк, источник —
  `docs/models/index.md` «Architecture id») со сверкой id против каталога (расхождение →
  stderr-предупреждение), маркер built — `/usr/lib/basalt/built-models` (`BASEALT_BUILT` — хук);
  подкоманды `models [filter]`, `show <id>`, `packs <id>`, `arch <id>`, `slug <id>`,
  `repo <id>`, `id <slug>` (обратный); slug — нижний регистр, `.`/`_`/пробел → `-`.
  *2026-12-24: выполнено; протестирован на реальном models.json из probe-дерева (все
  подкоманды, filter, неизвестный id → RC=2).*
- [x] 7.3 `files/basalt-list-available` (таблица: id, slug, type, BUILT, packs, successor,
  INSTALLED-отметка из `/var/lib/basalt`), `files/basalt-models-inspect <id>` (каталог +
  локальное состояние), `files/basalt-list-installed` (slug, порт из daemon.conf, pack+размер,
  `systemctl is-active`), `files/basalt-rm-model <id>` (отказ активному юниту без `--force`,
  удаление `/var/lib/basalt/<id>` + `/etc/basalt/<id>`, напоминание про `disable`),
  `files/basalt-download-model [-y] <id> [--pack FILE]` (гейт built до создания каталогов;
  curl `-L --fail -C -` с `resolve/main`, `.part`→rename; HF_TOKEN из daemon.conf/окружения;
  run-конфиг v2 из `recommend`; daemon.conf — heredoc-генерация по образцу maya с
  `openssl rand` API key, 0640 root:basalt; root-only; resume; идемпотентный повтор при
  готовом pack). *2026-12-24: выполнено; протестированы все пути отказов (неизвестный id,
  no-pack GLM, built=no, несколько pack без --pack, неверный --pack, уже установлен,
  не-root rm) и жизненный цикл фейкового инстанса (list-installed/inspect/rm); bash -n и
  py_compile чисты; реальный HF-запрос не гонялся (десятки ГБ — доктрина no-merge).*
- [x] 7.4 `files/basalt.template.service` (по образцу strata/maya: `User=basalt`,
  `EnvironmentFile=/etc/basalt/%i/daemon.conf`, `ExecStart=/usr/bin/basalt serve --config
  /var/lib/basalt/%i/basalt-%i.json --host/--port/--api-key`, sandboxing, `OOMPolicy=stop`,
  `[Install] WantedBy=multi-user.target`) — env-шаблон отдельным файлом не нужен: daemon.conf
  генерирует download-model (образец maya, с API key); `systemd_newunit` в эбилд;
  `acct-user/basalt`+`acct-group/basalt` в RDEPEND; маркер `/usr/lib/basalt/built-models`
  из списка USE-моделей в `src_install` (общая функция `basalt_models_enabled` с
  src_configure); скрипты `doexe` в `/usr/bin`, каталог-хелпер в `/usr/lib/basalt`.
  *2026-12-24: выполнено; `systemd-analyze verify` — единственное замечание
  «/usr/bin/basalt is not executable» (среда: бинарник не смержен на этом хосте —
  проверка на живом дереве была бы после merge).*
- [x] 7.5 `files/README.gentoo`: разделы Layout и Serving переписаны под инстанс-модель
  (три шага list-available → download-model → `systemctl enable --now basalt@<slug>`,
  независимые конфиги инстансов, порт/ключ, manual-запуск без юнита); License note —
  `bindist mirror`. Проверка: `du -b -c app-ai/basalt/files/*` = 39158 Б < 51200.
  *2026-12-24: выполнено; ручное повторение шагов запуска с реальной моделью — после merge
  на хосте (доктрина no-merge).*
- [x] 7.6 Проверка скриптов без merge: `BASEALT_CODE`/`BASEALT_BUILT` на распакованном
  binpkg-дереве (`/tmp/opencode/binpkg-inspect/...`): list-available (полный + фильтр +
  пустой), models-inspect, catalog `arch`/`slug`/`id`, download-model — отказ для
  незакомпилированной архитектуры и для неверного id (без создания каталогов; сам HF-запрос
  не гоняется — десятки ГБ, доктрина no-merge/решение пользователя); `bash -n` всех скриптов;
  `systemd-analyze verify` юнита; повторный pkgcheck + buildpkgonly + инспекция (6.1–6.3).
  *2026-12-24: выполнено в два прохода — на binpkg-дереве до скриптов (отказы: неизвестный id,
  no-pack, built=no, несколько pack без --pack, неверный --pack, уже установлен, не-root rm;
  жизненный цикл фейкового инстанса list-installed/inspect/rm) и на ФИНАЛЬНОМ binpkg
  (все 14 записей BUILT=yes по маркеру из пакета, list-installed пусто, download просит
  --pack, inspect по точному id; partial-name отклоняется с подсказкой). Временные каталоги
  инспекции убраны.*

## 8. Правки по ревью (24.12, два subagent-ревью: portage-сторона и скрипты)

- [x] 8.1 MAJOR (portage): доступ сервиса к GPU — на штатном NVIDIA-стеке `/dev/nvidia*`
  это `0660 root:video` (проверено на хосте): `ACCT_USER_GROUPS=( basalt video )`,
  `SupplementaryGroups=video` в юните, комментарий в acct-user переписан (render —
  DRI/ROCm-группа, basalt не использует).
- [x] 8.2 MAJOR (portage): `pkg_postinst` — guarded `systemctl daemon-reload` +
  `systemd_update_catalog` + трёхшаговый elog-гайд (паттерн strata/maya): менеджер
  systemd видит юнит-файл сразу после merge.
- [x] 8.3 MAJOR (скрипты): `basalt-list-installed`/`basalt-models-inspect` не падают под
  `set -euo pipefail` на нечитаемом каталоге инстанса (0750 basalt:basalt) — guard
  читаемости (`-r`), честные `?`/`-`/`unreadable` вне root/группы; INSTALLED-колонка
  `basalt-list-available` — `?` для нечитаемого; usage трёх скриптов поправлен.
- [x] 8.4 MAJOR (скрипты): `basalt-models-inspect` печатает `catalog.packfile=` строки
  (имена pack'ов обещаны usage `basalt-download-model` и требуются спекой).
- [x] 8.5 MINOR/NIT: единое сообщение пустого фильтра (`2>/dev/null` у каталога);
  `basalt-catalog --help` работает без установленного каталога (help до загрузки);
  README.gentoo Layout — `<slug>`; приоритет токена download-model — файл перед
  окружением (домашняя конвенция); `instance.unit` с дефолтом `-`; пропуск пустых TSV-строк;
  design D2/D11/D12 приведены в соответствие с реализацией (права инстанса basalt:basalt,
  порт не в run-конфиге, без «отказа world-readable»); proposal — убран «env-шаблон»,
  `<id>`→`<slug>`; tasks 4.1/4.2 закрыты. NIT-и оставлены как есть: `>=...-13` вместо
  `-13.0.2` (стиль maya, апстрим охраняет сам), `Documentation=` URL (строк homepages),
  формулировка EnvironmentFile-комментария юнита (дословно дом-стиль), `read -rp` без
  EOF-защиты (дом-паттерн maya/strata).
- [x] 8.6 Перепроверка после правок: Manifest'ы, pkgcheck, `bash -n`/py_compile,
  песочные прогоны (EACCES-сценарий, packfile-строки, help без каталога), пересборка
  `buildpkgonly` (изменились unit/ebuild/acct-user) и инспекция binpkg.
  *2026-12-24: выполнено — pkgcheck RC=0 (новых findings нет), openspec validate ✓;
  песочно: EACCES-каталог инстанса деградирует честно (`?`/`unreadable`, RC=0), packfile-
  строки на месте (попутно пойманный и исправленный баг: `${id}` без извлечения в inspect),
  help без каталога RC=0, фильтр — одно сообщение; полная пересборка RC=0 (binpkg
  17:36/17:45), инспекция: юнит с `SupplementaryGroups=video`, скрипты с правками,
  VDB app-ai содержит pkg_postinst/daemon-reload, VDB acct-user — `ACCT_USER_GROUPS=
  ( basalt video )`. Временные каталоги убраны.*

## Workflow follow-up

- [ ] 9.1 Архивация change'а после review пользователя (`openspec archive add-basalt-ebuild`;
  lifecycle-хук `openspec/config.yaml` — commit+push после архивации).