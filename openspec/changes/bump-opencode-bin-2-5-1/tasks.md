# Tasks

## 1. opencode-bin 2.5.1

- [x] 1.1 Создать `app-ai/opencode-bin/opencode-bin-2.5.1.ebuild` копией `opencode-bin-2.4.5.ebuild` с PV 2.5.1 (тело, `IUSE`, `RDEPEND`, `src_install` без изменений) и удалить `opencode-bin-2.4.5.ebuild`. Проверка: `ebuild app-ai/opencode-bin/opencode-bin-2.5.1.ebuild clean manifest` завершается без ошибок, Manifest содержит все пять distfiles 2.5.1 (четыре ассета + LICENSE) и записей 2.4.5 не осталось.
- [x] 1.2 Сверить скачанные distfiles с ассетом `SHA256SUMS` релиза v2.5.1 (native/baseline — `44fb9fb3de611c98ea42a1f5b5fc016952044f69afafd392b86f867b64291def`, musl/baseline-musl — `f63eb18f629813fa5a79585c054964bbb85d28423a70ca2602d1949b43c16ed2`): `sha256sum` файлов из `DISTDIR`, а не Manifest'а (Portage хранит BLAKE2B/SHA512). Проверка: все четыре хеша совпали с `SHA256SUMS`; идентичность пар (baseline == native, baseline-musl == musl) подтверждена фактическими хешами и зафиксирована в заметках задачи — вход для Open Question про USE-флаг `baseline`, в этом изменении не решается.
- [x] 1.3 Тестовая установка без merge (native и baseline-варианты): `sudo ebuild app-ai/opencode-bin/opencode-bin-2.5.1.ebuild clean unpack install`, затем тот же прогон с `USE=baseline`. Проверка: в обоих прогонах фазы проходят без ошибок digest, в `${D}` есть `usr/bin/opencode` и `usr/share/doc/${PF}/LICENSE`.
- [x] 1.4 Smoke-тест native-сборки без установки: `/usr/bin/opencode --version` из WORKDIR портажного sandbox. Проверка: вывод содержит `2.5.1`, код возврата 0.
- [x] 1.5 Сверить `RDEPEND` (`dev-vcs/git`, `sys-apps/ripgrep`) с release notes 2.4.6/2.5.0/2.5.1 и распакованным distfile: проверить, содержит ли архив bundled ripgrep (`tar tzf` по содержимому), и зафиксировать факт в заметках задачи как основу для отдельного изменения про `RDEPEND`. Проверка: `RDEPEND` в этом изменении не меняется, наблюдение записано.

## 2. Интеграционная проверка оверлея

- [x] 2.1 `pkgcheck scan app-ai/opencode-bin` без новых ошибок и предупреждений относительно Manifest/SRC_URI.
- [x] 2.2 `openspec validate bump-opencode-bin-2-5-1 --strict` проходит, `git status --short app-ai/` показывает ровно три пути (новый эбилд, удалённый эбилд, изменённый Manifest).

## Заметки проверки

- **1.1** — Фаза manifest выполнена под `sudo`: DISTDIR (`/storage/ceph/gentoo/distfiles`) принадлежит `portage:portage` (755), у `sheridan` прав на запись нет. Четыре тарбола 2.5.1 уже лежали в DISTDIR (скачаны 09 Dec, владелец portage — до этого изменения); новый был только LICENSE (10 Dec). После прогона владельца восстановлены: distfiles → `portage:portage`, `Manifest` → `sheridan:sheridan`; root-файлов в DISTDIR не осталось. `404` в начале лога — попытка зеркала из `GENTOO_MIRRORS` для LICENSE с фолбэком на GitHub, штатно. Хеш `EBUILD opencode-bin-2.5.1.ebuild` в Manifest совпал с хешем эбилда 2.4.5 (тело побайтово идентично, PV выводится из имени файла); все пять записей DIST 2.5.1 на месте, записей 2.4.5 не осталось.
- **1.2** — sha256 distfiles из DISTDIR сверены с ассетом `SHA256SUMS` релиза (сохранён в `/tmp/opencode/SHA256SUMS-2.5.1`): native/baseline `44fb9fb3…291def`, musl/baseline-musl `f63eb18f…c16ed2` — все четыре совпали. Идентичность пар подтверждена фактическими хешами (baseline == native, baseline-musl == musl), согласуется с 2.4.1/2.4.3/2.4.5 — вход для Open Question про USE-флаг `baseline` (не решается в этом изменении).
- **1.3/1.4** — Оба прогона (native и `USE=baseline`, переданный через `sudo USE=baseline …`) прошли фазы без ошибок digest; в `${D}` — `usr/bin/opencode` и `usr/share/doc/opencode-bin-2.5.1/LICENSE.bz2` (Portage сжимает newdoc-документацию — соответствует сценарию `qlist` специфики). Smoke-тест выполнен из native WORKDIR **до** baseline-прогона (фаза `clean` затирает workdir): `opencode v2.5.1`, exit 0. Выбор baseline-ассета напрямую не наблюдался (distfile уже скачаны, строк загрузки в логе нет), но ветвление SRC_URI детерминировано, а содержимое пары идентично (1.2) — на результат выбор не влияет. Sandbox-каталоги созданы под root и принадлежат portage — осмотр и smoke через sudo.
- **1.5** — Оба архива (native и musl) содержат ровно один файл `opencode`, ripgrep-файлов нет — рипgrep встроен в бинарник (та же находка, что задача 2.5 предшественника). Release notes 2.4.6/2.5.0/2.5.1 новых внешних runtime-инструментов для Linux не объявляют: v2.4.6 — подпись Windows-хелперов (`rg.exe`, `opencode-pty.exe`) и bundling JS-каталогов; v2.5.0 — политика `plugin.use` для Git/URL-источников плагинов (runtime-конфигурация). `RDEPEND` (`dev-vcs/git`, `sys-apps/ripgrep`) в этом изменении не менялся; пересмотр `sys-apps/ripgrep` — отдельное изменение.
- **2.1** — `pkgcheck scan app-ai/opencode-bin` чист (exit 0, ноль findings; рабочая директория распознана как overlay по `profiles/repo_name`).
- **2.2** — `openspec validate --strict` проходит; `git status --short app-ai/` — ровно три пути: `M Manifest`, `D opencode-bin-2.4.5.ebuild`, `?? opencode-bin-2.5.1.ebuild`.

## Workflow follow-up

- Установку выполняет пользователь: `emerge -1av app-ai/opencode-bin`, затем smoke `opencode --version` (2.5.1) и `qlist app-ai/opencode-bin` (только бинарник + LICENSE).
- Закоммитить изменения оверлея и артефакты планирования (push — по решению пользователя).
- После ревью заархивировать изменение (`openspec archive bump-opencode-bin-2-5-1`): это обновит `openspec/specs/opencode-packaging/spec.md` до 2.5.1; проверить результат по `openspec show opencode-packaging --type spec`.