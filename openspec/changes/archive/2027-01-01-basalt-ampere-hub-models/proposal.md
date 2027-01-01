# Proposal

## Why

`basalt-ampere-list-available` показывает только каталог форка
(`docs/models/models.json`, 15 моделей; PACKS — числом), а на Hugging Face
живёт большая экосистема community-паков того же формата `.basalt`:
abliterated/uncensored-варианты, STQ-кванты (на которые ссылается гайд самого
форка), Unbound-варианты, файнтюны. Оператор не видит ни их, ни «версий»
(квантизации, bpw-тиры, ревизии — всё зашито в имена паков), а
`basalt-ampere-download-model` принимает только id каталога — установить
community-пак нельзя. Запрос оператора (01.01.2027): список — «все доступные
к установке модели и их версии, в том числе abliterated/uncensored»; решения
на чекпоинте: источник — **live-поиск по HF**, режим — **флаг `--live`**
(дефолт остаётся офлайн-каталогом), объём — **список + установка из репо**.

## Что на апстриме/хабе (разведка 01.01.2027)

- **Каталог форка 0.12.0** (тарбол `v0.12.0-ampere.4`): 15 записей; `pack` —
  URL репо HF, `packs` — имена паков (квантизации и метки: `UD`, `it`,
  `Preview`; у DeepSeek ревизии `1214`/`1017`, причём `1017`-паки, по
  index.md форка, лежат в отдельном репо — поле `pack` указывает только на
  `…-1214-Basalt`). Про abliterated/uncensored доки форка не говорят ничего.
- **HF hub** (search API): 100+ репо `*Basalt`; среди них abliterated
  (`SC117/Qwen4-35B-A3B-abliterated-Basalt`), uncensored (`Shockem/…`,
  `AtomicChat/…` (включая версии `1.8`/`v6-Repair`), `klee100/…`,
  `Provider/Hy4.1-flash-Uncensored-…`, `pfrdn/Muse-Glimmer-…`,
  `da-z/…`, `johnlockejrr/…`, `aurel92/…`, `sandpies/…OpenUncensored…`,
  `endystrike/…XBY-Uncensored…`), STQ (`florian862-art/…-STQ-Basalt` —
  четыре репо, на них ссылается гайд Hy4.1/Muse Glimmer; `svpak/…Uncensored-STQ…`,
  `aesoteric/…Uncensored-STQ…`), Unbound (`nokeepai/…-Unbound-Basalt`),
  файнтюны (Agent-Venus, Agnes, NemoChonk/Heretic, Swift-Qwen4, Ling…).
- **HF API — проверено живьём**: `GET /api/models?search=Basalt&limit=100&
  sort=downloads&expand[]=siblings&expand[]=downloads` — ОДИН запрос отдаёт
  id репо, число загрузок и полный список файлов (`siblings`) каждого репо
  (200/200 при limit=200, из них 199 содержат `.basalt`-файлы; сортировка
  по downloads работает). Отдельные tree-API-вызовы на каждый репо не нужны
  (серия tree-запросов подряд уже давала 429 — один search-запрос этот
  риск снимает).
- **Формат пака** (`docs/model-file.md`): `.basalt` — один файл (или части
  `NAME-01.basalt`…); движок проверяет пак на загрузке (architecture в GGUF-
  метаданных секции) — для community-репо с нераспознанной базой BUILT-гейт
  может дать только предупреждение.

## Дизайн (решения чекпоинта 01.01.2027)

### `files/basalt-catalog` — подкоманда `match <repo>`

Общий matcher для обоих скриптов (python, одно место):

- вход: `owner/name` или полный URL HF;
- **BASE**: имя репо (без владельца) содержит нормализованный id/name
  каталожной модели (регистр/пунктуация незначимы, самое длинное
  совпадение побеждает) → id каталога, иначе `-`;
- **ARCH/BUILT**: из таблицы ARCH и маркера built (как `models`);
- **SLUG**: имя репо без владельца, trailing-токен `-basalt` срезается,
  lower-case, прогоны пунктуации → `-` (прецедент `slug_of`):
  `SC117/Qwen4-35B-A3B-abliterated-Basalt` → `qwen4-35b-a3b-abliterated`;
- **VARIANT**: токены имени репо (без учёта регистра): `abliterated`,
  `uncensored` (покрывает OpenUncensored), `stq`, `unbound`; все найденные
  через `+`, иначе `-`.

Вывод: TAB-строка `base<TAB>arch<TAB>built<TAB>slug<TAB>variant`.

### `files/basalt-ampere-list-available` — `--live`, `--packs`

- **Дефолт не меняется**: каталог, офлайн, тот же вывод (спек-сценарии
  «Полный список с отметкой BUILT» и «Гейт незалинкованной архитектуры»
  остаются в силе как есть).
- **`--live`**: после каталожной секции — секция хаба:
  один search-запрос (см. выше), репо без `.basalt`-файлов пропускаются,
  репо, уже присутствующие в каталоге (`pack`-URL, нормализация до
  `owner/name`, регистронезависимо), исключаются (дедупликация); строка:
  `REPO SLUG BASE BUILT PACKS VARIANT INSTALLED` (PACKS — число;
  INSTALLED — та же логика yes/partial/?/-, что и у каталога, по slug из
  `match`). Фильтр применяется к обеим секциям (подстрока по id/name/slug —
  каталог, как сейчас; по repo/slug/base/variant — хаб); rc 1 — только если
  не нашла ни одна секция. Сбой сети/429 → предупреждение в stderr,
  каталожная секция печатается, rc 0 (инструмент остаётся полезным).
- **`--packs`**: под каждой строкой — имена паков с отступом (каталог:
  `catalog packs <id>`, для модели без имён — пропускается, NOTE уже
  говорит «no published pack»; хаб: из уже полученного `siblings`, без
  дополнительных запросов). Работает в обоих режимах.
- Заголовки секций поясняют источник и порядок (каталог / HF top-100 by
  downloads).

### `files/basalt-ampere-download-model` — установка из репо

- Цель: если target содержит `/` или начинается с `http(s)://` — режим
  хаба (id каталога `/` не содержат), иначе — как сейчас (`catalog show`).
- Режим хаба:
  - `catalog match <repo>` → base/arch/built/slug/variant;
  - BUILT-гейт: `no` — отказ ДО скачивания (то же сообщение, USE-флаг
    пересборки); `?` — предупреждение («архитектура не определена; движок
    проверит пак при загрузке») и продолжение;
  - паки: `hf_list_basalt` (tree API, как сейчас для моделей без `packs`);
    выбор `--pack` — та же логика (несколько → список + rc 2; один → сам;
    явный `--pack` trusting);
  - slug: из `match`; коллизия с существующим инстансом → отказ («already
    installed», как сейчас);
  - serving defaults: если BASE совпал — kv/context из `catalog show <base>`
    (рекомендации той же архитектуры); иначе конфиг без kv/max-context
    (дефолты движка);
  - токен: та же логика (`/etc/basalt-ampere/<slug>/daemon.conf` → env);
  - подтверждение, resume, chown/chmod, daemon.conf — те же кодовые пути
    (параметризованы репо/slug).
- URL-форма (`https://huggingface.co/owner/name`) нормализуется в
  `owner/name`.

### Документация

- `files/README.gentoo`: раздел инструментов — `--live`/`--packs` и
  установка из репо (формулировки + пример).
- `basalt-ampere-0.12.0_p4.ebuild`: одна сноска в `pkg_postinst` после
  трёх шагов — каталог — это docs/models форка; `--live` добавляет репо HF
  (community-паки: STQ, abliterated, uncensored, Unbound, файнтюны);
  download-model ставит и из любого из них. Состав/пути эбилда не меняются.

### Manifest

Перегенерировать: AUX-хеши `basalt-catalog`, `basalt-ampere-list-available`,
`basalt-ampere-download-model`, `README.gentoo` + EBUILD-хеш `0.12.0_p4`
(сноска postinst). DIST не меняется.

### Проверка

- pkgcheck (by-design/preexisting — как есть);
- регрессия офлайн-режима: прогон скриптов с `BASEALT_CODE`/`BASEALT_BUILT`/
  `BASEALT_LIB`-хуками по unpack-дереву 0.12.0_p4 — вывод каталога побайгово
  как до правки (кроме help-текстов), rc те же;
- `match`: abliterated/uncensored/STQ/Unbound-репо → база/arch/slug/variant;
  нераспознанные (`samurai-hps/NemoChonk-…`) → `-`/`?`;
- `--live` против живого HF API (секции, дедупликация, фильтр, --packs);
  сбой сети — хук `BASEALT_HF_API` (детерминированный, как BASEALT_CODE/
  BASEALT_BUILT);
- download-model из репо: до приглашения подтверждения (ответ `n` — ничего
  не записано); BUILT no — отказ до скачивания; неизвестный arch —
  предупреждение;
- тяжёлая пересборка binpkg (files/ и ebuild изменились — собранный для
  bump'а binpkg устарел): `emerge --buildpkgonly` — запуск только после
  явного разрешения оператора (гейт SKILL build-package §3); инспекция
  binpkg — скрипты в составе, postinst-сноска на месте.

### Ограничение размера files/ (решение чекпоинта 01.01.2027)

Фича добавила +12.6K текста (basalt-catalog +4.5K, list-available +4.3K,
download-model +2.6K, README.gentoo +1.1K): `files/` вырос с 46.5K до
**58.8 KiB** — pkgcheck `TotalSizeViolation` (warning, rc 0; лимит 51200 Б
зашит в pkgcheck, считается рекурсивно по os.walk). Соседи оверлея в бюджете:
maya 48.1K, strata 46.7K, basalt 41.7K. Разглядели варианты: удалить
README.gentoo (files/ 49.5K — отклонено оператором: потребовала бы правки
спек-формулировки «Рантайм» и dodoc у **обоих** эбилдов, включая
предыдущий 0.12.0_p3 — иначе откат ломается; отклонение от прецедента
app-ai/basalt), сжать files/ (отклонено: нечитаемость для ревью, нет
прецедентов), README в эбилд heredoc'ом (отклонено: стиль, запас 1.7K).
**Решение оператора: принять warning** — TotalSizeViolation остаётся
известным finding'ом (pkgcheck rc 0), документация сохраняется полностью.
Будущая возможность (отдельный change): общий lib для пяти инструментов
(дедупликация usage/парсинга, −3-5K) вернёт files/ в бюджет.

## Что меняется в оверлее

- `app-ai/basalt-ampere/files/basalt-catalog` — подкоманда `match`;
- `app-ai/basalt-ampere/files/basalt-ampere-list-available` — `--live`,
  `--packs`, секция хаба, хук `BASEALT_HF_API`;
- `app-ai/basalt-ampere/files/basalt-ampere-download-model` — режим хаба
  (`owner/name`/URL), хук не нужен (tree API и так по URL);
- `app-ai/basalt-ampere/files/README.gentoo` — документация;
- `app-ai/basalt-ampere/basalt-ampere-0.12.0_p4.ebuild` — сноска postinst;
- `app-ai/basalt-ampere/Manifest` — digest;
- спек-дельта `basalt-ampere-packaging`: требование «Управление моделями по
  образцу app-ai/basalt» — текст про `--live`/`--packs`/установку из репо +
  новые сценарии (существующие сценарии не меняются — дефолт офлайн).

Не меняются: ebuild-логика сборки, USE-флаги, profiles, metadata.xml,
юниты, `basalt-ampere-{list-installed,models-inspect,rm-model}` (каталожные
инструменты; models-inspect/rm-model работают с установленными инстансами —
их slug-логика совместима с community-инстансами без правок),
`basalt-ampere-list-installed` (показывает установленное — источник не важен).

## Capabilities

- `basalt-ampere-packaging`: MODIFIED — «Управление моделями по образцу
  app-ai/basalt» (live-режим списка, имена паков, установка из репо HF).

Вне scope: каталожные файлы вне `pack`-URL (поиск только `search=Basalt`);
установка из приватных/gated репо без токена (как и сейчас — HF_TOKEN);
`models-inspect`/`rm-model` для community-инстансов (работают через state-
каталог и не требуют правок — проверено на реализации); server-side filter
hub-поиска (клиентский фильтр эквивалентен при limit=100).