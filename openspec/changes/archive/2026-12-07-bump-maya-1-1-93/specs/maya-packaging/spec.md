# maya-packaging — delta

## MODIFIED Requirements

### Requirement: Пакет доступен из оверлея
Оверлей `babylon_5` SHALL предоставлять пакет `app-ai/maya` версии 1.1.93 (исходный тег `v1.1.93`) с корректным Manifest, лицензией MIT и KEYWORDS `~amd64`, собираемый из исходников GitHub без бинарных поставок.

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge app-ai/maya`
- **THEN** Portage находит пакет `app-ai/maya-1.1.93`, скачивает исходные архивы по SRC_URI и установка завершается без ошибок

#### Scenario: Версия установленного дерева
- **WHEN** сразу после установки прочитать `cat /opt/maya/VERSION` (у CLI апстрима нет флага `--version`; версию печатает файл `VERSION` дерева)
- **THEN** файл содержит `1.1.93`

#### Scenario: Пред-собранные движки штампованы новым деревом
- **WHEN** после установки выполнить `maya --setup --model glm-maya-xs --yes --no-start` на свежей системе
- **THEN** headless-установка отвечает «engine already compiled» (штампы `MAYA-BUILD.json` засеяны над деревом 1.1.93), не вызывает компилятор, pip или git и создаёт конфигурацию модели
