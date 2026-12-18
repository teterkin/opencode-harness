# PRD: `open-harness-plan` и `temp/` в проекте

**Goal** — проверить харнесс на opencode 2.6.4, завести отдельного агента
`open-harness-plan` вместо переопределения встроенного `plan` и перевести
временные файлы в `temp/` внутри проекта.

**Non-goals**

- не переименовывать `implementer` и `reviewer`;
- не отключать встроенный `plan` и плагин `opencode.plan`;
- не менять git-гейты и `external_directory: ask`;
- не коммитить, не пушить и не релизить.

**User story** — как пользователь харнесса, я хочу, чтобы после обновления
opencode все проверки были зелёными, Plan не конфликтовал со встроенным
плагином и не спрашивал разрешение на временные файлы, а `temp/` сразу
игнорировался git.

**Acceptance criteria**

1. `opencode.version`: `tested=2.6.4`, `min=2.3.0`; `bash tests/doctor.sh` → 0.
2. `./tests/run.sh` зелёный на 2.6.4; вывод приложен.
3. `agents/plan.md` заменён на `agents/open-harness-plan.md` с id
   `open-harness-plan`; встроенный `plan` больше не переопределяется.
4. `commands/prd.md` использует `agent: open-harness-plan`; README, схема
   ролей, `tests/verify.sh` и `tests/docs.bats.sh` обновлены.
5. Права `open-harness-plan`: `edit: deny` для всего, кроме `temp/**` и
   `.gitignore`; `shell: ask` и прежние allow для `git diff/status/log`.
6. В правиле 13 `AGENTS.md` и в промпте `open-harness-plan`: временные,
   черновые и плановые файлы — в `temp/` в корне рабочей директории, не в
   `/tmp`, `$TMPDIR` и не вне проекта; `temp/` сразу добавляется в `.gitignore`,
   `.gitignore` создаётся, даже если git ещё не инициализирован.
7. `install.sh` при обновлении удаляет ранее установленный harness-файл
   `agent/plan.md` (если он был в старом манифесте) и ставит новый агент;
   `uninstall.sh` и тесты миграции обновлены; пользовательский агент не
   затрагивается.
8. Тесты написаны до кода и падали (RED), затем зелёные: `tests/install.bats.sh`,
   `tests/verify.sh`, `tests/docs.bats.sh`.
9. После `./install.sh` ручная проверка в чистой папке: `open-harness-plan`
   создаёт `temp/…` и `.gitignore` с `temp/`, не спрашивает внешний каталог и не
   трогает `~/.opencode/plan`.
10. README, `docs/workflow.md`, `CHANGELOG.md` (Unreleased) обновлены;
    `VERSION`, тег и релиз не тронуты.

**Open questions**

Нет. Решено с пользователем: отдельный id только для Plan; править разрешено
только `temp/**` и `.gitignore`.

**Sources and assumptions**

- Прочитано: `AGENTS.md`, `agents/plan.md`, `agents/implementer.md`,
  `opencode.json`, `install.sh`, `uninstall.sh`, `commands/*.md`,
  `tests/run.sh`, `tests/doctor.sh`, `tests/verify.sh`,
  `tests/install.bats.sh`, `tests/docs.bats.sh`, `tests/version.bats.sh`,
  `README.md`, `docs/workflow.md`, `docs/prd/2.3.md`, `2.4.md`, `2.9.md`.
- Проверено: opencode 2.6.4, `/api/agent` показывает встроенную инструкцию
  `plan` писать только в `~/.opencode/plan`; `tests/verify.sh` зелёный;
  `./tests/run.sh` зелёный, кроме ожидаемого дрейфа `doctor` (код 2).
- Допущение: отдельный id агента не перехватывается плагином `opencode.plan`,
  который матчит только id `plan`.

**Risks**

- Старый `agent/plan.md` останется на диске после обновления, если не удалить
  его по старому манифесту; миграция покрывается тестом.
- Встроенный `plan` остаётся в списке агентов; README должен явно называть
  `open-harness-plan` харнессовым агентом планирования.
- Шаблон `temp/**` и `.gitignore` в permissions нужно проверить через
  `tests/verify.sh` и живой `/api/agent`.
