# Tasks

## 0. Пререквизит: архивация предшественника

- [x] 0.1 Заархивировать завершённое изменение `bump-openspec-opencode-ebuilds` (workflow `openspec-archive-change`; все его задачи выполнены, требуется ревью пользователя). Проверка: `openspec list --specs` показывает новую специфику `openspec-packaging`, `openspec show opencode-packaging --type spec` содержит версию 2.4.3, `openspec show openspec-packaging --type spec` содержит версию 2.2.0, изменения `bump-openspec-opencode-ebuilds` больше нет в `openspec list`.

## 1. openspec-bin 2.3.0

- [x] 1.1 Создать `app-ai/openspec-bin/openspec-bin-2.3.0.ebuild` копией `openspec-bin-2.2.0.ebuild` с PV 2.3.0 (тело без изменений) и удалить `openspec-bin-2.2.0.ebuild`. Проверка: `ebuild app-ai/openspec-bin/openspec-bin-2.3.0.ebuild clean manifest` завершается без ошибок, Manifest содержит `openspec-bin-2.3.0-linux-x64.tar.gz`, `openspec-bin-2.3.0-linux-x64-musl.tar.gz`, `openspec-bin-2.3.0-LICENSE` и записей 2.2.0 не осталось.
- [x] 1.2 Сверить скачанные distfiles с ассетом `SHA256SUMS` релиза v2.3.0 (linux-x64 — `2f6a191511e8dab2924a763cf83d4008a427a01b4ae7adc0b512e5e1bfcdfc59`, musl — `0c96ef0ad81f35fc6d193e47e8e98f39546af67fd392304a7404f9b156213c1d`): `sha256sum` файлов из `DISTDIR`, а не Manifest'а (Portage хранит BLAKE2B/SHA512). Проверка: хеши совпали, факты зафиксированы в заметках задачи.
- [x] 1.3 Тестовая установка без merge: `sudo ebuild app-ai/openspec-bin/openspec-bin-2.3.0.ebuild clean unpack install`. Проверка: фазы проходят, в `${D}` есть `usr/bin/openspec` и `usr/share/doc/${PF}/LICENSE`, `${D}/usr/bin/openspec --version` печатает `2.3.0`.
- [x] 1.4 Проверить требование «skills ставятся из самого CLI»: запустить бинарник из `${D}` с `openspec init` во временном каталоге с отключённым сетевым доступом к GitHub (например `HTTP_PROXY=http://127.0.0.1:1`). Проверка: `openspec/` создан, skills на месте, код возврата 0.

## 2. opencode-bin 2.4.5

- [x] 2.1 Создать `app-ai/opencode-bin/opencode-bin-2.4.5.ebuild` копией `opencode-bin-2.4.3.ebuild` с PV 2.4.5 (тело, `IUSE`, `RDEPEND`, `src_install` без изменений) и удалить `opencode-bin-2.4.3.ebuild`. Проверка: `ebuild app-ai/opencode-bin/opencode-bin-2.4.5.ebuild clean manifest` завершается без ошибок, Manifest содержит все пять distfiles 2.4.5 (четыре ассета + LICENSE) и записей 2.4.3 не осталось.
- [x] 2.2 Сверить скачанные distfiles с ассетом `SHA256SUMS` релиза v2.4.5 (native — `51a439e5522d4dd05c2ac8e97cf3cfddeffdc3d4116f644acb901741d940fdff`, musl — `1e6462599dc1ba45bd94a5c8a30b7a58939a1296ef801512f962cdd1758ed546`; по спискам ассетов GitHub пары native/baseline и musl/baseline-musl идентичны уже в 2.4.1/2.4.3/2.4.5 — подтвердить фактическими хешами). Проверка: все четыре хеша совпали с `SHA256SUMS`; подтверждение идентичности пар зафиксировано в заметках задачи (вход для Open Question про USE-флаг `baseline`, в этом изменении не решается).
- [x] 2.3 Тестовая установка без merge (native и baseline-варианты): `sudo ebuild app-ai/opencode-bin/opencode-bin-2.4.5.ebuild clean unpack install`, затем тот же прогон с `USE=baseline`. Проверка: в обоих прогонах фазы проходят без ошибок digest, в `${D}` есть `usr/bin/opencode` и `usr/share/doc/${PF}/LICENSE`.
- [x] 2.4 Smoke-тест native-сборки без установки: `/usr/bin/opencode --version` из WORKDIR портажного sandbox. Проверка: вывод содержит `2.4.5`.
- [x] 2.5 Сверить `RDEPEND` (`dev-vcs/git`, `sys-apps/ripgrep`) с release notes 2.4.4/2.4.5 и распакованным distfile: проверить, содержит ли архив bundled ripgrep (`tar tzf` по содержимому), и зафиксировать факт в заметках задачи как основу для отдельного изменения про `RDEPEND`. Проверка: `RDEPEND` в этом изменении не меняется, наблюдение записано.

## 3. Интеграционная проверка оверлея

- [x] 3.1 `pkgcheck scan app-ai/openspec-bin app-ai/opencode-bin` без новых ошибок и предупреждений относительно Manifest/SRC_URI.
- [x] 3.2 `openspec validate bump-openspec-opencode-ebuilds-2-4-5 --strict` проходит, `git status --short app-ai/` показывает ровно шесть путей (два новых эбилда, два удалённых, два изменённых Manifest). Остальное состояние дерева в проверку не входит: `.agents/skills/` уже удалён без коммита, в `openspec/changes/` есть untracked-каталоги других изменений, а задача 0.1 переезжает каталог предшественника в `archive/` и правит main-спеки.

## Заметки проверки

- **1.2/2.2** — sha256 distfiles из `DISTDIR` (`/storage/ceph/gentoo/distfiles`) сверены с ассетом `SHA256SUMS` обоих релизов (сохранён в `/tmp/opencode/`): openspec-bin-2.3.0 linux-x64 `2f6a1915…fcdfc59`, musl `0c96ef0a…213c1d`; opencode-bin-2.4.5 native `51a439e5…40fdff`, musl `1e646259…58ed546`. Идентичность пар подтверждена фактическими хешами: baseline == native (`51a439e5…`), baseline-musl == musl (`1e646259…`) — согласуется с 2.4.1/2.4.3; вход для Open Question про USE-флаг `baseline` (не решается в этом изменении).
- **2.5** — архив `opencode-bin-2.4.5-linux-x64.tar.gz` содержит ровно один файл `opencode`, ripgrep-файлов в архиве нет. Значит «bundled ripgrep 16.0.0» из release notes 2.4.4/2.4.5 встроен в сам бинарник (разворачивается в рантайме), а не поставляется рядом. `RDEPEND` (`dev-vcs/git`, `sys-apps/ripgrep`) в этом изменении не менялся; новых внешних инструментов release notes не объявляют. Пересмотр `sys-apps/ripgrep` — отдельное изменение со своей спецификацией.
- **1.3/2.3** — LICENSE установлен как `LICENSE.bz2` (Portage сжимает `newdoc`-документацию) — соответствует сценарию `qlist` специфики; фазы digest-чексов прошли в обоих прогонах (native и `USE=baseline`, ассет `opencode-linux-x64-baseline.tar.gz` выбран корректно).
- **3.1** — `pkgcheck scan` из корня оверлея чист (exit 0, ноль findings; рабочая директория распознана как overlay по `profiles/repo_name`). Отдельно: `pkgcheck scan --repo=babylon_5` падает на устаревшем кеше eselect-repo-клона `/var/db/repos/babylon_5` (`Invalid revision range …origin/HEAD`, лечится `pkgcheck cache -R`) — предсуществующая проблема окружения, к изменению отношения не имеет.

## Workflow follow-up

- Установку выполняет пользователь: `emerge -1av app-ai/openspec-bin app-ai/opencode-bin`, затем smoke `openspec --version` (2.3.0), `opencode --version` (2.4.5), `qlist` обеих категорий (только бинарник + LICENSE).
- Закоммитить изменения оверлея и артефакты планирования (push — по решению пользователя).
- После ревью заархивировать изменение (`openspec archive bump-openspec-opencode-ebuilds-2-4-5`): это обновит `openspec/specs/opencode-packaging/spec.md` до 2.4.5 и `openspec/specs/openspec-packaging/spec.md` до 2.3.0; проверить результат по `openspec list --specs` и `openspec show`.