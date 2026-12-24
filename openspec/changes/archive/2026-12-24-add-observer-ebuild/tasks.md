# Tasks

## 1. Источники и разведка

- [x] 1.1 Предпроверка отсутствия пакета: grep по upstream-URL и имени в оверлее, `::gentoo` (`app-admin/observer`, `acct-user/observer`, `acct-group/observer` — отсутствуют)
- [x] 1.2 Разведка апстрима: тегов/релизов нет → live-ebuild `9999`; bundled-оверлей в `packaging/gentoo/` → ветка IMPORT; зависимости (python3.14, jinja2, bottle, requests, pyyaml, python-systemd под `systemd`, pytest под `test`, `acct-group/systemd-journal`) — все из `::gentoo`, вендоринг не нужен; GPL-3; probe-сборка для IMPORT не требуется (SKILL §9)

## 2. Пакеты в оверлее (IMPORT)

- [x] 2.1 `app-admin/observer/observer-9999.ebuild` — дословная копия `packaging/gentoo/app-admin/observer/observer-9999.ebuild` апстрима + адаптация `PROPERTIES="live"` (design.md решение 2); `files/{config.yaml,observer.service,templates/{default.j2,default_header.j2,default_footer.j2,telegram/new_session.j2}}` — дословно. Проверка: diff с апстримом показывает только добавленную строку `PROPERTIES="live"`
- [x] 2.2 `app-admin/observer/metadata.xml` — дословно из апстрима (maintainer, remote-id, longdescription). Проверка: `xmllint --noout` проходит
- [x] 2.3 `acct-user/observer/observer-0.ebuild` — дословно + `KEYWORDS="~amd64"` + `ACCT_USER_SHELL=/sbin/nologin` (design.md решения 3–4); `acct-group/observer/observer-0.ebuild` — дословно + `KEYWORDS="~amd64"`. Проверка: diff с апстримом показывает только согласованные адаптации
- [x] 2.4 Перегенерировать Manifest'ы трёх каталогов: `ebuild app-admin/observer/observer-9999.ebuild manifest`, `ebuild acct-user/observer/observer-0.ebuild manifest`, `ebuild acct-group/observer/observer-0.ebuild manifest`. Проверка: Manifest'ы созданы, digest'ы сходятся с файлами
- [x] 2.5 Правка `profiles/package.use`: строка `app-admin/observer systemd` с комментарием по образцу существующих записей (design.md решение 5); `use.local.desc`/`categories` не правятся (флаги стандартные, категория есть). Проверка: строка на месте, `emerge --pretend app-admin/observer` видит флаг включённым по умолчанию

## 3. Проверка валидности (скилл build-package, рецепты по пути)

- [x] 3.1 Manifest'ы трёх пакетов перегенерированы и приняты Portage (digest'и подтверждены сборками acct-*); `sudo pkgcheck scan` — rc=0 (ERROR-находок нет), findings как есть (импорт-производные/дизайн апстрима): `NoFinalNewline` ×3 (файлы апстрима дословно; прецедент — IMPORT `app-admin/mcp-gentoo` также без финального перевода строки), `PythonMissingDeps` (`DEPEND="${PYTHON_DEPS}"` отсутствует — дизайн эбилда апстрима), `PythonRuntimeDepInAnyR1` (python-any-r1 с жёстким пином `dev-lang/python:3.14=` — выбор апстрима; IMPORT-доктрина: не править)
- [x] 3.2 `emerge --buildpkgonly` (через `PORTDIR_OVERLAY=<рабочее дерево>` — установленный клон пакет ещё не содержит; merge не выполнялся):
  - `acct-group/observer-0.tbz2` — собран (sysusers.d-конфиг группы);
  - `acct-user/observer-0.tbz2` — собран (sysusers.d-конфиг + home `/var/lib/observer`);
  - `app-admin/observer-9999` — **полная сборка не выполнялась**: emerge отказал (`--buildpkgonly requires all dependencies to be merged` — BDEPEND `acct-user/observer` не смержен; доктрина no-merge — merge компаньонов на хост по собственной инициативе запрещён). Fallback SKILL build-package §4: статика (§2) + `sudo ebuild observer-9999.ebuild clean unpack` — пройден (git-r3 fetch апстрима, checkout `408533ba`, layout `src/observer`, `doc/`, `examples/` на месте). Риск design.md (старый снапшот `::gentoo` vs пин `dev-lang/python:3.14=`) не реализовался: все зависимости смержены на хосте (python-3.14.10_p1, jinja2-3.1.6, bottle-0.13.4, requests-2.34.2, pyyaml-6.0.3, python-systemd-235, pytest-9.0.3, acct-group/systemd-journal-0-r3)
- [ ] 3.3 Инспекция binpkg `app-admin/observer` со сверкой состава установки со спеком `observer-packaging` (требование «Состав устанавливаемых файлов», дельта этого change'а): launcher, модуль в site-packages, документация, `/etc/observer/config.yaml` (0640, группа observer), `/etc/observer/templates/`, `/var/lib/observer/storage`, юнит при `USE=systemd` — **отложена**: binpkg не собран (см. 3.2, fallback). Binpkg `acct-*` inspected: состав соответствует (sysusers.d, home)

## 4. Follow-up

- [x] 4.1 Отчёт пользователю: новые файлы, версии, результаты проверок (manifest/pkgcheck/buildpkgonly/инспекция), неимпортированные пакеты `::gentoo` (правило IMPORT — факт дублирования не возникает, но перечень в отчёте)
- [x] 4.2 Ревью change владельцем; после одобрения — архивация (`openspec archive add-observer-ebuild`) с синком спеки `observer-packaging` в основные; по правилу проекта — commit и push после архивации
- Установка на хост (`emerge app-admin/observer` после accept_keywords `app-admin/observer-9999` и замены placeholder-токена в `/etc/observer/config.yaml`) — за пользователем (доктрина no-merge)

## Workflow follow-up

- 2026-12-24: проверка валидности выполнена из рабочего дерева через `PORTDIR_OVERLAY=/home/sheridan/development/babylon_5` (установленный клон `/var/db/repos/babylon_5` пакет ещё не содержит; штатный путь его обновления — commit (+push по решению пользователя) → `emerge --sync babylon_5`).
- Fetch live-ebuild'а записал git-кэш `/storage/ceph/gentoo/distfiles/git3-src/Sheridan_observer.git` (под sudo — штатный путь fetch; пассивный кэш, прецедент — `Sheridan_mcp-gentoo.git`).
- Полная сборка binpkg `app-admin/observer` и инспекция состава (task 3.3) открыты: требуют смерженных на хост `acct-group/observer` + `acct-user/observer` (BDEPEND-гейт `--buildpkgonly`; доктрина no-merge — merge по собственной инициативе запрещён, решение за пользователем). После слияния компаньонов: `emerge --buildpkgonly app-admin/observer` → инспекция `.tbz2` в PKGDIR со сверкой требования «Состав устанавливаемых файлов» спека `observer-packaging`.
- Findings pkgcheck приведены в отчёт как есть (импорт-производные `NoFinalNewline` и дизайн-решения апстрима `PythonMissingDeps`/`PythonRuntimeDepInAnyR1`) — IMPORT-доктрина: ebuild'ы апстрима не править.