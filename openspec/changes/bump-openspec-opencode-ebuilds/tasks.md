# Tasks

## 1. openspec-bin 2.2.0

- [x] 1.1 Создать `app-ai/openspec-bin/openspec-bin-2.2.0.ebuild` копией `openspec-bin-2.1.1.ebuild` с PV 2.2.0 (тело без изменений) и удалить `openspec-bin-2.1.1.ebuild`. Проверка: `ebuild app-ai/openspec-bin/openspec-bin-2.2.0.ebuild clean manifest` завершается без ошибок, Manifest содержит `openspec-bin-2.2.0-linux-x64.tar.gz`, `openspec-bin-2.2.0-linux-x64-musl.tar.gz`, `openspec-bin-2.2.0-LICENSE` и записей 2.1.1 не осталось.
- [x] 1.2 Сверить скачанный distfile с ассетом `SHA256SUMS` релиза v2.2.0 (linux-x64 — `f91f0bc22ecd51279178bf91aaf6149ceba5b95dae9cc46f80f91fb14633e594`, musl — `2ac3eeca087e4b8c2fed633633ea946cd018a9aefc71e0351e304e5a370b20b2`): `sha256sum` файлов из `DISTDIR` вместо Manifest'а (Portage хранит BLAKE2B/SHA512) и `--version` распакованного бинарника. Проверка: хеши совпали, вывод версии == `2.2.0`, факты зафиксированы в заметках задачи.
- [x] 1.3 Тестовая установка без merge: `sudo ebuild app-ai/openspec-bin/openspec-bin-2.2.0.ebuild clean unpack install`. Проверка: фазы проходят, в `${D}` есть `usr/bin/openspec` и `usr/share/doc/${PF}/LICENSE`, `${D}/usr/bin/openspec --version` печатает `2.2.0`.
- [x] 1.4 Проверить требование «skills ставятся из самого CLI»: запустить установленный во `${D}` бинарник с `openspec init` во временном каталоге с отключённым сетевым доступом к GitHub (например `HTTP_PROXY=http://127.0.0.1:1`). Проверка: `openspec/` создан, skills (router `openspec` и рабочие skills профиля) на месте, код возврата 0.

## 2. opencode-bin 2.4.3

- [x] 2.1 Создать `app-ai/opencode-bin/opencode-bin-2.4.3.ebuild` копией `opencode-bin-2.4.1.ebuild` с PV 2.4.3 (тело, `IUSE`, `RDEPEND`, `src_install` без изменений) и удалить `opencode-bin-2.4.1.ebuild`. Проверка: `ebuild app-ai/opencode-bin/opencode-bin-2.4.3.ebuild clean manifest` завершается без ошибок, Manifest содержит все пять distfiles 2.4.3 (четыре ассета + LICENSE) и записей 2.4.1 не осталось.
- [x] 2.2 Тестовая установка без merge (native и baseline-варианты): `sudo ebuild app-ai/opencode-bin/opencode-bin-2.4.3.ebuild clean unpack install`, затем тот же прогон с `USE=baseline`. Проверка: в обоих прогонах фазы проходят без ошибок digest, в `${D}` есть `usr/bin/opencode` и `usr/share/doc/${PF}/LICENSE`.
- [x] 2.3 Smoke-тест native-сборки без установки: `/usr/bin/opencode --version` из WORKDIR портажного sandbox. Проверка: вывод содержит `2.4.3`.
- [x] 2.4 Сверить `RDEPEND` (`dev-vcs/git`, `sys-apps/ripgrep`) с фактическими вызовами 2.4.3 по release notes и smoke-запуску сессии; при новых внешних инструментах — дописать зависимость и зафиксировать это в заметках задачи. Проверка: список RDEPEND либо подтверждён без изменений, либо дополнен явной строкой.

## 3. Интеграционная проверка оверлея

- [x] 3.1 `pkgcheck scan app-ai/openspec-bin app-ai/opencode-bin` без новых ошибок и предупреждений относительно Manifest/SRC_URI.
- [x] 3.2 `openspec validate bump-openspec-opencode-ebuilds --strict` проходит, `git status` показывает ровно четыре изменённых пути в `app-ai/` (два новых эбилда, два удалённых, два Manifest) плюс каталог изменения в `openspec/changes/`.

## Workflow follow-up

- Установку выполняет пользователь: `emerge -1av app-ai/openspec-bin app-ai/opencode-bin`, затем smoke `openspec --version` (2.2.0), `opencode --version` (2.4.3), `qlist` обеих категорий (только бинарник + LICENSE).
- Закоммитить изменения оверлея и артефакты планирования (push — по решению пользователя).
- После ревью заархивировать изменение (`openspec archive bump-openspec-opencode-ebuilds`): это создаст `openspec/specs/openspec-packaging/spec.md` и обновит `openspec/specs/opencode-packaging/spec.md` до 2.4.3; проверить результат по `openspec list --specs`.
