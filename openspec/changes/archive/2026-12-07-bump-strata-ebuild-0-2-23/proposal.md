# Proposal

## Why

Upstream выпустил `v0.2.23` (27.11): NVIDIA-движок Inkling 0.1.71, новые файлы Inkling-2-Mini «v2» и drafter DFlash 2. Оверлей стоит на 0.2.22, а движок 0.2.22 новые файлы моделей отвергает — то есть пользователи оверлея не могут ставить новую линейку моделей штатным установщиком Strata. Попутно `files/README.gentoo` в разделе «Server service (systemd)» всё ещё описывает удалённый в `strata-model-instances` статический `strata.service` и `/etc/strata/strata.json`, что прямо противоречит требованию «Документация согласована с комплектом и обновлением».

## What Changes

- Новый эбилд `app-ai/strata-0.2.23` (тег `v0.2.23`), собранный из исходного архива GitHub. Это копия `strata-0.2.22.ebuild` без содержательных правок: `PV`/версии в тексте не захардкожены (`SRC_URI`, `S`, `engine_pv` читаются из `engine/CMakeLists.txt`).
- Старый `strata-0.2.22.ebuild` удаляется (в оверлее живёт одна версия пакета).
- Distfile `strata-0.2.23.tar.gz` (44 951 717 Б, sha256 `ac6d3a03…25de04`) кладётся в DISTDIR, `app-ai/strata/Manifest` перегенерируется; `metadata/md5-cache/` — побочный продукт `emerge`, руками не правится.
- `files/README.gentoo`:
  - пример пути лицензий → `/usr/share/licenses/strata-0.2.23/`;
  - **раздел «Server service (systemd)» переписывается** под `strata@.service`: инстанс = id модели, `EnvironmentFile=/etc/strata/%i/daemon.conf`, ран-конфиг `/var/lib/strata/%i/strata-%i.json`, отсутствие `[Install]` и явный запуск; упоминания `strata.service`, `/etc/strata/strata.json`, `STRATA_CONFIG` и REPLACE-плейсхолдеров удаляются;
  - разделы «Layout», «Configuration updates» и «Models» приводятся к фактическому комплекту (`/usr/bin/strata-{list-available,download-model,list-installed,models-inspect,rm-model}`, `/usr/lib/strata/engine-register`, `/etc/strata/instances.d/model-instance.conf`, `strata@<id>` вместо `systemctl restart strata`).
- USE-флаги, `LICENSE`, зависимости, скрипты `files/`, systemd-шаблон и каталожный хелпер НЕ меняются: проверено над деревьями 0.2.22 и 0.2.23 (см. Impact).
- Миграций и BREAKING-изменений нет: компоновка инстансов, env-файлы и id-нейминг те же; версия движка в `BUILD.json` поднимется сама (0.1.69 → 0.1.70 читается из `engine/CMakeLists.txt`).

## Capabilities

### New Capabilities

(нет)

### Modified Capabilities

- `strata-packaging`:
  - «Пакет доступен из оверлея» — версия и исходный тег 0.2.20 → **0.2.23** (текст спека отстал на два релиза: bump 0.2.22 делался без change-артефактов);
  - «Документация согласована с комплектом и обновлением» — требование переписано под текущий комплект: вместо `strata.json`/`strata.service` сравнивается с `strata@.service`, per-instance `daemon.conf` и устанавливаемыми model-инструментами; добавлен сценарий про то, что README не ссылается на удалённые статические артефакты и содержит актуальный пример пути лицензий.

## Impact

- `app-ai/strata/`: `strata-0.2.23.ebuild` (rename + ничего), удаление `strata-0.2.22.ebuild`, `Manifest`; `files/README.gentoo` (три раздела).
- Проверено над парой tarball'ов 0.2.22/0.2.23 (drift-аудит, 28.11):
  - `engine/CMakeLists.txt` — только версия проекта 0.1.69→0.1.70 и новые тестовые цели; опции `STRATA_BUILD_TESTS/PORTABLE/ENABLE_CUDA/ENABLE_HIP` и цели `strata`, `strata-gguf`, `strata-dequant`, `strata-plan` те же;
  - `terminal/tools/vision/CMakeLists.txt` — побайтово идентичен (`STRATA_VISION_*`, цели `strata-vision`/`strata-vision-hip`);
  - `tools/packaging/binary_deps.py` идентичен, `package_engine.py` изменился только добавлением Windows-notice про VC++ рантайм (CLI `--src/--backend/--version/--arch/--min-driver/--search/--out/--verify` и схема `BUILD.json` без изменений); `notices/` пополнился тремя файлами (`intel-oneapi`, `libgomp`, `microsoft-vc-runtime`) — цикл копирования notice в эбилде срабатывает только при наличии соответствующего `.so`, правок не требует;
  - `terminal/requirements.txt` и `requirements-monitor.txt` идентичны ⇒ `RDEPEND` и `PYTHON_COMPAT` не меняются; `terminal/bin/strata` идентичен;
  - флаги установщика, на которые опирается `strata-download-model` (`--family/--model/--data-dir/--yes/--no-start`), `STRATA_CONTROL_INSTALL`/`STRATA_INSTALL_DIR`, `serve --profile/--host/--port` и `components add-build` (используется в `engine-register`) на месте;
  - вывод `strata-catalog` (`families`, `models`, `license`) над 0.2.22 и 0.2.23 побайтово совпал: `SUPPORTED_SELECTIONS` — те же 22 пары, новые семейства (`ornith`, inkling/hy4-линейка) в него не входят, поэтому `files/strata-catalog` и `GATED` не меняются.
- Не в рамках этого change (фиксация расхождений, чинить отдельным change): текст требования «Предстартовая регистрация движка…» в основном спеке описывает `strata admin components add engine --path … --force`, тогда как `files/strata-engine-register` вызывает `strata components add-build`; `metadata.xml` `<longdescription>` всё ещё упоминает `AMD-GPU-PRO-EULA`, которую эбилд сознательно не объявляет.
- Установленные системы: штатный `emerge --update` переводит на 0.2.23; данных миграций нет, `pkg_postinst`-сообщения прежние. Хост разработки (`RTX 5080`, CUDA 13.5) позволяет проверить реальную сборку с `USE=cuda`.
