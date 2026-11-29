# Tasks

## 1. Зонды перед правкой эбилда

- [x] 1.1 Выяснить, какие источники видеокарты доступны внутри песочницы Portage: scratch-эбилд, который в `src_compile` пробует `nvidia-smi --query-gpu=compute_cap` и чтение capability через `libcuda.so.1` (`cuInit`/`cuDeviceGetAttribute`), и пишет результат в `${T}`; вывод обоих проб зафиксировать в заметках этой задачи (он определяет, что попадёт в README по D1)
      - Змер 29.11, scratch-оверлей `dev-probe/probe-arch`: в `src_compile`/`src_unpack` (uid 250 `portage`, песочница) `/dev/nvidia*` и `/proc/driver/nvidia/gpus` видны, но `nvidia-smi` → `Failed to initialize NVML: Insufficient Permissions` (rc=4), `libcuda` → `cuInit rc: 304`.
      - В `pkg_pretend` (uid 0, без песочницы) оба источника работают: `nvidia-smi` → `12.0` (rc=0), `libcuda` → capability `12 0`.
      - `${T}` переносить значение нельзя: записанный в `pkg_pretend` файл к `src_unpack` отсутствует; файл уровнем выше (`${PORTAGE_TMPDIR}/…`, через `addwrite`) читается в `src_unpack`. → D1 уточнена.
- [x] 1.2 Проверить, что CMake принимает суффикс `-native` и что код upstream его не переопределяет: конфигурация дерева движка и дерева `terminal/tools/vision` с `-DCMAKE_CUDA_ARCHITECTURES=120-native`; в сгенерированных правилах присутствует `code=sm_120` и отсутствуют `compute_120`
      - Змер 29.11 (CMake 4.3.4): `120-native` отвергается (`CMakeCUDAArchitecturesValidate.cmake`: допустимы целое, `-real`, `-virtual`, `all`, `all-major`, `native`) → механизм «только SASS» — `120-real`, D2 уточнена.
      - Движок с `120-real`: `--generate-code=arch=compute_120,code=[sm_120]` (без PTX), тогда как голое `120` даёт `code=[compute_120,sm_120]`; upstream-тест `ink_sm120a` добавляет `arch=compute_120a,code=[sm_120a]` и списка не переопределяет.
      - Vision с `120-real`: тот же `code=[sm_120]`; значение `native` принимается, но правил с `--generate-code` не даёт (архитектура требовалась бы на сборке) → для песочницы не годится.
- [x] 1.3 Проверить передачу флагов пользователю в `nvcc`: в scratch-конфигурации `-DCMAKE_CUDA_FLAGS=-Xcompiler=-march=native` даёт в правилах компиляции `.cu` этот флаг, а `nvcc fatal: Unknown option '-march=native'` не появляется
      - Змер 29.11: `-DCMAKE_CUDA_FLAGS=-Xcompiler=-march=native,-O2` попадает в 95 из 96 правил компиляции `.cu`; ошибки `Unknown option` нет.
      - На цели `strata_inkling_cuda` upstream сам дописывает `-Xcompiler=-msse4.2,-mno-avx,-mno-avx2,-mno-fma,-mno-f16c` (`src/inkling2/cuda/CMakeLists.txt:91-96`, ISA-пол при `STRATA_PORTABLE=ON`) — он идёт после наших флагов, то есть пол сохраняется и наша передача ему не мешает.

## 2. Эбилд: целевое оборудование и хост-компилятор

- [x] 2.1 Переписать определение архитектуры по D1/D2 (`pkg_pretend` определяет карту вне песочницы и пишет значение в `${PORTAGE_TMPDIR}`, `src_configure` читает его; суффикс `-real` с переключателем `STRATA_CUDA_PTX`) и добавить `ewarn` fallback; проверить контрольной сборкой `-B --buildpkgonly`: `BUILD.json` содержит `archs` из одного значения, `cuobjdump --list-elf` даёт одну архитектуру, `cuobjdump --list-ptx` пуст
      - Змер 29.11 (`/etc/portage/package.env/strata` убран, то есть сборка шла именно через определение): в команде `cmake` — `-DCMAKE_CUDA_ARCHITECTURES=120-real`, `ewarn` про fallback не появился.
      - `BUILD.json` собранного комплекта: `"archs": [120]`, `"ptx": false`, `"vision_archs": "120"`; `cuobjdump --list-elf` — 60 записей `sm_120` и ничего другого, `cuobjdump --list-ptx` — 0 записей (у `strata-vision` та же картина: 1 запись `sm_120`, PTX нет).
      - Размер движка 46 704 024 Б (было 66 054 328 Б с `120` и PTX-набором до этого), дерево `/usr/lib/strata` в образе пакета 627M.
- [x] 2.2 Убрать пин слота gcc и вычислять границу по D4 (чтение `host_config.h`, выбор наибольшего подходящего установленного компилятора, `STRATA_CUDA_HOST_GCC` как переопределение, `die` с диапазоном при отсутствии подходящего); проверить: в `DEPEND` пересобираемого эбилда нет `gcc:14`, в команде `cmake` виден `CMAKE_CUDA_HOST_COMPILER` выбранной версии, а с `STRATA_CUDA_HOST_GCC=16` там `gcc-16`
      - `DEPEND` : `cuda? ( >=dev-util/nvidia-cuda-toolkit-12.8 sys-devel/gcc )` — слота нет.
      - Змер 29.11, `/tmp/opencode/test-gcc-flags.sh` (функции взяты из эбилда, 11 проверок): `host_config.h` тулкита 13.5 даёт `#if __GNUC__ > 16` → граница 16; без переопределения выбирается 16 (самый новый установленный из подходящих), с `STRATA_CUDA_HOST_GCC=15` — 15; отсутствующий слот → возврат 2, отсутствие подходящего → возврат 1 (сообщение с диапазоном формирует `src_configure`).
      - В сборке `-r2`: `-DCMAKE_CUDA_HOST_COMPILER=x86_64-pc-linux-gnu-gcc-16`.
- [x] 2.3 Реализовать передачу подмножества `CXXFLAGS` в `nvcc` по D3 (без `-flto*`, без linker-флагов и значений с пробелом); проверить: в журнале сборки у команд `.cu` есть `-Xcompiler` с `-march` из `CXXFLAGS`, а сборка с `CXXFLAGS="-O2 -pipe"` проходит без ошибок `nvcc`
      - Змер 29.11: в журнале сборки 68 команд компиляции `.cu`, все 68 содержат `-Xcompiler=-march=native,-O2,-pipe`; `nvcc fatal: Unknown option` нет.
      - Тот же замер подтверждает фильтрацию: `-flto=auto`, `-Wl,-O1`, `-fuse-ld=mold` и `-Werror=…` в `-Xcompiler` не попадают; при `CXXFLAGS="-O2 -pipe"` получается `-Xcompiler=-O2,-pipe`, и `nvcc -cubin -arch=sm_120` с таким набором компилирует без ошибок (проверено отдельно, как и первая сборка `-r2`, где из-за бага фильтра `-march` не передавался и `.cu` собирались с `-Xcompiler=-O2,-pipe`).
      - Найденный по ходу баг: шаблон `-march:` не совпадал с `-march=native` (флаг без двоеточия) — исправлено, тест выше это фиксирует.
- [x] 2.4 Оформить ревизию: `git mv strata-0.2.23-r1.ebuild strata-0.2.23-r2.ebuild` отдельным коммитом, затем правки и перегенерация `Manifest`; проверить `pkgcheck scan app-ai/strata` без вывода и `ebuild … manifest` без изменений после второго прогона
      - Rename — коммит `c28900a`, правки отдельно (следующий коммит). `Manifest` перегенерирован: `EBUILD strata-0.2.23-r2.ebuild 33595`, заново посчитаны `AUX README.gentoo 9504` и `AUX strata-engine-register 4562` (эбилд-каталог хранит `files/` в `AUX`, поэтому правка `files/` тоже требует `ebuild … manifest`).
      - `pkgcheck scan app-ai/strata` — без вывода.

## 3. Скрипт предстартовой регистрации

- [x] 3.1 Реализовать ферму жёстких ссылок по D5 (то же имя каталога, все регулярные файлы кроме `engine-component.json`, манифест — отдельная копия, проверка списком `strata components engines --json` до записи stamp); проверить в изолированном `HOME` и `STRATA_COMPONENTS_DIR`: каталог появляется, `nlink > 1` у `strata`, `nlink = 1` у манифеста, `strata components engine` резолвит его без ошибки целостности, `du` по обоим каталогам не вырос
      - Реализация: `files/strata-engine-register`, каталог называется как устанавливаемый компонент (без `-local`), `ln` для всех регулярных файлов, `cp` для `engine-component.json`; цель перед постройкой очищается, чтобы повторный запуск не оставил старых файлов (удаляется только она).
      - Змер 29.11, сценарий 12 теста `/tmp/opencode/test-register.sh` на настоящем комплекте и настоящем `strata` (дом на том же разделе, что `/usr`): каталог `0.1.70-linux-x86_64-cuda` создан, `nlink(strata) = 2`, `nlink(engine-component.json) = 1`, inode бинарника совпадает с `/usr/lib/strata/...`, `strata components engine` показывает `installed 0.1.70 linux-x86_64-cuda` без ошибки целостности, прирост занятия раздела — 0 КиБ (копия стоила бы ~830 000 КиБ).
      - Проверка сделана через `strata components engine` (тот же путь проверки целостности, что у `serve`, без запуска сервера и без загрузки): отказ означает «ферму выбросить, копировать». Список `engines --json` для этого не годится — он показывает каталог, не проверяя байты.
- [x] 3.2 Реализовать откат на копирование при `EXDEV`/`EROFS`/`EMLINK` (D5) и удаление каталога из старого stamp через `strata components remove` с сохранением занятого; проверить набором сценариев в изолированном `HOME`: разные файловые системы (ferma на tmpfs) → вызов `add-build` и сообщение в stderr; старый каталог с суффиксом `-local` удалён; занятый каталог сохранён с сообщением, скрипт завершился кодом 0
      - Змер 29.11, сценарии 4–9 и 13–15 того же теста (15 сценариев, 72 проверки, все зелёные): кросс-ФС (`/storage/hdd` → `/var/tmp`) даёт `cannot link …, copying it instead` + `add-build` + stamp с именем копии `-local`; отказ `strata components engine` после постройки фермы → ферма удалена, вызван `add-build`, сообщение `was refused (code 5)`; `Busy` при копировании → код 0, stamp не тронут, в stderr код отказа.
      - Важно по замеру с настоящим CLI: `strata components remove <версия>` отказывается, если папок этой версии две (`'0.1.70' matches more than one installed engine; use the folder name`), поэтому удаляется имя из stamp, а не усечённая версия. Замер миграции на настоящем `strata` (дом на `/opt`, штамп с копией): копия 814M заменена фермой, `strata components engines` по-прежнему `in use, newest`, прирост занятия раздела 0 КиБ.
      - Если старая папка той же версии занята (`Busy`), а новой папки до этого не было, свежепостроенная ферма убирается и stamp не меняется: две папки одной версии оставили бы `strata` выбирать между ними, зато следующее начало повторяет попытку (сценарий 14). Занятая папка ДРУГОЙ версии остаётся как есть, а stamp уже указывает на новую (сценарий 15) — выбор между версиями `strata` делает сам.
      - Найденный по ходу баг: в ветке отказа `add-build` код терялся, потому что `if ! out=$(…)` оставляет в `$?` ноль; теперь статус читается сразу после присваивания (сценарий 9 это ловит).
      - Пустой stamp прошлой реализации приводит к одной регистрации после обновления (сценарий 11).
- [x] 3.3 Реализовать сверку наличия зарегистрированного каталога (помимо stamp); проверить: после `rm -rf` каталога при неизменном stamp следующий запуск скрипта восстанавливает комплект, а повторный запуск ничего не меняет
      - Змер 29.11, сценарии 3 и 6: повторный запуск не вызывает `strata` и ничего не печатает; после удаления каталога при прежнем stamp ферма восстанавливается целиком (`nlink = 2`).
- [x] 3.4 Проверить статически: `sh -n`, `systemd-analyze verify` для юнита с этим `ExecStartPre`, `pkgcheck scan app-ai/strata` без замечаний (в том числе `EbuildReservedName`, `TotalSizeViolation`)
      - `sh -n` и `shellcheck -S warning` — без замечаний (после отказа от `local`: в POSIX sh его нет, переменные цикла с префиксом `strata_`; `rm -rf` защищён `${var:?}`).
      - `systemd-analyze verify files/strata.template.service` — замечаний по шаблону нет (единственная строка журнала касается чужого `node_exporter.service`).
      - `pkgcheck scan app-ai/strata` — без вывода.

## 4. Документация

- [x] 4.1 Обновить `files/README.gentoo`: целевая архитектура и PTX (как задать свою карту и зачем убран PTX), диапазон версий gcc вместо слота 14, как хранится зарегистрированный комплект, как вернуть копирование и многосписочную сборку; проверить повторным замером, что каталог `files/` ≤ 51 200 Б и отдельный файл ≤ 20 480 Б, и что `pkgcheck scan app-ai/strata` по-прежнему без вывода
      - Разделы: «Building for this PC (USE=cuda)» (определение карты в `pkg_pretend`, SASS без PTX, `BUILD.json`, `STRATA_CUDA_ARCHS`/`STRATA_CUDA_PTX`/`STRATA_CUDA_HOST_GCC` с границей из заголовка тулкита вместо слота 14, fallback-список, `-Xcompiler` и ISA-пол upstream); «Engine registration» (ферма ссылок, stamp, откат на копирование и `strata components add-build` вручную); убран абзац про зависание `nvcc` при `PID_SANDBOX=disable` — две последние сборки прошли при включённом песочнице, воспроизвести зависание не удалось.
      - Замер 29.11: `du -b app-ai/strata/files` = 51 177 Б при лимите 51 200 Б (сразу после правки было 53 994 — сокращением текста README и комментариев скрипта, без переноса файлов); самый большой файл — `strata-catalog` 11 487 Б при лимите 20 480 Б; `README.gentoo` 9 390 Б, `strata-engine-register` 4 678 Б. `pkgcheck scan app-ai/strata` без вывода, `TotalSizeViolation` больше не срабатывает.
      - Цена: из README убраны перечисления, дублирующие разделы (`/usr/bin/strata-{plan,gguf,dequant}`, `strata-catalog`), абзац про `PID_SANDBOX` и исторические справки; `Manifest` пересобран под новые размеры `AUX`.

## 5. Интеграция на живой системе (только с явного согласия пользователя)

- [ ] 5.1 После merja и рестарта инстанса проверить: `equery check app-ai/strata` без расхождений, в журнале merja строка пересчёта манифеста, `/proc/<pid>/exe` работающего движка указывает на зарегистрированный каталог новой версии, сервис `active`
- [ ] 5.2 Проверить эффект по месту и составу: `du -sh /var/lib/strata/.local/share/strata/components/engine/*` не превышает размер манифеста относительно замера до merja, `strata components engines` показывает ровно одну версию (в том числе старую копию `-local` больше нет), `--json` у неё `local: false`, `pinned: false`, `active: true`
- [ ] 5.3 Проверить регрессию прежних требований на этой же установке: `strata components engine` без ошибки целостности, отложенный старт/остановка инстанса, `strata-download-model` и `strata-rm-model` работают, `USE="-cuda -hip"` установка собирается без CUDA-тулкита и шаг регистрации молча ничего не делает

## Workflow follow-up

- Архивирование change'а (`openspec archive`) — только по запросу пользователя; проследить, что в главный спецификационный файл попадёт исправленный текст требования о предстартовой регистрации (учесть, что спецификация предыдущего change'а ещё не архивирована)
- `git push` — по запросу; коммит с rename ревизии держать отдельно от коммита с правками
