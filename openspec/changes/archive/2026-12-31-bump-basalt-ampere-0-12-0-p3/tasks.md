# Tasks

Разведка выполнена до оформления change'а (тарбол `v0.12.0-ampere.3` скачан:
`/tmp/opencode/basalt-ampere-0.12.0_p3.tar.gz`, 17 155 503 Б, sha256
`4b30a987fab03e2857e2928b11569a17fc47cba356c7e749712c05cfffb1e088`): layout сверен
с путями эбилда пофайлово (proposal, «Что изменилось на апстриме»), расхождений нет.
Полное unpack-дерево: `/tmp/opencode/ba012/Basalt-Ampere-0.12.0-ampere.3/`.

design.md намеренно пропущен: рутинный bump, кросс-катинговых изменений, новых
зависимостей и миграционных развилок нет; единственная развилка (дефолт
qwen35moe — следовать дефолту апстрима, выключить в `profiles/package.use`) —
решение оператора на чекпоинте (31.12.2026), зафиксировано в proposal и дельте спек.

Тяжёлая CUDA-сборка (10 моделей sm_86, десятки минут) — **разрешена оператором**
(чекпоинт bump'а 31.12.2026); гейт SKILL build-package §3 пройден. Merge на хост —
никогда (доктрина no-merge).

## 1. Дистрибутив

- [x] 1.1 Положить distfile `basalt-ampere-0.12.0_p3.tar.gz` в DISTDIR
      (путь — по make.conf хоста; на bump'е 0.11.0_p4 это
      `/storage/ceph/gentoo/distfiles/distfiles/`, владелец portage:portage):
      копия уже скачана в разведке — положить её, не перекачивать (fetch —
      только под sudo).
      Проверка: sha256 копии в DISTDIR =
      `4b30a987fab03e2857e2928b11569a17fc47cba356c7e749712c05cfffb1e088`,
      размер 17 155 503 Б, владелец portage:portage (root-файлов не остаётся).
      (Сделано 31.12: копия положена в
      `/storage/ceph/gentoo/distfiles/distfiles/`, sha256 и размер сверены;
      владелец — portage:portage: `sudo cp` оставил root, выставлен `chown` —
      portage существующий файл не перекладывал, в отличие от штатного fetch.)

## 2. Эбилд и документация

- [x] 2.1 `cp app-ai/basalt-ampere/basalt-ampere-0.11.0_p4.ebuild app-ai/basalt-ampere/basalt-ampere-0.12.0_p3.ebuild`
      — содержимое не правится: PV/SRC_URI/S производны от
      `MY_FORK_PV="${PV/_p/-ampere.}"` (0.12.0_p3 → `v0.12.0-ampere.3` →
      `Basalt-Ampere-0.12.0-ampere.3`).
      Проверка: `diff` против 0.11.0_p4 пуст; `bash -n` ok; строк > 120 колонок нет.
      (Сделано 31.12: `diff` пуст, `bash -n` ok; EBUILD-хеши Manifest
      0.11.0_p4 и 0.12.0_p3 совпали — побайтовая копия, как и на bump'е
      0.11.0_p4.)
- [x] 2.2 `basalt-ampere-0.10.0_p2.ebuild` УДАЛЯЕТСЯ (правило оверлея — ровно
      одна предыдущая версия: рядом с 0.12.0_p3 остаётся только 0.11.0_p4;
      откат `emerge =app-ai/basalt-ampere-0.11.0_p4`). На bump'е 0.11.0_p4 он
      сохранялся как единственная предыдущая.
      Проверка: `ls app-ai/basalt-ampere/*.ebuild` — ровно два файла
      (`0.11.0_p4`, `0.12.0_p3`).
      (Сделано 31.12: `git rm`; в каталоге ровно
      `basalt-ampere-{0.11.0_p4,0.12.0_p3}.ebuild`.)
- [x] 2.3 `files/basalt-catalog` — таблица ARCH: добавить запись
      `"Hy4.1-flash": "hy4flash"` (позиция — перед `"Hy4-flash"`, как колонки
      `docs/models/index.md`). Иначе drift-check хелпера выдаст warning, а
      модель получит arch `?` и BUILT `?`.
      Проверка: прогон хелпера по unpack-дереву разведки
      (`BASEALT_CODE=/tmp/opencode/ba012/Basalt-Ampere-0.12.0-ampere.3
      BASEALT_BUILT=<фиктивный маркер> basalt-catalog models`) — без warning'ов
      дрейфа, 15 строк, у всех записей BUILT yes/no (не `?`).
      (Сделано 31.12: запись добавлена (+ комментарий о том, что Hy4.1-flash
      и Hy4-flash делят hy4flash); прогон по каталогу 0.12.0 — rc 0, stderr
      пуст ( дрейф-предупреждений нет), 15 строк, все BUILT yes;
      `arch Hy4.1-flash` → hy4flash, `slug` → hy4-1-flash; Qwen3.6-35B-A3B
      показывает «superseded by Qwen4-35B-A3B», GLM-5.3-Flash — «no published
      pack»/PACKS «-»; `py_compile` ok.)
- [x] 2.4 `files/README.gentoo` — три правки (инвариант «Документация
      согласована с комплектом и обновлением»; формулировки — proposal):
      (а) скобки «upstream base 0.11.0» → 0.12.0 (абзац /var/lib и абзац
      «Serving a model»);
      (б) абзац «Models (USE flags)»: `qwen35moe` deprecated апстримом
      (преемник Qwen4-35B-A3B/`qwen4exp`), дефолт оверлея — 10 флагов, флаг
      доступен для явного включения хостом;
      (в) формулировка про sm_80-архивы релизов обобщается (без привязки к
      `v0.11.0-ampere.4`).
      Проверка: текст не содержит утверждений, противоречащих тарболу
      0.12.0_p3; перенос строк ≤ 78 колонок.
      (Сделано 31.12: 4 правки — /var/lib-абзац (база форка 0.12.0,
      app-ai/basalt 0.11.0), каталог (base 0.12.0), Models (дефолт минус
      qwen35moe, 10 архитектур, явное включение), sm_80-архивы обобщены;
      новых строк > 78 колонок нет (единственная длинная — преедуществующая
      строка 38); `grep 0\.11\.0` — только упоминание app-ai/basalt 0.11.0.)
- [x] 2.5 `profiles/package.use` — строка `app-ai/basalt-ampere`: убрать
      `qwen35moe` из дефолтного набора; комментарий — deprecated апстримом
      (преемник `qwen4exp`), флаг остаётся для явного включения.
      `app-ai/basalt` НЕ меняется (его 0.11.0-база deprecation не несёт).
      Проверка: `grep basalt-ampere profiles/package.use` — 10 флагов;
      синтаксис (пара пакет-флаги) сохранён.
      (Сделано 31.12: 10 флагов в строке; комментарий переписан;
      `app-ai/basalt` не тронут. Подтверждено pretend-разрешением 4.3:
      `-qwen35moe` в USE целевого пакета.)
- [x] 2.6 `metadata.xml` + `profiles/use.local.desc` — описания флагов:
      `hy4flash` → «Hy4-flash и Hy4.1-flash архитектуры» (консистентно с
      `qwen4exp`, покрывающим две записи каталога); `qwen35moe` → отметка
      deprecated (преемник Qwen4-35B-A3B) и выключенности в дефолте оверлея.
      Проверка: описания в обоих файлах согласованы.
      (Сделано 31.12: оба файла обновлены, формулировки совпадают.)

## 3. OpenSpec

- [x] 3.1 `openspec validate bump-basalt-ampere-0-12-0-p3 --strict` — без ошибок.
      (Сделано 31.12: «Change 'bump-basalt-ampere-0-12-0-p3' is valid»; первое
      прогон дало warning >500 символов у требования «Набор моделей» —
      обоснование deprecation перенесено в сценарии, текст сокращён до 498
      символов.)

## 4. Проверка валидности (рецепты build-package по пути:
##     ../../build-package/references/recipes.md)

Факты машины (актуализированы на bump'е 0.11.0_p4, 29.12.2026): DISTDIR
`/storage/ceph/gentoo/distfiles/distfiles`, PKGDIR
`/storage/ceph/gentoo/distfiles/binpackages` (старый PKGDIR
`/storage/hdd/portage/packages` отсутствует), PORTAGE_TMPDIR
`/storage/hdd/tmp`. Нюанс хоста: `/etc/portage/package.accept_keywords` НЕ
содержит записи `app-ai/basalt-ampere` (пакет никогда не ставился на хост) →
для проверок `ACCEPT_KEYWORDS="~amd64"` передаётся в командной строке emerge;
сборка идёт из рабочего дерева → `PORTDIR_OVERLAY=<рабочее дерево>`.

- [x] 4.1 Digest Manifest: `sudo ebuild app-ai/basalt-ampere/basalt-ampere-0.12.0_p3.ebuild clean manifest`
      (новый distfile — fetch под sudo; distfile уже лежит в DISTDIR по п. 1.1).
      Ожидаемый diff Manifest: +DIST `basalt-ampere-0.12.0_p3.tar.gz`,
      +EBUILD `basalt-ampere-0.12.0_p3.ebuild`, исчезают записи `0.10.0_p2`
      (ebuild удалён), обновляются AUX-хеши `README.gentoo` и `basalt-catalog`
      (правка 2.3/2.4 изменила содержимое). Идемпотентность: повторный прогон и
      `git status --porcelain app-ai/basalt-ampere/Manifest` — только ожидаемые
      записи.
      (Сделано 31.12: rc 0; в diff Manifest — +DIST `basalt-ampere-0.12.0_p3.tar.gz`
      (17 155 503 Б), +EBUILD `basalt-ampere-0.12.0_p3.ebuild` (хеши совпали с
      0.11.0_p4 — побайтовая копия), −DIST/−EBUILD `0.10.0_p2`, обновлены AUX
      `README.gentoo` (9404 → 9598 Б) и `basalt-catalog` (8886 → 8958 Б) и MISC
      `metadata.xml` (2424 → 2540 Б); записи 0.11.0_p4 сохранены. Идемпотентность:
      повторный прогон — Manifest побайгово тот же.)
- [x] 4.2 `sudo pkgcheck scan app-ai/basalt-ampere` — by-design findings как есть
      (`RedundantVersion` — правило «Оверлей хранит ebuild предыдущей версии»;
      preexisting `NonsolvableDepsInDev` cuda-toolkit и `PythonCompatUpdate
      python3_15` — как есть, без «чинения»). Новых findings у 0.12.0_p3 нет.
      (Сделано 31.12: rc 0; `RedundantVersion` 0.11.0_p4 (by-design — overshadows
      0.12.0_p3; раньше аналогичный finding был на 0.10.0_p2),
      `NonsolvableDepsInDev` cuda-toolkit на musl dev profile и `PythonCompatUpdate
      python3_15` — у обеих версий одинаково (ebuild побайтовая копия;
      python3_15 не принимается: потолок апстрима <3.15). Новых findings нет.)
- [x] 4.3 Оценка объёма: `emerge --color=n --pretend --buildpkgonly app-ai/basalt-ampere`
      — в разрешении только целевой пакет (зависимости смержены) либо fallback §4
      SKILL build-package (статика + `ebuild … clean unpack`, пометка в отчёт;
      зависимости на хост по собственной инициативе НЕ ставятся).
      USE: 10 модельных флагов + ffmpeg (profiles/package.use оверлея),
      PYTHON_SINGLE_TARGET=python3_13.
      (Сделано 31.12: в разрешении только `app-ai/basalt-ampere-0.12.0_p3` —
      зависимости смержены, fallback не потребовался. USE: 10 модельных флагов
      + ffmpeg, `-qwen35moe` (новый дефолт package.use применяется),
      PYTHON_SINGLE_TARGET=python3_13. Потребовались `PORTDIR_OVERLAY=<рабочее
      дерево>` и `ACCEPT_KEYWORDS="~amd64"` (нюанс хоста — см. шапку);
      предупреждение о дублях пакетов рабочего дерева и установленного клона —
      штатное, игнорируется portage.)
- [x] 4.4 Тяжёлая сборка (гейт пройден — см. шапку):
      `sudo PORTDIR_OVERLAY=<рабочее дерево> ACCEPT_KEYWORDS="~amd64" emerge --color=n --buildpkgonly app-ai/basalt-ampere`
      — binpkg `basalt-ampere-0.12.0_p3.tbz2` в PKGDIR, merge НЕ выполняется.
      Проверка: rc 0; в логе 10 моделей (`-DBASALT_MODEL_QWEN35MOE` НЕ включена),
      `BASALT_CUDA_CC=86`, ошибок нет; в VDB хоста нет basalt-ampere (no-merge).
      (Сделано 31.12: rc 0, 712/712 целей ninja; в логе компиляции 10 моделей
      (`-DBASALT_MODEL_{DEEPSEEK41,ERNIE55,GEMMA4,GLM5NEXT,HY4FLASH,INKLING2,
      MISTRAL5,MUSEGLIMMER,QWEN35,QWEN4EXP}=1`, QWEN35MOE отсутствует),
      `-DBASALT_CUDA_CC=86`, host gcc-16 (тулкит 13.5); build-дерево 1.0 GiB,
      установленное дерево 242.1 MiB; binpkg
      `basalt-ampere-0.12.0_p3.tbz2` (82 546 260 Б) в PKGDIR
      `/storage/ceph/gentoo/distfiles/binpackages/app-ai/`. Merge НЕ выполнялся:
      в VDB нет basalt-ampere, `/usr/bin/basalt-ampere` на хосте отсутствует.)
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
      (Сделано 31.12: распаковка в `/tmp/opencode/binpkg-inspect/` — 379 файлов,
      9 симлинков. Состав полностью соответствует требованию «Состав
      устанавливаемых файлов»: `bin/` — четыре исполняемых (`basalt` 190 МБ —
      статический cudart + 10 моделей, `basalt-bench`, `basalt-device`,
      `basalt-vision`); `serve/` без `tests/`; `data/` — bench, draft-vocab,
      flags.toml, profiles, без `min-driver.txt`; три файла `tools/` (+
      `tools/migrations/config_v1_to_v2.py`); `docs/` без img/community/assets,
      `docs/models/` — models.json + гид 15 записей (включая hy41-flash.md и
      qwen36-35b-a3b.md); `pyproject.toml`, `uv.lock`, `LICENSE`,
      `THIRD_PARTY_LICENSES`, `README.md`; `.venv/bin/python ->
      ../../../../usr/bin/python3.13` (относительный); `/usr/bin` — wrapper
      (`exec /opt/basalt-ampere/bin/basalt`) + пять `basalt-ampere-*`;
      `/usr/lib/basalt-ampere` — `basalt-catalog` (8958 Б — обновлённая версия с
      Hy4.1-flash) + `built-models` (10 строк в порядке апстрима, БЕЗ
      qwen35moe — дефолт package.use применён); юнит
      `usr/lib/systemd/system/basalt-ampere@.service`; keepdir
      `/var/lib/basalt-ampere` на месте; `libcudart*`/`libcublas*` в дереве
      ОТСУТСТВУЮТ (рантайм-требование выполнено). Восемь debug-симлинков
      `/usr/lib/debug/.build-id` — штатный splitdebug при strip. Временный
      каталог инспекции убран.)

## 5. Follow-up (за пользователем)

- [ ] 5.1 Установка на хост: `emerge app-ai/basalt-ampere` (решение пользователя;
      доктрина no-merge — скилл/агент не выполняет).
- [ ] 5.2 Коммит оверлея (push — по решению пользователя); после архивации
      change'а — commit+push по lifecycle-хуку `openspec/config.yaml`.
- [ ] 5.3 Архивация после review: `openspec archive bump-basalt-ampere-0-12-0-p3`
      (спек-дельта синкается в `openspec/specs/basalt-ampere-packaging/spec.md`).