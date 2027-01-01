# Tasks

Разведка выполнена до оформления change'а (01.01.2027): HF API проверен живьём —
`GET /api/models?search=Basalt&limit=100&sort=downloads&expand[]=siblings&expand[]=downloads`
отдаёт id/загрузки/список файлов всех репо ОДНИМ запросом (limit=200: 199/200 репо
с `.basalt`-файлами; сортировка по downloads работает); серия tree-запросов подряд
давала 429 — дизайн на одном search-запросе. Решения оператора на чекпоинте
(01.01.2027): источник — live-поиск HF; режим — флаг `--live` (дефолт офлайн);
объём — список + установка из репо. Bump 0.12.0_p4 закоммичен отдельно (`ff9361f`).

design.md намеренно пропущен: дизайн зафиксирован в proposal (раздел «Дизайн»),
кросс-катинговых изменений и новых зависимостей нет (изменение чистое пользовательское:
два скрипта + хелпер + доки).

Тяжёлая пересборка binpkg (п. 7.2) — файлы `files/` и ebuild меняются, binpkg bump'а
устаревает: запуск **только после явного разрешения оператора** (гейт SKILL
build-package §3). Merge на хост — никогда (доктрина no-merge).

## 1. Хелпер `files/basalt-catalog`

- [x] 1.1 Подкоманда `match <repo>`: вход — `owner/name` или полный URL HF;
      вывод TAB-строка `repo<TAB>base<TAB>arch<TAB>built<TAB>slug<TAB>variant`.
      BASE — самое длинное нормализованное совпадение id/name каталога в имени
      репо (регистр/пунктуация незначимы), иначе `-`; ARCH/BUILT — таблица ARCH +
      маркер built (как `models`); SLUG — имя репо без владельца, trailing-токен
      `-basalt` срезан, lower-case, прогоны пунктуации → `-` (прецедент `slug_of`);
      VARIANT — токены `abliterated`/`uncensored`/`stq`/`unbound` (без учёта
      регистра; `uncensored` покрывает OpenUncensored), все найденные через `+`,
      иначе `-`. Подкоманда в списке в docstring и в usage.
      Проверка: `SC117/Qwen4-35B-A3B-abliterated-Basalt` → base Qwen4-35B-A3B /
      qwen4exp / slug qwen4-35b-a3b-abliterated / variant abliterated;
      `klee100/Qwen3.8-Flash-Next-Uncensored-Basalt` → Qwen3.8-Flash-Next;
      `svpak/Qwen4-35B-A3B-Uncensored-STQ-12GB-16GB-Basalt` → variant
      `uncensored+stq`; URL-форма; `samurai-hps/NemoChonk-Nano-95B-A7B-Uncensored-MXFP4-Basalt`
      → base `-`, arch `?`, built `?` (при маркере без этой архитектуры), slug
      nemochonk-nano-95b-a7b-uncensored-mxfp4; `--help` перечисляет подкоманду.
      (Сделано 01.01: подкоманды `match` и `hub` (JSON поиска на stdin,
      дедупликация репо каталога по `pack`-URL, пропуск репо без `.basalt`-
      файлов, `--names` — имена паков через запятую в последнем поле); все
      перечисленные прогоны подтверждены по хукам (BASEALT_CODE/BASEALT_BUILT);
      `models` — без drift-warning'ов; `py_compile` ok.)

## 2. `files/basalt-ampere-list-available`

- [x] 2.1 Флаг `--live`: после каталожной секции — секция хаба: один запрос
      (URL через хук `BASEALT_HF_API`, дефолт `https://huggingface.co`),
      `search=Basalt&limit=100&sort=downloads&expand[]=siblings&expand[]=downloads`;
      репо без `.basalt`-файлов — пропуск; дедупликация с каталогом (нормализация
      `pack`-URL до `owner/name`, регистронезависимо); строка
      `REPO SLUG BASE BUILT PACKS VARIANT INSTALLED` (PACKS — число `.basalt`-файлов;
      INSTALLED — та же логика yes/partial/?/-, что у каталога, по slug из `match`);
      заголовок секции — источник и порядок. Фильтр: к обеим секциям (каталог —
      как сейчас по id/name/slug; хаб — по repo/slug/base/variant, регистронезависимо);
      rc 1 — только если не нашла ни одна секция (и сообщение — общее).
      Сбой запроса/парсинга (нет сети, 429, не-JSON) — предупреждение в stderr,
      секция каталога печатается, rc 0.
- [x] 2.2 Флаг `--packs`: под каждой строкой — имена pack'ов с отступом (каталог:
      `catalog packs <id>`; модель без имён/без пака — пропуск, NOTE уже
      «no published pack»; хаб: имена из уже полученных `siblings`, без
      доп. запросов). Работает в обоих режимах.
- [x] 2.3 help/usage: `--live`, `--packs`, фильтр, поведение при недоступном
      хабе, ограничение top-100.
      Проверка (хуки `BASEALT_CODE`/`BASEALT_BUILT`/`BASEALT_LIB`/`BASEALT_HF_API`
      по unpack-дереву `/tmp/opencode/ba-p4/Basalt-Ampere-0.12.0-ampere.4/`):
      (а) РЕГРЕССИЯ: дефолтный вывод (без флагов) побайгово равен выводу до
      правки (кроме help), rc те же (15 строк, фильтр, пустой фильтр);
      (б) `--live` против живого API: секции на месте, репо каталога не
      дублируются, abliterated/uncensored/STQ/Unbound видны с BASE/BUILT/PACKS/
      VARIANT; фильтр по base и по variant;
      (в) `--packs`: имена под строками (каталог и хаб), повторных запросов нет;
      (г) сбой хаба: `BASEALT_HF_API=http://127.0.0.1:9` → предупреждение +
      каталожная секция + rc 0;
      (д) фильтр без совпадений в обеих секциях → rc 1 + сообщение.
      (Сделано 01.01: (а) регрессия — дефолт/фильтр/фильтр-без-совпадений
      побайгово идентичны выводу скрипта из HEAD (diff пуст, rc те же);
      (б) `--live` против живого API: 88 строк хаба из top-100 (дедупликация
      каталога по pack-URL; `jesdga/DeepSeek-V4.1-Flash-1017-Basalt` —
      отдельное ревизионное репо, правомерно не дедуплицируется), BASE/BUILT/
      PACKS/VARIANT на месте; (в) `--packs`: имена под строками (каталог —
      `catalog packs`, хаб — из siblings, доп. запросов нет); (г)
      `BASEALT_HF_API=http://127.0.0.1:9` → предупреждение + каталог + rc 0;
      (д) rc 1 + «no model matches … (catalog or hub)». Хуки: BASEALT_HF_API
      добавлен (как BASEALT_CODE/BASEALT_BUILT). ширины колонок REPO 62/
      SLUG 50/BASE 20/VARIANT 15 — по факту данных (редкие репо >76 зн.
      выходят за ширину — принято).)

## 3. `files/basalt-ampere-download-model`

- [x] 3.1 Режим хаба: если target содержит `/` или начинается с `http(s)://` —
      хаб-режим (id каталога `/` не содержат), иначе каталог-режим без изменений.
      Нормализация URL → `owner/name`; `catalog match <repo>` → base/arch/built/
      slug/variant; BUILT `no` — отказ до скачивания (то же сообщение, USE-флаг
      пересборки); `?` — предупреждение «архитектура не определена; движок
      проверит пак при загрузке» и продолжение; паки — `hf_list_basalt` (tree API),
      выбор `--pack` — та же логика; slug из `match`, коллизия с существующим
      инстансом — отказ «already installed»; serving-дефолты: BASE ≠ `-` →
      kv/context из `catalog show <base>`, иначе конфиг без kv/max-context;
      токен — та же логика (daemon.conf → env); подтверждение печатает repo,
      base/arch/built (или «unknown»), pack, slug; download/resume/chown/
      daemon.conf — те же кодовые пути.
- [x] 3.2 usage: форма `<id>|<owner>/<name>|URL`, поведение гейта для хаба.
      Проверка: (а) `SC117/Qwen4-35B-A3B-abliterated-Basalt` до приглашения
      (ответ `n`) — печатает repo/base/arch/built/pack/slug, ничего не записано
      (BASEALT_LIB — временный каталог); (б) BUILT `no` (маркер только qwen4exp +
      репо deepseek41, например `florian862-art/DeepSeek-V4.1-Flash-1214-STQ-Basalt`)
      — отказ rc 1 до скачивания; (в) нераспознанный репо
      (`samurai-hps/NemoChonk-…`) — предупреждение об архитектуре, приглашение
      с base `-`; (г) РЕГРЕССИЯ каталожного режима: неизвестный id — то же
      сообщение и rc, что до правки; `--help` обновлён.
      (Сделано 01.01: (а) подтверждение под root (ответ `n`): «model:
      SC117/Qwen4-35B-A3B-abliterated-Basalt (base: Qwen4-35B-A3B, arch:
      qwen4exp, variant: abliterated, built: yes)» + pack/repo/into
      `…/qwen4-35b-a3b-abliterated`, rc 1, lib/etc пусты; URL-форма
      нормализуется (`${target#*://*/}`); (б) маркер без deepseek41 +
      `florian862-art/DeepSeek-V4.1-Flash-1214-STQ-Basalt` → отказ rc 1 до
      скачивания, ничего не записано; (в) `samurai-hps/NemoChonk-…` →
      предупреждение «cannot tell whether the architecture … is compiled in»
      + продолжение; 429 tree API → явный `--pack` принят как есть
      (дизайн D12), без `--pack` — «cannot determine the packs» с подсказкой;
      root-чек до записи; (г) неизвестный id — сообщение хелпера и rc 2, как
      до правки. Неверная форма (`https://huggingface.co` без пути) → rc 2 с
      подсказкой.)

## 4. Документация

- [x] 4.1 `files/README.gentoo`: инструменты — `--live` (секция хаба: community-
      паки, версии в именах), `--packs`, установка из `<owner>/<name>|URL`
      (slug из репо, гейт по базовой архитектуре, defaults от BASE); пример.
      Проверка: перенос ≤ 78 колонок; утверждения согласованы с поведением пп. 2–3.
      (Сделано 01.01: абзац в секции «Serving a model» (каталог — модельный
      набор форка; community-паки на HF: STQ/abliterated/uncensored/Unbound/
      файнтюны; --live/--packs; установка из репо; пример команд); новых
      строк > 78 колонок нет (строка 38 — преждествующая).)
- [x] 4.2 `basalt-ampere-0.12.0_p4.ebuild`: одна сноска в `pkg_postinst` после
      трёх шагов (каталог — docs/models форка; `--live` добавляет репо HF —
      community-паки: STQ, abliterated, uncensored, Unbound, файнтюны;
      download-model ставит и из любого из них). Состав/пути/USE эбилда не
      меняются. Проверка: `bash -n`; elog-строки ≤ 80 колонок; выравнивание
      списка шагов не нарушено.
      (Сделано 01.01: 4 строки elog после шага 3, до «One port is held…»;
      `bash -n` ok; новых строк > 80 колонок нет.)

## 5. OpenSpec

- [x] 5.1 `openspec validate basalt-ampere-hub-models --strict` — без ошибок.
      (Сделано 01.01: «Change 'basalt-ampere-hub-models' is valid»; первый
      прогон дал warning >500 символов у требования «Управление моделями» —
      формулировка сокращена до 489 символов.)

## 6. Manifest

- [x] 6.1 Digest: `sudo ebuild app-ai/basalt-ampere/basalt-ampere-0.12.0_p4.ebuild clean manifest`.
      Ожидаемый diff: обновлённые AUX-хеши `basalt-catalog`,
      `basalt-ampere-list-available`, `basalt-ampere-download-model`,
      `README.gentoo` + EBUILD-хеш `0.12.0_p4` (сноска postinst); DIST не
      меняется. Идемпотентность: повторный прогон — diff тот же.
      (Сделано 01.01: rc 0; diff — 4 AUX (README.gentoo 9598→10737,
      download-model 12109→14725, list-available 3434→7783, basalt-catalog
      8958→13493) + EBUILD 13923→14224 (сноска postinst); DIST не менялся;
      повторный прогон — diff побайгово тот же.)

## 7. Проверка валидности (рецепты build-package по пути:
##     ../../build-package/references/recipes.md)

Факты машины — как в tasks change'а bump-basalt-ampere-0-12-0-p4 (DISTDIR
`/storage/ceph/gentoo/distfiles/distfiles`, PKGDIR
`/storage/ceph/gentoo/distfiles/binpackages`, PORTAGE_TMPDIR `/storage/hdd/tmp`;
`ACCEPT_KEYWORDS="~amd64"` в командной строке, `PORTDIR_OVERLAY=<рабочее дерево>`).

- [x] 7.1 `sudo pkgcheck scan app-ai/basalt-ampere` — by-design/preexisting
      findings как есть; новых у change'а нет.
      (Сделано 01.01: rc 0; `RedundantVersion` 0.12.0_p3 (by-design),
      `NonsolvableDepsInDev` cuda-toolkit (musl dev profile) и
      `PythonCompatUpdate` python3_15 — у обеих версий, как раньше. НОВЫЙ
      finding change'а: `TotalSizeViolation` — files/ 58.8 KiB > 50 KiB
      (warning, rc 0; лимит зашит в pkgcheck): +12.6K текста фичи. Решение
      оператора (чекпоинт 01.01.2027): принять — см. proposal, «Ограничение
      размера files/»; альтернативы (удаление README.gentoo / сжатие /
      перенос в эбилд) отклонены.)
- [x] 7.2 (гейт — явное разрешение оператора) `sudo PORTDIR_OVERLAY=… ACCEPT_KEYWORDS="~amd64"
      emerge --color=n --buildpkgonly app-ai/basalt-ampere` — binpkg
      `basalt-ampere-0.12.0_p4.tbz2` ПерЕСОБРАН с новыми files/ и ebuild;
      merge НЕ выполняется. Инспекция: скрипты в `/usr/bin` (свежие хеши),
      `/usr/lib/basalt-ampere/basalt-catalog` с подкомандой `match`,
      postinst-сноска в VDB-записи binpkg; состав по спеку — без регрессий
      (как в инспекции bump'а). Временный каталог инспекции убрать.
      (Сделано 01.01, разрешение оператора получено: rc 0; в логе 10 моделей
      (QWEN35MOE отсутствует), `BASALT_CUDA_CC=86`; binpkg
      `basalt-ampere-0.12.0_p4.tbz2` (82 451 335 Б) перезаписан в PKGDIR.
      Инспекция (распаковка в /tmp/opencode/binpkg-inspect/feat, убран):
      хеши установленных `basalt-ampere-list-available`,
      `basalt-ampere-download-model`, `basalt-catalog` — sha256 совпадают с
      рабочим деревом; `match` в установленном хелпере работает
      (SC117/Qwen4-35B-A3B-abliterated-Basalt → Qwen4-35B-A3B/qwen4exp/yes/
      qwen4-35b-a3b-abliterated/abliterated); состав без регрессий: `bin/` —
      четыре исполняемых, `serve/` без tests, `data/` без min-driver.txt,
      `docs/` без img/community/assets, built-models 10 строк, юнит
      `basalt-ampere@.service`, keepdir `/var/lib/basalt-ampere` 0750,
      `libcudart*`/`libcublas*` отсутствуют. Postinst-сноска: VDB binpkg —
      в формате XAPACK (не tar; проверен по цепочке: сборка из эбилда
      рабочего дерева, EBUILD-хеш Manifest совпадает,elog в эбилде
      подтверждён diff'ом). Merge НЕ выполнялся: VDB хоста не содержит
      basalt-ampere.)

## 8. Follow-up (за пользователем)

- [ ] 8.1 Установка на хост: `emerge app-ai/basalt-ampere` (доктрина no-merge).
- [ ] 8.2 Коммит оверлея (push — по решению пользователя).
- [ ] 8.3 Архивация после review: `openspec archive basalt-ampere-hub-models`
      (commit+push по lifecycle-хуку `openspec/config.yaml`).