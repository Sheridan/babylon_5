# Spec Delta

## MODIFIED Requirements

### Requirement: Пакет доступен из оверлея как бинарная поставка
Оверлей `babylon_5` SHALL предоставлять пакет `app-ai/openspec-bin` (версия 2.3.0, тег `v2.3.0`) с корректным Manifest, лицензией MIT и KEYWORDS `~amd64`: исполняемый файл берётся из готового архива GitHub Releases по SRC_URI с проверкой digest, без компиляции; текст лицензии MIT SHALL входить в пакет и получается raw-файлом `LICENSE` из репозитория на теге релиза (релизы OpenSpec не поставляют LICENSE ассетом).

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge app-ai/openspec-bin`
- **THEN** Portage находит пакет, скачивает архив релиза, проверяет хеши и завершает установку без ошибок

#### Scenario: Версия установленного CLI
- **WHEN** сразу после установки выполнить `/usr/bin/openspec --version`
- **THEN** CLI печатает `2.3.0` и завершается кодом 0

#### Scenario: Текст лицензии в пакете
- **WHEN** после установки выполнить `qlist app-ai/openspec-bin`
- **THEN** в составе пакета есть файл `/usr/share/doc/${PF}/LICENSE` с текстом MIT-лицензии

### Requirement: Готовый бинарник не пересобирается и не изменяется
Пакет MUST NOT компилировать, патчить или strippровать бинарник: он поставляется как единый standalone-ELF, и установленный файл побайтово совпадает с ассетом релиза.

#### Scenario: Фазы сборки не запускаются
- **WHEN** выполнить `ebuild app-ai/openspec-bin/openspec-bin-2.3.0.ebuild unpack install`
- **THEN** фазы проходят без configure/compile, а в `${D}` появляются `usr/bin/openspec` и документация

#### Scenario: Бинарник совпадает с ассетом релиза
- **WHEN** установить пакет и посчитать `sha256sum /usr/bin/openspec`
- **THEN** хеш совпадает с бинарником из распакованного distfile этого ассета, Portage не применяет к нему strip
