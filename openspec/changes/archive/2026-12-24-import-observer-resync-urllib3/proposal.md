# Proposal

## Why

Апстрим `Sheridan/observer` (live-репозиторий, тегов/релизов нет) после точки импорта `d44bd0d` (24.12.2026, зафиксирована в change'е `import-observer-resync-safe-path`) получил один коммит `3706765` — архивацию апстрим-изменения `preferred-ip-protocol`. Оно меняет telegram-вывод и вводит прямую зависимость от urllib3:

- **BREAKING**: опция `ipv4` telegram-вывода удалена без обратной совместимости — конфиг, где она задана, падает на старте с ошибкой, указывающей на опцию-замену.
- Новая опция `preferred_protocol` (`ipv6`/`ipv4`, дефолт `ipv6`): резолвятся A и AAAA записи хоста Bot API, коннект к предпочтительному семейству первым, fallback на другое при неудаче соединения; каждая неудачная попытка пишется в operational-лог (адрес, семейство, причина).
- Monkey-patch urllib3 (`allowed_gai_family`) заменён подклассированием extension points requests/urllib3 (adapter, pool manager, connection pools, connection class) — атрибуты внешней библиотеки не переприсваиваются; подход валидирован апстримом против urllib3 2.8.1 / requests 2.34.2.
- Новый модуль `src/observer/familytransport.py` (+230 строк), обновлён `src/observer/output/telegram.py`, добавлены unit- и integration-тесты (`test_familytransport.py`).
- **Новая прямая зависимость**: `urllib3>=2,<3` в `pyproject.toml` — код транспорта импортирует urllib3 напрямую (subclassing 2.x-интерналов), а не только транзитивно через requests.

Bundled-эбилд апстрима `packaging/gentoo/app-admin/observer/observer-9999.ebuild` отразил это: **+3 строки** (комментарий + `dev-python/urllib3` в RDEPEND) — единственное расхождение с эбилдом оверлея (сверено diff'ом; blob апстрима `3706765` — `ec3aaf0…`).

Зависимости (остальные RDEPEND/BDEPEND), layout (`files/`, `metadata.xml`), компаньоны `acct-user`/`acct-group` — без изменений в диапазоне (compare `d44bd0d...3706765`). Опция `ipv4` отсутствует и в запакованном `/etc/observer/config.yaml` оверлея, и в живом конфиге хоста → правки конфигов не нужны (совпадает с заметкой апстрима: bundled-примеры и packaged-конфиг `ipv4` не несут).

## What Changes

- Ветка **IMPORT** (ресинхронизация live-ebuild'а на месте): `app-admin/observer/observer-9999.ebuild` — дословная копия bundled-эбилда `packaging/gentoo/app-admin/observer/observer-9999.ebuild` апстрима `3706765` (blob `ec3aaf043b699c7049ac2ad9a18fc453ca5b7446`). Итоговое изменение относительно прошлого состояния: комментарий + `dev-python/urllib3` в RDEPEND.
- `Manifest` `app-admin/observer` перегенерирован (изменился digest EBUILD; AUX-записи нетронуты).
- НЕ меняются: `files/` (config.yaml, observer.service, 4 шаблона), `metadata.xml`, `acct-user/observer`, `acct-group/observer`, `profiles/package.use` (дефолт `systemd` актуален).
- Спек-дельта не требуется: требований с закреплённой версией нет (live-ebuild `9999` ресинхронизируется на месте — правило проекта), состав устанавливаемых файлов и наблюдаемое поведение пакета не изменились (спека `observer-packaging` актуальна как есть).

## Impact

- Изменённые файлы: `app-admin/observer/{observer-9999.ebuild,Manifest}`.
- Live-ebuild: дистиллов нет, fetch — git-клон апстрима; правило «хранить предыдущую версию» к `9999` не применяется.
- Зависимость `dev-python/urllib3`: на хосте установлен urllib3-2.8.1 (ровно валидированная апстримом версия; requests-2.34.2 тоже на месте); пин эбилда безверсионный → installed-версия удовлетворяет. Нюанс машины: локальный клон `::gentoo` устарел (timestamp 03.2022, в нём только urllib3-1.26.x) — на разрешение транзакции `--buildpkgonly` не влияет, отмечено в отчёте.
- Проверка валидности — лестница `build-package` (digest → `sudo pkgcheck scan` → `emerge --buildpkgonly` через `PORTDIR_OVERLAY=<рабочее дерево>` → инспекция binpkg); merge не выполнялся (доктрина no-merge).
- BREAKING-изменение апстрима задевает только конфиги с опцией `ipv4` — в оверлее и на хосте её нет; для пользователей с кастомным `ipv4` в `/etc/observer/config.yaml` — миграция на `preferred_protocol` (follow-up в отчёте).
- Out of scope: merge/установка на хост, коммит/push и архивация change'а (follow-up пользователя), правка апстрима.