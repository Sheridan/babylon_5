# Proposal

## Why

Инстансы Maya в оверлее ставятся headless-режимом (`maya-download-model`), и штатный сервис стартует с дефолтами движка: апстрим прямо требует прогонять калибровку вручную при остановленном сервисе (docs/SETUP.md — «Run the calibration once, by hand, first»: старт без наблюдателя калибровку пропускает и живёт с дефолтами, а юнит systemd стартует именно без наблюдателя). В оверлее нет ни одной команды, которая делает это безопасно — как root, от пользователя `maya`, по ран-конфигу инстанса, при остановленном юните; правка ран-конфига руками (резервы VRAM/RAM под другие задачи той же машины) незадокументирована и рассинхронизирует формат JSON. Одна команда по образцу существующих model-инструментов закрывает обе операции.

## What Changes

- Новый скрипт `files/maya-model-calibrate` → `/usr/bin/maya-model-calibrate`: калибровка установленной модели — оба апстрим-режима подряд (`maya --config <cfg> --speed-calibration --no-start`, затем `--calibrate --no-start`), от имени пользователя `maya`, при остановленном юните `maya@<id>` (запущенный инстанс — отказ с сообщением, как у `maya-rm-model`); незнакомый или недокачанный инстанс — отказ до запуска движка.
- Опции `--reserve-ram <size>` и `--reserve-vram <size>`: запись настроек резерва в ран-конфиг инстанса ДО калибровки (чтобы калибровка измеряла при том же бюджете), по таблицам апстрима:
  - VRAM — в `"args"` конфига, аргументом движка: `glm`/`qwen` → `--vram-reserve-mib` (MiB), `deepseek` → `--reserve-mib` (MiB), `minimax` → `--reserve-gb` (GiB), `hy4` → `--reserve-gb` (10⁹ Б); движки без такого ключа (`ik2`, `ling`, backend `metal`) — отказ до правки конфига;
  - RAM — в `"env"` конфига, ключом движка: `glm` → `MAYA_GLM_RAM_HEADROOM_GB` (ГиБ, «RAM left free for the system when the RAM tier is sized»), `qwen` → `MAYA_EXPERT_RAM_GB` (ГиБ, потолок RAM-тира экспертов), `ik2` → `IK2_PIN_CAP_GB` (ГиБ, потолок пиннинга); движки без ключа (`deepseek`, `minimax`, `hy4`, `ling`) — отказ до правки конфига;
  - `<size>` — число с суффиксом `M`/`G` (голое число = MiB для VRAM, ГиБ для RAM).
- `README.gentoo`: скрипт перечислен среди model-инструментов с примером.
- Эбилд: только строка установки файла. Каталог, systemd-шаблон и остальные скрипты НЕ меняются.

## Capabilities

### New Capabilities

(нет)

### Modified Capabilities

- `maya-model-management` (основная спека появится при архивации change `add-maya-ebuild`): дельта добавляет требования калибровки установленной модели и записи резервов памяти в ран-конфиг.

## Impact

- `app-ai/maya/files/maya-model-calibrate` (новый), `maya-<version>.ebuild` (одна строка `doexe`), `files/README.gentoo` (раздел инструмента).
- Апстрим-механика, на которой скрипт строится (дерево 1.1.93, проверено над тег-тарболом):
  - калибровка: `maya --config <cfg> --calibrate --no-start` и `--speed-calibration --no-start`; `calibrate_config()` dispatch по `config_family` — deepseek (`calibrate_ds4_config`), minimax (`prefill_calibration`), qwen (`qwen_draft_calibration`) измеряют, `hy4`/`ik2` отвечают «nothing to tune» (rc 0), backend `hip`/`metal` предупреждают и возвращают неудачу; `--calibrate` всегда спрашивает про занятость GPU (busy_skip), `--yes` отвечает по умолчанию;
  - VRAM-резервы: каноническая таблица апстрима `set_vram_reserve(args, family, mib)` — ровно те четыре ветки выше; `None` у inkling/metal;
  - RAM-резервы: `MAYA_GLM_RAM_HEADROOM_GB` (дефолт 6, ключ в `GLM_SETUP_ENV`), `MAYA_EXPERT_RAM_GB` (упоминается подсказкой установки Qwen), `IK2_PIN_CAP_GB`; у deepseek/minimax/hy4/ling прямого RAM-ключа апстрим не имеет;
  - ран-конфиг: `"args"` + `"env"`, формат `json.dumps(..., indent=1)`;
  - family инстанса даёт `maya-catalog show <id>` (`family=` строка) — ast-парсер, безопасен; setup id и есть id инстанса.
- Скрипт MUST NOT импортировать `maya.py`: import запускает machinery интерактивного установщика (то же ограничение, из-за которого `maya-catalog` парсит ast) — таблица резервов отражается в скрипте и сверяется с установленным `maya.py` (`set_vram_reserve`) при каждом bump.
- Hand-made инстансы вне каталога — out of scope: family не определить безопасно, отказ с сообщением.
- Не в рамках: bump до 1.1.93 (отдельный change `bump-maya-1-1-93`), патчи апстрима, калибровка нескольких инстансов за один запуск.
