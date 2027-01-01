# babylon_5

Личный оверлей Gentoo Sheridan'а (`masters = gentoo`).

## Установка

Положите сниппет repos.conf в `/etc/portage/repos.conf/` — готовый образец
лежит в корне репозитория, [`babylon_5.conf`](babylon_5.conf):

```ini
[babylon_5]
location = /var/db/repos/babylon_5
sync-type = git
sync-uri = https://github.com/Sheridan/babylon_5
```

Затем синхронизируйте репозиторий: `emerge --sync babylon_5` (или `emaint --sync`).

## Состав

Пакеты (актуальные версии — по именам ebuild'ов; `*` — live-ebuild `9999`):

| Пакет | Описание | Репозиторий |
|---|---|---|
| app-ai/basalt | локальный движок инференса LLM под NVIDIA Blackwell: C++-движок с скомпилированными архитектурами моделей, API-сервер, совместимый с OpenAI/Anthropic | [jesdga95/basalt](https://github.com/jesdga95/basalt) |
| app-ai/basalt-ampere | форк Basalt под NVIDIA Ampere (sm_86, RTX 30-series): тот же состав (C++-движок, API-сервер OpenAI/Anthropic), ставится параллельно с app-ai/basalt | [dunkman/Basalt-Ampere](https://github.com/dunkman/Basalt-Ampere) |
| app-ai/maya | запуск крупных открытых MoE-моделей на локальных GPU: C++-движки, веб-дашборд, API, совместимые с OpenAI/Anthropic | [mw00/project-maya](https://github.com/mw00/project-maya) |
| app-ai/opencode-bin | открытый AI coding-агент (готовый бинарник) | [anomalyco/opencode](https://github.com/anomalyco/opencode) |
| app-ai/openspec-bin | CLI spec-driven-разработки (SDD) для AI coding-ассистентов (готовый бинарник) | [Fission-AI/OpenSpec](https://github.com/Fission-AI/OpenSpec) |
| app-ai/strata | local-first LLM-станция: CLI, локальный веб-сервер, инструменты работы с моделями | [Niko1221/Strata](https://github.com/Niko1221/Strata) |
| app-ai/strata-engine | основной движок инференса Strata (геометрия flash_next) | [Niko1221/Strata](https://github.com/Niko1221/Strata) |
| app-ai/strata-engine-q4-lite | движок q4_lite Strata под форму Qwen4-35B-A3B | [Niko1221/Strata](https://github.com/Niko1221/Strata) |
| app-admin/grafana-image-renderer | standalone-сервис рендеринга панелей/дашбордов Grafana в PNG/PDF через headless Chromium (скриншоты алертов) | [grafana/grafana-image-renderer](https://github.com/grafana/grafana-image-renderer) |
| app-admin/mcp-gentoo\* | MCP-сервер для управления пакетами Gentoo | [Sheridan/mcp-gentoo](https://github.com/Sheridan/mcp-gentoo) |
| app-admin/mcp-searxng | MCP-сервер приватного веб-поиска через SearXNG (stdio или HTTP-сервис под USE `http`) | [ihor-sokoliuk/mcp-searxng](https://github.com/ihor-sokoliuk/mcp-searxng) |
| app-admin/observer\* | шаблонный маршрутизатор событий многие-ко-многим с доставкой в Telegram | [Sheridan/observer](https://github.com/Sheridan/observer) |
| app-portage/aimerge\* | AI-обёртка над emerge для Gentoo (версия пинится к sys-apps/portage) | [Sheridan/aimerge](https://github.com/Sheridan/aimerge) |
| dev-python/curl-cffi | Python-биндинги для curl-impersonate (зависимость net-misc/searxng) | [lexiforest/curl_cffi](https://github.com/lexiforest/curl_cffi) |
| dev-python/mcp | SDK Model Context Protocol (MCP) | [modelcontextprotocol/python-sdk](https://github.com/modelcontextprotocol/python-sdk) |
| dev-python/mcp-types | wire-типы Model Context Protocol (MCP) | [modelcontextprotocol/python-sdk](https://github.com/modelcontextprotocol/python-sdk) |
| dev-python/sse-starlette | SSE-плагин для Starlette | [sysid/sse-starlette](https://github.com/sysid/sse-starlette) |
| dev-python/textual | фреймворк для современных TUI | [Textualize/textual](https://github.com/Textualize/textual) |
| dev-python/whitenoise | раздача статики Python WSGI-приложений (зависимость net-misc/searxng) | [evansd/whitenoise](https://github.com/evansd/whitenoise) |
| dev-util/qcachegrind | графический просмотр calltree/DAG вывода Valgrind | [KDE/kcachegrind](https://github.com/KDE/kcachegrind) |
| net-libs/paho-mqtt-c | клиентская библиотека MQTT (Eclipse Paho, C) | [eclipse/paho.mqtt.c](https://github.com/eclipse/paho.mqtt.c) |
| net-libs/paho-mqtt-cpp | клиентская библиотека MQTT (Eclipse Paho, C++) | [eclipse/paho.mqtt.cpp](https://github.com/eclipse/paho.mqtt.cpp) |
| net-misc/curl-impersonate | сборка curl, имитирующая TLS-фингерпринты реальных браузеров (runtime-бэкенд dev-python/curl-cffi) | [lexiforest/curl-impersonate](https://github.com/lexiforest/curl-impersonate) |
| net-misc/searxng\* | self-hosted метапоисковик: агрегирует результаты поисковых движков без трекинга пользователей; WSGI-приложение за nginx | [searxng/searxng](https://github.com/searxng/searxng) |
| sys-kernel/gpu-unlock | out-of-tree модуль ядра: снимает кап скорости tensor cores на GeForce RTX 20/30/40 (initramfs, до загрузки драйвера NVIDIA) | [Zagitta/gpu-unlock](https://github.com/Zagitta/gpu-unlock) |
| sys-libs/cpptoolslib | простые утилиты: строки, сеть, файловая система | [Sheridan/cpptoolslib](https://github.com/Sheridan/cpptoolslib) |
| sys-libs/loggerlib | простая библиотека логирования | [Sheridan/loggerlib](https://github.com/Sheridan/loggerlib) |
| acct-user, acct-group | сервисные пользователи и группы для basalt, grafana-image-renderer, mcp-searxng, maya, observer, searxng, strata | — |

USE-флаги оверлея — `profiles/use.local.desc`; собственный eclass —
`eclass/strata-engine.eclass`.

## Разработка

- Spec-driven workflow: OpenSpec — спеки поведения в `openspec/specs/`,
  изменения в `openspec/changes/`; правила проекта — `openspec/config.yaml`,
  конвенции для агентов — `AGENTS.md`.
- Скиллы упаковки — `.opencode/skills/` (`add-package`, `update-package`,
  `build-package`, `check-updates`).
- Проверка пакетов без установки на хост: `emerge --buildpkgonly`
  (доктрина no-merge).

## License

Код репозитория — GPL-3 (см. [LICENSE](LICENSE)); лицензии пакетов —
соответствуют апстримам.