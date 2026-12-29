# Tasks

Разведка выполнена до оформления change'а (тарбол `v0.11.0-ampere.4` скачан:
`/tmp/opencode/basalt-ampere-0.11.0_p4.tar.gz`, 19 264 678 Б, sha256
`4eec62e223884aaf678653f7696d57b2ca8ffaeb2605df383b98fe6ea14f2ee8`): layout сверен
с путями эбилда пофайлово (proposal, «Что изменилось на апстриме»), расхождений нет.
Полный unpack-дерево: `/tmp/opencode/ba-recon/Basalt-Ampere-0.11.0-ampere.4/`.

design.md намеренно пропущен: рутинный bump, кросс-катинговых изменений, новых
зависимостей и миграционных развилок нет (практика bump'ов 0.2.28–0.2.41).

Тяжёлая CUDA-сборка (11 моделей sm_86, десятки минут) — **разрешена оператором**
(подтверждение bump'а 28.12.2026 содержало предупреждение о длительности C++-сборки);
гейт SKILL build-package §3 пройден. Merge на хост — никогда (доктрина no-merge).

## 1. Дистрибутив

- [x] 1.1 Положить distfile `basalt-ampere-0.11.0_p4.tar.gz` в DISTDIR
      (`/storage/ceph/gentoo/distfiles/`, portage:portage): копия уже скачана в
      разведке — положить её, не перекачивать.
      Проверка: sha256 копии в DISTDIR =
      `4eec62e223884aaf678653f7696d57b2ca8ffaeb2605df383b98fe6ea14f2ee8`,
      размер 19 264 678 Б, владелец portage:portage (root-файлов не остаётся).
      **ЗАБЛОКИРОВАНО СРЕДОЙ (28.12.2026):** ceph-монтирования
      `/storage/ceph/gentoo/{distfiles,portage}` примонтированы на уровне
      systemd (active), но клиент ceph возвращает EACCES на любой доступ
      (устаревшая MDS-сессия; MON-хосты ping'уются). Копия distfile сохранена:
      `/tmp/opencode/basalt-ampere-0.11.0_p4.tar.gz`. После восстановления
      монтирования (см. диагностику в шапке раздела 4) — положить копией,
      не перекачивать.
      (Сделано 29.12: ceph-монтирования восстановлены (доступ без EACCES); копия положена в
      DISTDIR `/storage/ceph/gentoo/distfiles/distfiles/`, portage:portage, sha256
      `4eec62e2…` и размер 19 264 678 Б сверены.)

## 2. Эбилд и документация

- [x] 2.1 `cp app-ai/basalt-ampere/basalt-ampere-0.10.0_p2.ebuild app-ai/basalt-ampere/basalt-ampere-0.11.0_p4.ebuild`
      — содержимое не правится: PV/SRC_URI/S производны от
      `MY_FORK_PV="${PV/_p/-ampere.}"` (0.11.0_p4 → `v0.11.0-ampere.4` →
      `Basalt-Ampere-0.11.0-ampere.4`).
      Проверка: `diff` против 0.10.0_p2 пуст; `bash -n` ok; строк > 120 колонок нет.
      (Сделано 28.12: `diff` пуст, `bash -n` ok.)
- [x] 2.2 Эбилд предыдущей версии НЕ удаляется (правило оверлея — ровно одна
      предыдущая; откат `emerge =app-ai/basalt-ampere-0.10.0_p2`).
      Проверка: `ls app-ai/basalt-ampere/*.ebuild` — оба файла.
      (Сделано 28.12: в каталоге `basalt-ampere-{0.10.0_p2,0.11.0_p4}.ebuild`.)
- [x] 2.3 `files/README.gentoo` — три правки устаревших утверждений (инвариант
      «Документация согласована с комплектом и обновлением»; формулировки — proposal):
      (а) скобки «upstream base 0.10.0»/«app-ai/basalt (0.11.0)» в абзаце про
      /var/lib — база форка теперь 0.11.0, утверждение «форматы не сравнивали,
      деревья не смешиваются» остаётся;
      (б) абзац «Serving a model»: каталог 0.11.0 несёт `packs` у 13 из 14 —
      инструмент читает их первыми, hub-API (от меньшего к большему) — fallback
      для записей без `packs`;
      (в) абзац «Models (USE flags)»: с `v0.11.0-ampere.4` релизы форка несут
      и sm_80-архив; пакет по-прежнему строит единственный sm_86 target
      (design D4) — peer-флагов нет.
      Проверка: текст не содержит утверждений, противоречащих тарболу 0.11.0_p4;
      flat-скрипты `files/` (`basalt-catalog`, `basalt-ampere-download-model`, …)
      НЕ правятся (версионно-независимы: читают `packs` первым делом, fallback
      сохранён; комментарии «0.10.0-base» — историческое обоснование fallback'а).
      (Сделано 28.12: 4 правки — вступление (single sm_86 main target, design
      D4), /var/lib-абзац (база форка 0.11.0, форматы не сравнивали), каталог
      (`packs` у большинства, hub-API — fallback для GLM-5.3-Flash), Models
      (sm_80-архивы ampere.4 — вне scope пакета); `grep 0\.10\.0` пуст; перенос
      строк ≤ 78 колонок.)

## 3. OpenSpec

- [x] 3.1 `openspec validate bump-basalt-ampere-0-11-0-p4 --strict` — без ошибок.
      (Сделано 28.12: «Change 'bump-basalt-ampere-0-11-0-p4' is valid».)

## 4. Проверка валидности (рецепты build-package по пути:
##     ../../build-package/references/recipes.md)

**СРЕДА ЗАБЛОКИРОВАНА (диагностика 28.12.2026):** ceph-монтирования
`/storage/ceph/gentoo/portage` (PORTDIR, repos.conf gentoo.conf; `/usr/portage`
→ туда же, отсюда broken `/etc/portage/make.profile`) и
`/storage/ceph/gentoo/distfiles` (DISTDIR) примонтированы (systemd-юниты
active, MON-хосты ping'уются), но ядро-клиент ceph возвращает EACCES на любой
доступ — устаревшая сессия. Следствия: `ebuild` и `emerge` падают на
`stat('/storage/ceph/gentoo/portage')`, `pkgcheck` — на broken make.profile.
Локальные md0-ресурсы исправны (PKGDIR `/storage/hdd/portage/packages`,
PORTAGE_TMPDIR `/storage/hdd/tmp`), тулчейн хоста на месте (nvcc 13.5,
gcc-14/15/16, python3.13/3.14, acct-user/group basalt, nvidia-cuda-toolkit
13.5.1, все 9 python-RDEPEND смержены как зависимости app-ai/basalt-0.11.0).
Восстановление — за оператором (хостовая операция, по собственной инициативе
не выполнялась): `sudo umount -l /storage/ceph/gentoo/portage
/storage/ceph/gentoo/distfiles && sudo systemctl start
storage-ceph-gentoo-{portage,distfiles}.mount` (umount зависает — сессия
клиента ceph мертва, в худшем случае перезагрузка). После восстановления
выполнить 4.1–4.5 по рецептам; тяжёлая сборка (4.4) разрешена оператором
(гейт пройден), distfile для manifest/fetch — копия из п. 1.1.

**СРЕДА ВОССТАНОВЛЕНА (проверка 29.12.2026):** ceph-монтирования доступны без
EACCES (portage/distfiles читаются, запись distfile прошла); make.profile
рабочий. Факты make.conf актуальны: DISTDIR
`/storage/ceph/gentoo/distfiles/distfiles`, PKGDIR
`/storage/ceph/gentoo/distfiles/binpackages` (старый PKGDIR
`/storage/hdd/portage/packages` отсутствует), PORTAGE_TMPDIR
`/storage/hdd/tmp`. Нюанс хоста: `/etc/portage/package.accept_keywords` НЕ
содержит записи `app-ai/basalt-ampere` (пакет никогда не ставился на хост —
в VDB отсутствует) → для проверок `ACCEPT_KEYWORDS="~amd64"` передаётся в
командной строке emerge; запись в package.accept_keywords — follow-up установки.

- [x] 4.1 Digest Manifest: `sudo ebuild app-ai/basalt-ampere/basalt-ampere-0.11.0_p4.ebuild clean manifest`
      (новый distfile — fetch под sudo); идемпотентность: повторный прогон и
      `git status --porcelain app-ai/basalt-ampere/Manifest` — только ожидаемые
      записи (DIST нового distfile + EBUILD 0.11.0_p4; записи 0.10.0_p2 сохранены).
      (Сделано 29.12: rc 0; в diff Manifest — +DIST `basalt-ampere-0.11.0_p4.tar.gz`
      (19 264 678 Б), +EBUILD `basalt-ampere-0.11.0_p4.ebuild`, обновлён
      AUX `README.gentoo` (правка 2.3 изменила содержимое файла); записи
      0.10.0_p2 сохранены.)
- [x] 4.2 `sudo pkgcheck scan app-ai/basalt-ampere` — by-design findings как есть
      (`RedundantVersion` 0.10.0_p2 — правило «Оверлей хранит ebuild предыдущей
      версии»); preexisting — как есть, без «чинения».
      (Сделано 29.12: rc 0; findings как есть — `RedundantVersion` 0.10.0_p2
      (by-design), `NonsolvableDepsInDev` cuda-toolkit на musl dev profile и
      `PythonCompatUpdate python3_15` — у обеих версий одинаково (ebuild
      побайтовая копия; python3_15 — не принимается: потолок апстрима <3.15).
      Новых findings у 0.11.0_p4 нет.)
- [x] 4.3 Оценка объёма: `emerge --color=n --pretend --buildpkgonly app-ai/basalt-ampere`
      — в разрешении только целевой пакет (зависимости смержены) либо fallback §4
      SKILL build-package (статика + `ebuild … clean unpack`, пометка в отчёт;
      зависимости на хост по собственной инициативе НЕ ставятся).
      (Сделано 29.12: в разрешении только `app-ai/basalt-ampere-0.11.0_p4` —
      зависимости смержены, fallback не потребовался. USE: все 11 модельных
      флагов + ffmpeg (profiles/package.use оверлея),
      PYTHON_SINGLE_TARGET=python3_13. Потребовался `ACCEPT_KEYWORDS="~amd64"`
      в командной строке — см. нюанс хоста в шапке раздела 4.)
- [x] 4.4 Тяжёлая сборка (гейт пройден — см. шапку): `sudo emerge --color=n --buildpkgonly app-ai/basalt-ampere`
      — binpkg `basalt-ampere-0.11.0_p4.tbz2` в PKGDIR
      (`/storage/hdd/portage/packages/app-ai/`), merge НЕ выполняется.
      (Сделано 29.12: rc 0, 794/794 целей ninja, все 11 моделей
      (`-DBASALT_MODEL_*=1`), `BASALT_CUDA_CC=86`, ошибок в логе нет; binpkg
      `basalt-ampere-0.11.0_p4.tbz2` (105 503 716 Б) — в актуальном PKGDIR
      `/storage/ceph/gentoo/distfiles/binpackages/app-ai/` (путь в тексте задачи
      устарел, см. шапку раздела 4); build-дерево 1.3 GiB, установленное дерево
      284 MiB. Merge НЕ выполнялся: в VDB нет basalt-ampere, `/usr/bin/basalt-ampere`
      на хосте отсутствует. Требуются `PORTDIR_OVERLAY=<рабочее дерево>` и
      `ACCEPT_KEYWORDS="~amd64"` (нюанс хоста — см. шапку).)
- [x] 4.5 Инспекция binpkg со сверкой состава со спек-требованием
      «Дерево ставится в /opt/basalt-ampere в layout релиза» и сценарием
      «Состав устанавливаемых файлов»: `bin/` — четыре исполняемых
      (`basalt`, `basalt-bench`, `basalt-device`, `basalt-vision`); `serve/` без
      `tests/`; `data/` без `min-driver.txt`; три файла `tools/` (+ `tools/migrations/`);
      `docs/` без `img/community/assets`; `pyproject.toml`, `uv.lock`, `LICENSE`,
      `THIRD_PARTY_LICENSES`, `README.md`; symlink `.venv/bin/python`;
      `/usr/bin/basalt-ampere` + пять `basalt-ampere-*` + `basalt-ampere`-wrapper;
      `/usr/lib/basalt-ampere/{basalt-catalog,built-models}` (built-models — 11 строк);
      юнит `basalt-ampere@.service`; keepdir `/var/lib/basalt-ampere` (basalt:basalt 0750);
      GPU-библиотек в дереве нет (`libcudart*`/`libcublas*` отсутствуют).
      Временный каталог инспекции убрать после проверки.
      (Сделано 29.12: распаковка в `/tmp/opencode/binpkg-inspect/` — 320 файлов,
      9 симлинков, 58 каталогов. Состав полностью соответствует требованию
      «Состав устанавливаемых файлов»: `bin/` — четыре исполняемых (`basalt`
      213 МБ — статический cudart + все 11 моделей, `basalt-bench`,
      `basalt-device`, `basalt-vision`); `serve/` без `tests/`; `data/` — bench,
      draft-vocab, flags.toml, profiles, без `min-driver.txt`; три файла `tools/`
      (+ `tools/migrations/config_v1_to_v2.py`); `docs/` без img/community/assets;
      `pyproject.toml`, `uv.lock`, `LICENSE`, `THIRD_PARTY_LICENSES`, `README.md`;
      `.venv/bin/python -> ../../../../usr/bin/python3.13` (относительный);
      `/usr/bin` — wrapper (`exec /opt/basalt-ampere/bin/basalt`) + пять
      `basalt-ampere-*`; `/usr/lib/basalt-ampere` — `basalt-catalog` +
      `built-models` (11 строк в порядке апстрима); юнит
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
- [ ] 5.3 Архивация после review: `openspec archive bump-basalt-ampere-0-11-0-p4`
      (спек-дельта синкается в `openspec/specs/basalt-ampere-packaging/spec.md`).