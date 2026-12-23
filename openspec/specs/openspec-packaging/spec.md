# openspec-packaging Specification

## Purpose

Определяет наблюдаемое поведение пакета `app-ai/openspec-bin` в оверлее `babylon_5`: какой бинарный комплект он устанавливает, откуда берётся текст лицензии и каких системных интеграций пакет сознательно не делает (workflows и skills — дело пользователя и его проекта).

## Requirements

### Requirement: Пакет доступен из оверлея как бинарная поставка
Оверлей `babylon_5` SHALL предоставлять пакет `app-ai/openspec-bin` (версия 2.4.2, тег `v2.4.2`) с корректным Manifest, лицензией MIT и KEYWORDS `~amd64`: исполняемый файл берётся из готового архива GitHub Releases по SRC_URI с проверкой digest, без компиляции; текст лицензии MIT SHALL входить в пакет и получается raw-файлом `LICENSE` из репозитория на теге релиза (релизы OpenSpec не поставляют LICENSE ассетом).

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge app-ai/openspec-bin`
- **THEN** Portage находит пакет, скачивает архив релиза, проверяет хеши и завершает установку без ошибок

#### Scenario: Версия установленного CLI
- **WHEN** сразу после установки выполнить `/usr/bin/openspec --version`
- **THEN** CLI печатает `2.4.2` и завершается кодом 0

#### Scenario: Текст лицензии в пакете
- **WHEN** после установки выполнить `qlist app-ai/openspec-bin`
- **THEN** в составе пакета есть файл `/usr/share/doc/${PF}/LICENSE` с текстом MIT-лицензии

### Requirement: Выбор варианта бинарника libc
SRC_URI пакета SHALL выбирать ассет релиза по профилю машины: `amd64` + `elibc_glibc` (по умолчанию) или `elibc_musl`; каждый вариант — отдельный distfile с собственным digest. Других вариантов (например baseline-сборок) OpenSpec не публикует, и пакет их не объявляет.

#### Scenario: glibc-профиль
- **WHEN** пакет устанавливается на обычную glibc-систему `amd64`
- **THEN** скачанный и установленный бинарник — ассет `openspec-linux-x64.tar.gz`, `openspec --version` работает

#### Scenario: musl-профиль
- **WHEN** пакет устанавливается на musl-систему
- **THEN** скачанный и установленный бинарник — ассет `openspec-linux-x64-musl.tar.gz`, `openspec --version` работает

### Requirement: Готовый бинарник не пересобирается и не изменяется
Пакет MUST NOT компилировать, патчить или strippровать бинарник: он поставляется как единый standalone-ELF, и установленный файл побайтово совпадает с ассетом релиза.

#### Scenario: Фазы сборки не запускаются
- **WHEN** выполнить `ebuild app-ai/openspec-bin/openspec-bin-2.4.2.ebuild unpack install`
- **THEN** фазы проходят без configure/compile, а в `${D}` появляются `usr/bin/openspec` и документация

#### Scenario: Бинарник совпадает с ассетом релиза
- **WHEN** установить пакет и посчитать `sha256sum /usr/bin/openspec`
- **THEN** хеш совпадает с бинарником из распакованного distfile этого ассета, Portage не применяет к нему strip

### Requirement: Skills ставятся из самого CLI, без Git и сети
CLI из этого пакета SHALL устанавливать свои skills (включая router-skill `openspec` и reference-файлы, появившиеся в 2.2.0) из собственной поставки, а не клонированием репозитория: `openspec init` в проекте работает при недоступности GitHub.

#### Scenario: Init без сети
- **WHEN** в чистом каталоге проекта без доступа к GitHub выполнить `openspec init`
- **THEN** каталог `openspec/` создан, skills (router и рабочие skills профиля) установлены из бинарника, команда завершается кодом 0

### Requirement: Только бинарник, без системной интеграции
Пакет MUST NOT создавать системных пользователей/групп, каталоги в `/var/lib`, файлы в `/etc`, systemd-юниты и иную фоновую интеграцию: состав установленной системы — `/usr/bin/openspec` и файлы документации в `/usr/share/doc`. Инициализация проектов (`openspec init` / `openspec update`) — ответственность пользователя.

#### Scenario: Состав после установки
- **WHEN** после `emerge app-ai/openspec-bin` выполнить `qlist app-ai/openspec-bin`
- **THEN** список состоит только из `/usr/bin/openspec` и файлов в `/usr/share/doc/${PF}/` (LICENSE)

#### Scenario: Ноль фоновых сервисов
- **WHEN** после установки проверить `getent passwd openspec`, `/var/lib/openspec`, `/usr/lib/systemd/system/openspec.service`
- **THEN** ни один из этих путей не существует и ни один процесс openspec не запущен без действия пользователя
