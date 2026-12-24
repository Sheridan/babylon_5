# Tasks

## 1. Probe-сборка апстрима (ветка WRITE, до эбилда)

- [x] 1.1 Probe-сборка `v0.10.0-ampere.2` вне portage в `/tmp/opencode/ampere-probe/`:
  `cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DBASALT_PYTHON_ENV=OFF -DBASALT_MODELS=qwen4exp
  -DBASALT_BIN_DIR=$PWD/build/bin -DCMAKE_CUDA_ARCHITECTURES=86` с `CC`/`CXX`=слот gcc ≤ ceiling
  из `crt/host_config.h` тулкита (D6, D10); `cmake --build build`. Проверка: configure прошёл
  без загрузки uv (`BASALT_PYTHON_ENV=OFF`), в выводе — `basalt: CUDA arch 86` и
  `basalt: models qwen4exp`; собраны `bin/basalt`, `bin/basalt-bench`, `bin/basalt-device`,
  `bin/basalt-vision`. Провал — report пользователю с вариантами, эбилд не писать (SKILL
  add-package §9). *2026-12-24: выполнено — configure RC=0 (`CUDA arch 86`, `models qwen4exp`,
  uv не загружался), build RC=0 (505 целей, gcc-16 при ceiling 16); все четыре бинарника в
  `build/bin/`; `basalt --version` → `v0.10.0`.*

## 2. Ebuild: скелет и метаданные

- [x] 2.1 Создать `app-ai/basalt-ampere/basalt-ampere-0.10.0_p2.ebuild`: EAPI=8,
  `PYTHON_COMPAT=( python3_{13..14} )`, inherit `cmake python-single-r1 systemd`;
  маппинг PV↔тег одной подстановкой `${PV/_p/-ampere.}` (D2) в `SRC_URI`
  (`https://github.com/dunkman/Basalt-Ampere/archive/refs/tags/v${PV/_p/-ampere.}.tar.gz
  -> ${P}.tar.gz`) и `S="${WORKDIR}/Basalt-Ampere-${PV/_p/-ampere.}"`;
  `HOMEPAGE="https://github.com/dunkman/Basalt-Ampere"`; `LICENSE="MIT NVIDIA-CUDA"` (D7),
  `SLOT="0"`, `KEYWORDS="~amd64"`, `RESTRICT="bindist mirror"`;
  `IUSE` — 11 модельных флагов + `ffmpeg` (без peer-флагов, D4/D5);
  `BASALT_MODELS_ALL` — те же 11 id; DEPEND (`${PYTHON_DEPS}`,
  `>=dev-util/nvidia-cuda-toolkit-13`, `sys-devel/gcc`, `acct-user/basalt`, `acct-group/basalt`
  — инвариант fowners, D3); RDEPEND (`${PYTHON_DEPS}`, python-пакеты из `::gentoo` через
  `python_gen_cond_dep` — 9 из `pyproject.toml` форка, `>=dev-util/nvidia-cuda-toolkit-13`,
  `acct-user/basalt`, `acct-group/basalt`, `ffmpeg? ( media-video/ffmpeg )`);
  `REQUIRED_USE="${PYTHON_REQUIRED_USE}"`. Проверка: `ebuild … clean manifest` и `pkgcheck scan`
  без ERROR (рецепты — `../../build-package/references/recipes.md`). *2026-12-24: выполнено;
  первый прогон manifest упал на комментарии внутри строки DEPEND (Invalid atom `#`) —
  комментарий вынесен; Manifest сгенерирован (distfile 16265351 Б, blake2b совпадает с копией
  разведки); pkgcheck RC=0, by-design-остатки те же, что у `app-ai/basalt`:
  `NonsolvableDepsInDev` (musl dev-профиль — toolkit без musl-ключей) и `PythonCompatUpdate`
  python3_15 (форк пинит `<3.15`).*
- [x] 2.2 `metadata.xml`: longdescription (форк Basalt под NVIDIA Ampere sm_86, параллельная
  установка с `app-ai/basalt`), `<remote-id type="github">dunkman/Basalt-Ampere</remote-id>`,
  `<use>`-описания всех 12 флагов (11 моделей + `ffmpeg`; peer-флагов нет), согласованных с
  `profiles/use.local.desc`. *2026-12-24: выполнено.*

## 3. Сборка

- [x] 3.1 `src_configure`: список включённых модельных флагов в `-DBASALT_MODELS=` (join через
  точку с запятой явным циклом — прецедент basalt tasks 3.1; если выключены все — die с текстом
  про `profiles/package.use`, D5); `-DBASALT_PYTHON_ENV=OFF`, `-DBASALT_BIN_DIR="${BUILD_DIR}/bin"`,
  `-DCMAKE_CUDA_ARCHITECTURES=86` (D4); `BASALT_CUDA_RUNPATH` не передаётся (дефолт ON, D4).
  Проверка: в configure-логе `basalt: models …` совпадает с USE, `basalt: CUDA arch 86`.
  *2026-12-24: реализовано; probe-сборка подтвердила `CUDA arch 86` и список моделей в
  configure-выводе; полный набор USE-флагов — по Inspection binpkg (7.3) и логу buildpkgonly (7.2).*
- [x] 3.2 GCC: baseline ≥ 13 (проверку выполняет сам апстрим), host-проход nvcc ≤ ceiling из
  `crt/host_config.h` установленного тулкита; выбор последнего слота `gcc-${CHOST}` ≤ ceiling,
  переопределение `BASALT_CUDA_HOST_GCC`, die при отсутствии слота (D6 — компактный перенос
  механизма `app-ai/basalt`); `CMAKE_CUDA_HOST_COMPILER` — тот же слот. Проверка: на хосте
  (gcc 16, CUDA 13.5 ceiling 16) сборка идёт gcc-16; `BASALT_CUDA_HOST_GCC=99` → die.
  *2026-12-24: реализовано (механизм дословно из `app-ai/basalt`, там же проверен); на хосте
  ceiling 16, слоты 14/15/16 → gcc-16; probe-сборка шла с gcc-16.*

## 4. Установка

- [x] 4.1 `src_install` дерева `/opt/basalt-ampere` по составу `tools/package_release.py` форка
  (побайтово идентичен апстриму 0.10.0): `bin/{basalt,basalt-bench,basalt-device,basalt-vision}`
  (0755), `serve/` (без `tests/`), `data/{profiles,draft-vocab,bench}` + `data/flags.toml`
  (без `min-driver.txt`), `tools/{tokenizer.py,model_file.py,migrations/config_v1_to_v2.py}`,
  `docs/` (без `img/community/assets`), `pyproject.toml`, `uv.lock`, `LICENSE`,
  `THIRD_PARTY_LICENSES`, `README.md`; `__pycache__` вычистить; `dodoc files/README.gentoo`;
  лицензии в `/usr/share/licenses/${PF}`. Проверка: `find ${ED}/opt/basalt-ampere -name
  'libcublas*' -o -name 'libcudart*'` пусто; sibling-layout `bin/`+`serve/`+`data/` на месте.
  *2026-12-24: src_install реализован; проверка — по инспекции binpkg (7.3).*
- [x] 4.2 Каталог state и интерпретатор: `/var/lib/basalt-ampere` — `fowners basalt:basalt`,
  `fperms 0750` (D3); symlink `/opt/basalt-ampere/.venv/bin/python` → `${EPREFIX}/usr/bin/${EPYTHON}`
  (относительный, как у basalt — pkgcheck запрещает абсолютный); wrapper `/usr/bin/basalt-ampere`
  (exec бинарника дерева, конвенция strata/basalt). Проверка: `readlink` symlink'а указывает на
  системный интерпретатор; wrapper повторяет форму basalt. *2026-12-24: реализовано
  (keepdir + fowners + fperms; acct-user/basalt и acct-group/basalt на хосте уже смержены —
  uid/gid 995/994); проверка symlink/wrapper — по инспекции binpkg (7.3).*
- [x] 4.3 Маркер скомпилированных архитектур: `/usr/lib/basalt-ampere/built-models` — список
  включённых USE-флагов в порядке `BASALT_MODELS_ALL` (пишет эбилд при merge, D8);
  `systemd_newunit files/basalt-ampere.template.service basalt-ampere@.service`.
  *2026-12-24: реализовано; проверка — по инспекции binpkg (7.3).*

## 5. Скрипты управления и юнит (адаптация копий `app-ai/basalt/files/`)

- [x] 5.1 Скопировать и адаптировать (`basalt-*` → `basalt-ampere-*`, дефолты путей:
  `/opt/basalt-ampere`, `/usr/lib/basalt-ampere/{basalt-catalog,built-models}`,
  `/var/lib/basalt-ampere`, `/etc/basalt-ampere`; env-хуки `BASEALT_*` сохранить; имя run-конфига
  инстанса `basalt-<slug>.json` — в разделённых каталогах, D8): `basalt-catalog` (таблица id→арх
  без изменений — 14 id форка идентичны, сверено), `basalt-ampere-list-available`,
  `basalt-ampere-download-model`, `basalt-ampere-list-installed`, `basalt-ampere-models-inspect`,
  `basalt-ampere-rm-model`; установить в `/usr/bin` (кроме хелпера — `/usr/lib/basalt-ampere`).
  Проверка: `python3 -m py_compile` всех скриптов; `basalt-ampere-list-available` на дереве
  probe-сборки печатает 14 записей (BUILT по маркеру). *2026-12-24: выполнено. По ходу
  обнаружено расхождение схемы каталога (D12): каталог форка (база 0.10.0) не несёт поля
  `packs` — `basalt-catalog` печатает `-` в колонке PACKS при отсутствии поля, а
  `basalt-ampere-download-model` перечисляет `*.basalt`-файлы репозитория через tree API хаба
  (тот же хост/токен, сортировка от меньшего к большему); явный `--pack` принимается и при
  сбое перечисления. Проверено: `bash -n`/`py_compile` чисто; list-available — полный набор
  (14 записей, BUILT yes) и урезанный маркер (deepseek41 → BUILT no); перечисление
  Qwen4-35B-A3B-Basalt → NVFP4/MXFP8 (от меньшего к большему); гейт BUILT срабатывает до
  перечисления (DeepSeek при выключенном флаге → отказ RC=1); GLM-5.3-Flash (без репозитория)
  отклоняется; `--pack No-Such.basalt` → «not a published pack»; models-inspect печатает
  `catalog.packs=-` и секцию инстанса.*
- [x] 5.2 `files/basalt-ampere.template.service`: копия `basalt.template.service` с заменами D9
  (`Description`, `ExecStart=/usr/bin/basalt-ampere serve --config
  /var/lib/basalt-ampere/%i/basalt-%i.json …`, `Environment=HOME=/var/lib/basalt-ampere`,
  `EnvironmentFile=/etc/basalt-ampere/%i/daemon.conf`, `ReadWritePaths=/var/lib/basalt-ampere`);
  `User=basalt`/`Group=basalt`/`SupplementaryGroups=video` и sandboxing — без изменений.
  Проверка: `systemd-analyze verify` на шаблоне (или ручная сверка с юнитом basalt).
  *2026-12-24: выполнено; `systemd-analyze verify` — единственная заметка «wrapper
  /usr/bin/basalt-ampere is not executable» (ожидаемо до merge), rc=0.*

## 6. Profiles и документация

- [x] 6.1 `profiles/package.use`: `app-ai/basalt-ampere qwen4exp deepseek41 qwen35 qwen35moe
  hy4flash inkling2 ernie55 gemma4 glm5next mistral5 museglimmer` (комментарий по образцу
  записи basalt); `profiles/use.local.desc`: 12 записей (11 моделей + `ffmpeg`, согласованы с
  metadata.xml). Проверка: `pkgcheck scan profiles/` без ошибок; grep-контроль совпадения.
  *2026-12-24: выполнено; `pkgcheck scan profiles/` — только preexisting `UnknownCategoryDirs`
  (openspec/ — не категория пакета, есть и до change'а).*
- [x] 6.2 `files/README.gentoo`: состав пакета и почему параллельно с `app-ai/basalt` (D1),
  layout `/opt/basalt-ampere`, запуск (`basalt-ampere serve --config`, скачивание pack'ов с HF —
  на хосте), требования (GPU Ampere sm_86 / RTX 30-series, Ada sm_89 — по README форка;
  драйвер ≥ R580, glibc ≥ 2.38 как у релизов апстрима), урезание моделей через package.use,
  ffmpeg, overrides сборки (`BASALT_CUDA_HOST_GCC`), отличие от `app-ai/basalt` (архитектура,
  пути, state). Проверка: `du -b app-ai/basalt-ampere/files` < 50 KiB. *2026-12-24: текст
  написан (incl. примечание про имена pack'ов вне каталога — D12); `du -b files/` = 47082 Б
  (после правок по ревью, см. раздел 8).*
- [x] 6.3 `README.md` оверлея: строка `app-ai/basalt-ampere` в таблицу пакетов (правило проекта
  об отслеживании README). *2026-12-24: выполнено; попутно в строке acct-user/acct-group
  добавлен пропущенный `basalt` (preexisting-неточность).*

## 7. Проверка валидности (скилл build-package, рецепты по пути)

- [x] 7.1 Digest Manifest'а и `pkgcheck scan app-ai/basalt-ampere profiles/` — без ERROR
  (by-design/preexisting findings — как есть, в отчёт). *2026-12-24: Manifest перегенерирован
  после правок (DEPEND-комментарий, DESCRIPTION ≤ 80 симв., финальный перевод строки);
  pkgcheck RC=0; остатки by-design: `NonsolvableDepsInDev` (musl) и `PythonCompatUpdate`
  python3_15 — те же, что у `app-ai/basalt`.*
- [x] 7.2 Полный `emerge --buildpkgonly app-ai/basalt-ampere` со всеми 11 моделями (явное
  разрешение пользователя на тяжёлую CUDA-сборку — D11); binpkg в PKGDIR, без merge.
  *2026-12-24: выполнено — RC=0 («Source compiled» → «Completed installing» → «Creating
  binpkg» → «Done»); binpkg `/storage/hdd/portage/packages/app-ai/basalt-ampere-0.10.0_p2.tbz2`
  (99477137 Б); сборка шла из рабочего дерева через `PORTDIR_OVERLAY` (установленный клон
  `/var/db/repos/babylon_5` не модифицировался; push+sync — follow-up пользователя), keyword
  `~amd64` — через переменную окружения `ACCEPT_KEYWORDS` (запись в `package.accept_keywords` —
  решение пользователя); все 11 моделей в compile-командах (`-DBASALT_MODEL_*=1`), gcc-16
  (ceiling 16), RUNPATH `/opt/cuda/lib64` (дефолт ON, D4), cudart статически; build dir 1.2 ГиБ,
  installed tree 258 МиБ; merge не выполнялся; QA Notice в окне install→binpkg нет.*
- [x] 7.3 Инспекция бинарного пакета: сверка состава установки со спекой
  `specs/basalt-ampere-packaging/spec.md` (состав `/opt/basalt-ampere`, отсутствие GPU-библиотек
  в дереве, symlink `.venv/bin/python`, wrapper и инструменты в `/usr/bin`, маркер
  `/usr/lib/basalt-ampere/built-models`, юнит `basalt-ampere@.service`,
  `/var/lib/basalt-ampere` basalt:basalt 0750, отсутствие пересечений путей с `app-ai/basalt`).
  *2026-12-24: выполнено — образ (305 файлов, `/opt/basalt-ampere` 195 МБ) сверен со спекой:
  `bin/` 4×0755 (stripped `basalt --version` → `v0.10.0`), `serve/` без `tests/`, `data/`
  (bench, draft-vocab, flags.toml, profiles) без `min-driver.txt`, `tools/` 3 файла, `docs/` без
  `img/community/assets`, `pyproject.toml`/`uv.lock`/лицензии/README; GPU-библиотек
  (`libcudart*`/`libcublas*`/`*.so*`) в дереве нет; `.venv/bin/python` →
  `../../../../usr/bin/python3.13` (относительный); `/usr/bin`: обёртка `basalt-ampere` +
  5 инструментов; `/usr/lib/basalt-ampere`: `basalt-catalog` (0755) + `built-models`
  (11 архитектур в порядке `BASALT_MODELS_ALL`); юнит `basalt-ampere@.service` (ExecStart/
  User=basalt/Group=basalt/EnvironmentFile/ReadWritePaths — по D9); `/var/lib/basalt-ampere`
  0750 (владельцы basalt:basalt проставляет fowners при merge); лицензии и README.gentoo в
  `/usr/share/{licenses,doc}`; пересечений файлов с `app-ai/basalt-0.11.0` нет (только общие
  родительские каталоги); временный каталог инспекции убран.*
## 8. Правки по ревью (24.12.2026)

Два последовательных ревью подагентами (запрос пользователя): реализация пакета (ebuild,
`files/`, profiles) и артефакты change'а. Итог: 0 critical/major.

- [x] 8.1 Ревью реализации — 1 minor + 6 nit, все исправлены (коммит 2b3abd8): guard `-r`
  для `daemon.conf` в download-model (регрессия переноса токен-блока выше EUID-проверки:
  не-root вне группы basalt получал отказ `sed` под `set -e` вместо штатного must-run-as-root;
  проверено поведением — chmod 000-конф → штатное перечисление pack'ов); нейтральная
  формулировка при пустом (но успешном) перечислении; defensive `e.get("size") or 0` в
  `hf_list_basalt`; комментарий `catalog.packs=-` в models-inspect; `basalt-ampere
  serve/doctor` в README.gentoo и комментарии эбилда; выравнивание колонок elog
  pkg_postinst. Manifest перегенерирован, pkgcheck RC=0 (те же by-design-остатки).
- [x] 8.2 Пересборка после правок скриптов (они входят в установочное дерево): повторный
  `emerge --buildpkgonly` RC=0, QA Notice нет, binpkg 99481452 Б (19:14); финальный образ
  допроверен: состав прежний (305 файлов, `/opt/basalt-ampere` 195 МБ), все правки в нём
  присутствуют (`-r`-guard, формулировки, `or 0`, README).
- [x] 8.3 Ревью артефактов — 2 minor + 3 nit, все исправлены в change'е: D8 про `recommend`
  (хелперы его читают как `kv`/`context` — формулировка противоречила реализации); дефолт
  `BASALT_NVTX` — ON, не OFF (шапка фактов); `Manifest` вынесен из перечисления `files/`
  в Impact; число `du -b files/` обновлено (47082 Б); в D12 добавлено замечание про
  отсутствие `successor` у форка (пометка superseded не печатается, хелперы толерантны).
