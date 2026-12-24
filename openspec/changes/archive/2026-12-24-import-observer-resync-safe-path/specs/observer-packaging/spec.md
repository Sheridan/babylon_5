# observer-packaging Spec Delta

## MODIFIED Requirements

### Requirement: Состав устанавливаемых файлов

Пакет `app-admin/observer` SHALL устанавливать: модуль `observer` в site-packages python3.14; launcher `/usr/bin/observer`, работающий с исключённым каталогом скрипта из import path (safe-path флаг `-P` в shebang); документацию (README, `doc/`, `examples/`); конфигурацию `/etc/observer/config.yaml` и шаблоны `/etc/observer/templates/`; каталог состояния `/var/lib/observer/storage` (keepdir); systemd-юнит — только при `USE=systemd`.

#### Scenario: Проверка состава после сборки

- **WHEN** после `emerge --buildpkgonly` архив binpkg inspected (состав установки сверен с этим требованием)
- **THEN** в составе присутствуют: launcher `/usr/bin/observer` (обёртка `runpy.run_module` с safe-path флагом `-P` в shebang под `EPYTHON`); дерево модуля в site-packages; документация — README апстрима, набор `doc/` и `examples/`; `/etc/observer/config.yaml` с правами 0640 и группой `observer`; 4 шаблона `/etc/observer/templates/` (`default.j2`, `default_header.j2`, `default_footer.j2`, `telegram/new_session.j2`); каталог `/var/lib/observer/storage` с владельцем `observer:observer`; и (при `USE=systemd`) юнит `/usr/lib/systemd/system/observer.service`

#### Scenario: Launcher запускается на системе с wrapper'ами в /usr/bin

- **GIVEN** система, в `/usr/bin` которой присутствуют python-exec2 wrapper-скрипты (например, `bottle.py` от `dev-python/bottle`)
- **WHEN** установленный launcher выполняется как `ExecStart` сервиса
- **THEN** импорты observer резолвятся из site-packages, а не из `/usr/bin`, и сервис запускается, а не завершается с exit-127 wrapper'а