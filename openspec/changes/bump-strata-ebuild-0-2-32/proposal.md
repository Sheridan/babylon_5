# Proposal

## Why

Апстрим выпустил Strata 0.2.32 (тег `v0.2.32`, движок 0.1.81, Control 0.1.82) с решением «one engine» (owner, 14.12.2026): на NVIDIA все кейсы Qwen4-35B-A3B — и `.strata`-тиры, и GGUF-сборки — работают на основном движке `strata` (q4_lite-геометрия + Q4S-тир в page-locked RAM), а отдельный хост `strata-q4-lite` остался только у AMD (hip). Эбилд 0.2.30 собирает и упаковывает хост для cuda тоже, а `package_engine.py` 0.1.81 апстрима теперь отклоняет q4_lite-пакет cuda с `strata-q4-lite` внутри (`Q4LITE_PACKAGE_BACKENDS = ("hip",)`): без правки эбилда сборка 0.2.32 с `USE=cuda` падает на пакетировании shape-компонента.

## What Changes

- `app-ai/strata/strata-0.2.32.ebuild` (переименование с 0.2.30):
  - cuda: не конфигурировать и не компилировать дерево standalone-хоста (`engine/src/q4lite`), не передавать `--include strata-q4-lite` при пакетировании shape-компонента, проверку `strata-q4-lite --version` ограничить hip; проверку `strata --geometry → q4_lite` оставить для обоих бэкендов.
  - hip: без изменений (хост по-прежнему собирается и упаковывается).
  - Комментарии про сборки формы (drift audit 1.2a → one engine) и версия движка в описании сценариев.
- `Manifest`: запись дистрибутива `strata-0.2.32.tar.gz` (тарбол тега существует, проверен).
- `files/README.gentoo`: ссылки на версию пакета, описание shape-компонента (на cuda без хоста `strata-q4-lite`; инстансы Qwen4 работают на его `strata`), упоминание старых копий в state-каталоге.
- `pkg_postinst`: текст про one-engine (сохранённые инстансы на `strata-q4-lite` переезжают на main route сами при первом Load / `strata update`, ничего не скачивая; на cuda shape-компонент больше не несёт хост) и упоминание, что после апгрейда старая копия shape-компонента (0.1.79) остаётся в `/var/lib/strata/.local/share/strata/components/shapes/q4_lite/engine/` — побеждает новейшая, старая удаляется вручную. BREAKING-уведомление про статический `strata.service` остаётся (требование спеки «Апгрейд поверх статического сервиса»).
- НЕ меняются (проверено против дерева 0.2.32): встроенный `strata-catalog` (работает: 22 сборки вместо 12, sycl-фильтр по backends действующий, формат вывода тот же), скрипты моделей (`setup.py`: все используемые флаги на месте, ничего не удалено; word table по умолчанию `default` — `--yes` качает ровно каталожные объёмы), `strata.template.service` (аргументы `serve --profile --host --port` идентичны), `strata-engine-register` (без хардкода версий), `strata-model-instance.conf`, `library_check.py` (апстримов `binary_deps` не менялся).

## Capabilities

### New Capabilities

(нет)

### Modified Capabilities

- `strata-packaging`: версия пакета 0.2.30 → 0.2.32 (требование «Пакет доступен из оверлея»); поведение shape-компонента на cuda — компонент `strata-q4-lite` устанавливается, но без программы `strata-q4-lite` внутри, инстансы Qwen4 работают на его `strata` (main route) (требование «Компонент движка формы модели собирается локально»).

## Impact

- `app-ai/strata/strata-0.2.32.ebuild`, `app-ai/strata/Manifest`, `app-ai/strata/files/README.gentoo`.
- Сборка: на cuda на одно дерево меньше (без хоста); версии в компонентах 0.1.81 (читаются из `engine/CMakeLists.txt` эбилдом автоматически); манифест shape-компонента получает слова возможности `strata_on_main`, `strata_q4s_tier`, `strata_spec_long_ctx` от апстримовского `package_engine.py` сам.
- Живой инстанс `strata@qwen4-35b-a3b-ud-q4_k_xl` (GGUF): после merge `engine-register` перерегистрирует новый компонент; run-config хранит в `exe` ссылку на компонент (`engine_exe` → `program_reference`/`shape_engine.reference`), а не абсолютный путь, — `serve` перерешит её на новой запуск.
- Активный change `add-strata-model-calibrate` не затронут (`calibration_targets()` в 0.2.32 по-прежнему пропускает QWEN4_FAMILIES), но его Impact ссылается на `strata-0.2.28.ebuild` — фактический файл будет 0.2.32.
- Out of scope: чистка старых shape-копий в `strata-engine-register` (решение владельца — только упоминание в постинсте), ширины колонок `strata-list-available` под длинные новые имена, переменные `--min-runtime`/`min_driver` (решения — в design).