# Spec Delta

## MODIFIED Requirements

### Requirement: Пакет доступен из оверлея
Оверлей `babylon_5` SHALL предоставлять пакет `app-ai/basalt-ampere` версии `0.12.0_p4`
(исходный тег апстрима-форка `v0.12.0-ampere.4`; маппинг `<base>_p<rev>` ↔
`v<base>-ampere.<rev>` документируется в эбилде) с корректным Manifest, лицензией
`MIT NVIDIA-CUDA`, `RESTRICT="bindist mirror"` и `KEYWORDS="~amd64"`, собираемый из исходников
GitHub без бинарных поставок.

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge app-ai/basalt-ampere`
- **THEN** Portage находит пакет `app-ai/basalt-ampere-0.12.0_p4`, скачивает исходный архив тега
  `v0.12.0-ampere.4` по SRC_URI и установка завершается без ошибок