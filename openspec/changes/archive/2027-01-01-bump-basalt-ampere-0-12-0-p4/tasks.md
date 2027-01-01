# Tasks

Разведка выполнена до оформления change'а (тарбол `v0.12.0-ampere.4` скачан:
`/tmp/opencode/basalt-ampere-0.12.0_p4.tar.gz`, 19 567 842 Б, sha256
`b457730435f0edec2db6e934be34636e9bbc88377257a924c4c085ad43392840`): layout сверен
с путями эбилда пофайлово (proposal, «Что изменилось на апстриме»), расхождений нет;
`pyproject.toml`, `uv.lock`, `cmake/models.cmake`, `data/min-driver.txt`,
`docs/models/models.json`, `tools/package_release.py` — без diff между тегами.

design.md намеренно пропущен: рутинный bump, кросс-катинговых изменений, новых
зависимостей и миграционных развилок нет (единственные новые файлы апстрима —
C++-исходники новых ядер и web-only контент `docs/`, входящий в релизный архив).

Тяжёлая CUDA-сборка (10 моделей sm_86, десятки минут) — **разрешена оператором**
(чекпоинт bump'а 01.01.2027); гейт SKILL build-package §3 пройден. Merge на хост —
никогда (доктрина no-merge).

## 1. Дистрибутив

- [x] 1.1 Положить distfile `basalt-ampere-0.12.0_p4.tar.gz` в DISTDIR
      (путь — по make.conf хоста; на bump'е 0.12.0_p3 это
      `/storage/ceph/gentoo/distfiles/distfiles/`, владелец portage:portage):
      копия уже скачана в разведке — положить её, не перекачивать (fetch —
      только под sudo).
      Проверка: sha256 копии в DISTDIR =
      `b457730435f0edec2db6e934be34636e9bbc88377257a924c4c085ad43392840`,
      размер 19 567 842 Б, владелец portage:portage (root-файлов не остаётся).
      (Сделано 01.01: копия положена в
      `/storage/ceph/gentoo/distfiles/distfiles/`, sha256 и размер сверены;
      владелец выставлен `chown portage:portage` — `sudo cp` оставил root,
      как и на bump'е 0.12.0_p3.)

## 2. Эбилд

- [x] 2.1 `cp app-ai/basalt-ampere/basalt-ampere-0.12.0_p3.ebuild app-ai/basalt-ampere/basalt-ampere-0.12.0_p4.ebuild`
      — содержимое не правится: PV/SRC_URI/S производны от
      `MY_FORK_PV="${PV/_p/-ampere.}"` (0.12.0_p4 → `v0.12.0-ampere.4` →
      `Basalt-Ampere-0.12.0-ampere.4`).
      Проверка: `diff` против 0.12.0_p3 пуст; `bash -n` ok; строк > 120 колонок нет.
      (Сделано 01.01: `diff` пуст, `bash -n` ok; EBUILD-хеш Manifest
      0.12.0_p4 совпал с 0.12.0_p3 (7e151802562c…) — побайтовая копия,
      как на bump'ах 0.11.0_p4 и 0.12.0_p3.)
- [x] 2.2 `basalt-ampere-0.11.0_p4.ebuild` УДАЛЯЕТСЯ (правило оверлея — ровно
      одна предыдущая версия: рядом с 0.12.0_p4 остаётся только 0.12.0_p3;
      откат `emerge =app-ai/basalt-ampere-0.12.0_p3`). Прецедент: на bump'е
      0.12.0_p3 удалён 0.10.0_p2.
      Проверка: `ls app-ai/basalt-ampere/*.ebuild` — ровно два файла
      (`0.12.0_p3`, `0.12.0_p4`).
      (Сделано 01.01: `git rm`; в каталоге ровно
      `basalt-ampere-{0.12.0_p3,0.12.0_p4}.ebuild`.)

## 3. OpenSpec

- [x] 3.1 `openspec validate bump-basalt-ampere-0-12-0-p4 --strict` — без ошибок.
      (Сделано 01.01: «Change 'bump-basalt-ampere-0-12-0-p4' is valid» —
      с первого прогона.)

## 4. Проверка валидности (рецепты build-package по пути:
##     ../../build-package/references/recipes.md)

Факты машины (актуализированы на bump'е 0.12.0_p3, 31.12.2026): DISTDIR
`/storage/ceph/gentoo/distfiles/distfiles`, PKGDIR
`/storage/ceph/gentoo/distfiles/binpackages`, PORTAGE_TMPDIR
`/storage/hdd/tmp`. Нюанс хоста: `/etc/portage/package.accept_keywords` НЕ
содержит записи `app-ai/basalt-ampere` (пакет никогда не ставился на хост) →
для проверок `ACCEPT_KEYWORDS="~amd64"` передаётся в командной строке emerge;
сборка идёт из рабочего дерева → `PORTDIR_OVERLAY=<рабочее дерево>`.

- [x] 4.1 Digest Manifest: `sudo ebuild app-ai/basalt-ampere/basalt-ampere-0.12.0_p4.ebuild clean manifest`
      (новый distfile — fetch под sudo; distfile уже лежит в DISTDIR по п. 1.1).
      Ожидаемый diff Manifest: +DIST `basalt-ampere-0.12.0_p4.tar.gz`,
      +EBUILD `basalt-ampere-0.12.0_p4.ebuild`, исчезают записи `0.11.0_p4`
      (ebuild удалён), AUX/MISC-записи не меняются (files/ не тронут).
      Идемпотентность: повторный прогон и
      `git status --porcelain app-ai/basalt-ampere/Manifest` — только ожидаемые записи.
      (Сделано 01.01: rc 0; в diff Manifest — +DIST `basalt-ampere-0.12.0_p4.tar.gz`
      (19 567 842 Б), +EBUILD `basalt-ampere-0.12.0_p4.ebuild` (хеши совпали с
      0.12.0_p3 — побайтовая копия), −DIST/−EBUILD `0.11.0_p4`; AUX/MISC-записи
      не изменились (files/ не тронут). Идемпотентность: повторный прогон —
      diff побайгово тот же.)
- [x] 4.2 `sudo pkgcheck scan app-ai/basalt-ampere` — by-design findings как есть
      (`RedundantVersion` — правило «Оверлей хранит ebuild предыдущей версии»;
      preexisting `NonsolvableDepsInDev` cuda-toolkit и `PythonCompatUpdate
      python3_15` — как есть, без «чинения»). Новых findings у 0.12.0_p4 нет.
      (Сделано 01.01: rc 0; `RedundantVersion` 0.12.0_p3 (by-design — overshadows
      0.12.0_p4; на bump'е 0.12.0_p3 аналогичный finding был на 0.11.0_p4),
      `NonsolvableDepsInDev` cuda-toolkit на musl dev profile и `PythonCompatUpdate
      python3_15` — у обеих версий одинаково (ebuild побайтовая копия;
      python3_15 не принимается: потолок апстрима <3.15). Новых findings нет.)
- [x] 4.3 Оценка объёма: `emerge --color=n --pretend --buildpkgonly app-ai/basalt-ampere`
      — в разрешении только целевой пакет (зависимости смержены) либо fallback §4
      SKILL build-package (статика + `ebuild … clean unpack`, пометка в отчёт;
      зависимости на хост по собственной инициативе НЕ ставятся).
      USE: 10 модельных флагов + ffmpeg (profiles/package.use оверлея),
      PYTHON_SINGLE_TARGET=python3_13.
      (Сделано 01.01: в разрешении только `app-ai/basalt-ampere-0.12.0_p4` —
      зависимости смержены, fallback не потребовался. USE: 10 модельных флагов
      + ffmpeg, `-qwen35moe` (дефолт package.use), PYTHON_SINGLE_TARGET=
      python3_13. Потребовались `PORTDIR_OVERLAY=<рабочее дерево>` и
      `ACCEPT_KEYWORDS="~amd64"` (нюанс хоста — см. шапку); предупреждение о
      дублях пакетов рабочего дерева и установленного клона — штатное.)
- [x] 4.4 Тяжёлая сборка (гейт пройден — см. шапку):
      `sudo PORTDIR_OVERLAY=<рабочее дерево> ACCEPT_KEYWORDS="~amd64" emerge --color=n --buildpkgonly app-ai/basalt-ampere`
      — binpkg `basalt-ampere-0.12.0_p4.tbz2` в PKGDIR, merge НЕ выполняется.
      Проверка: rc 0; в логе 10 моделей (`-DBASALT_MODEL_QWEN35MOE` НЕ включена),
      `BASALT_CUDA_CC=86`, ошибок нет; в VDB хоста нет basalt-ampere (no-merge).
      (Сделано 01.01: rc 0; в логе компиляции 10 моделей
      (`-DBASALT_MODEL_{DEEPSEEK41,ERNIE55,GEMMA4,GLM5NEXT,HY4FLASH,INKLING2,
      MISTRAL5,MUSEGLIMMER,QWEN35,QWEN4EXP}=1`, QWEN35MOE отсутствует),
      `BASALT_CUDA_CC=86`; binpkg
      `basalt-ampere-0.12.0_p4.tbz2` (82 445 486 Б) в PKGDIR
      `/storage/ceph/gentoo/distfiles/binpackages/app-ai/`. Merge НЕ выполнялся:
      в VDB хоста нет basalt-ampere (есть только basalt-0.11.0 — app-ai/basalt).)
- [x] 4.5 Инспекция binpkg со сверкой состава со спек-требованием
      «Дерево ставится в /opt/basalt-ampere в layout релиза» и сценарием
      «Состав устанавливаемых файлов»: `bin/` — четыре исполняемых
      (`basalt`, `basalt-bench`, `basalt-device`, `basalt-vision`); `serve/` без
      `tests/`; `data/` без `min-driver.txt`; три файла `tools/` (+ `tools/migrations/`);
      `docs/` без `img/community/assets`; `pyproject.toml`, `uv.lock`, `LICENSE`,
      `THIRD_PARTY_LICENSES`, `README.md`; symlink `.venv/bin/python`;
      `/usr/bin/basalt-ampere` + пять `basalt-ampere-*`;
      `/usr/lib/basalt-ampere/{basalt-catalog,built-models}` (built-models — 10 строк,
      БЕЗ qwen35moe — дефолт package.use); юнит `basalt-ampere@.service`;
      keepdir `/var/lib/basalt-ampere` (basalt:basalt 0750); GPU-библиотек в дереве
      нет (`libcudart*`/`libcublas*` отсутствуют). Временный каталог инспекции
      убрать после проверки.
      (Сделано 01.01: распаковка в `/tmp/opencode/binpkg-inspect/0.12.0_p4/` —
      470 записей. Состав полностью соответствует требованию «Состав
      устанавливаемых файлов»: `bin/` — четыре исполняемых (`basalt` 189 МБ —
      статический cudart + 10 моделей, `basalt-bench` 989 КБ, `basalt-device`
      1.0 МБ, `basalt-vision` 2.0 МБ); `serve/` без `tests/`; `data/` без
      `min-driver.txt`; три файла `tools/` (+ `tools/migrations/config_v1_to_v2.py`);
      `docs/` без img/community/assets, новые web-каталоги релиза на месте
      (`ampere-community/`, `bench/fonts/`, `index.html`, `precision/` —
      SKIP_DIRS апстрима их не исключает, см. proposal); `pyproject.toml`,
      `uv.lock`, `LICENSE`, `THIRD_PARTY_LICENSES`, `README.md`;
      `.venv/bin/python -> ../../../../usr/bin/python3.13` (относительный);
      `/usr/bin` — wrapper + пять `basalt-ampere-*`;
      `/usr/lib/basalt-ampere` — `basalt-catalog` + `built-models` (10 строк
      в порядке апстрима, БЕЗ qwen35moe — дефолт package.use применён); юнит
      `usr/lib/systemd/system/basalt-ampere@.service`; keepdir
      `/var/lib/basalt-ampere` (0750) на месте; `libcudart*`/`libcublas*` в
      дереве ОТСУТСТВУЮТ (рантайм-требование выполнено). Временный каталог
      инспекции убран.)

## 5. Follow-up (за пользователем)

- [ ] 5.1 Установка на хост: `emerge app-ai/basalt-ampere` (решение пользователя;
      доктрина no-merge — скилл/агент не выполняет).
- [ ] 5.2 Коммит оверлея (push — по решению пользователя); после архивации
      change'а — commit+push по lifecycle-хуку `openspec/config.yaml`.
- [ ] 5.3 Архивация после review: `openspec archive bump-basalt-ampere-0-12-0-p4`
      (спек-дельта синкается в `openspec/specs/basalt-ampere-packaging/spec.md`).