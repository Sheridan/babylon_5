# AGENTS.md — babylon_5

Личный оверлей Gentoo Sheridan'а (`masters = gentoo`, GitHub: `Sheridan/babylon_5`).
Обзор и установка — `README.md`.

## Язык

Артефакты, сообщения коммитов и отчёты — на русском (конвенция проекта);
команды, код и имена файлов — как обычно.

## Структура

- `<категория>/<пакет>/` — ebuild, Manifest, `files/`, `metadata.xml`;
- `eclass/` — eclass оверлея (`strata-engine.eclass`);
- `profiles/` — `repo_name`, `use.local.desc` (USE-флаги оверлея);
- `openspec/` — спеки поведения (`specs/`) и изменения (`changes/`),
  spec-driven workflow;
- `.opencode/skills/` — скиллы упаковки (`add-package`, `update-package`,
  `build-package`, `check-updates`) и общие рецепты (`_shared/`).

## Правила проекта

Единый источник — `context` в `openspec/config.yaml`; читать перед любой работой
с пакетами и правками репозитория. Действующие правила (указатель, формулировки
— в context):

- рядом с текущей версией хранится ровно одна предыдущая (исключение — live-`9999`);
- установленный клон `/var/db/repos/babylon_5` вручную не модифицируется —
  только `emerge --sync` / `emaint --sync`;
- доктрина no-merge: merge/установка на хост никогда; проверка валидности —
  `emerge --buildpkgonly`;
- информация с GitHub — через `gh` (аутентифицированный CLI на хосте),
  webfetch — fallback;
- `README.md` отслеживается и актуализируется при необходимости.

## Как работать

- Работа с пакетами (добавление, bump, проверка валидности, проверка обновлений) —
  через скиллы `.opencode/skills/`; детальные рецепты и факты машины (DISTDIR,
  PKGDIR, portage-tmpdir, особенности sudo) — в их `references/` (шапка фактов
  машины — `update-package/references/recipes.md`, не дублировать).
- Изменения планируются через OpenSpec: `openspec/changes/<имя>/` (proposal,
  дельта спек, tasks), по завершении — archive; после архивации — commit+push
  изменений (lifecycle-хук в `openspec/config.yaml`).
- Проверка ebuild'ов — без установки: `pkgcheck` + `emerge --buildpkgonly`
  (скилл `build-package`); установка зависимостей и merge на хост — решение
  пользователя, не инициатива скиллов/агента.

## Коммиты

Стиль (по истории): scope + краткое описание, подробности после тире, на русском.

- `net-libs/paho-mqtt-c: bump 1.3.8 → 1.3.17 — …`
- `app-admin/observer: 9999 — IMPORT live-ebuild из … апстрима …`
- `openspec: sync and archive bump-strata-ebuild-0-2-41`
- `.opencode/skills: скилл check-updates, общий рецепт changelog-дайджеста`
- `правила проекта: …` — для правок в `openspec/config.yaml`
