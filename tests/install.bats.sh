set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAKE_CONFIG="$(mktemp -d /tmp/harness-test-XXXX)"
trap 'rm -rf "$FAKE_CONFIG"' EXIT

PASS=0
FAIL=0

check() {
    local label="$1" expected="$2" actual="$3"
    if [[ "$actual" == *"$expected"* ]]; then
        printf '  ok   %s\n' "$label"
        PASS=$((PASS + 1))
    else
        printf '  FAIL %s\n       ожидал: %s\n       получил: %s\n' "$label" "$expected" "$actual"
        FAIL=$((FAIL + 1))
    fi
}

check_absent() {
    local label="$1" needle="$2" haystack="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        printf '  ok   %s\n' "$label"
        PASS=$((PASS + 1))
    else
        printf '  FAIL %s\n       не ожидалось: %s\n' "$label" "$needle"
        FAIL=$((FAIL + 1))
    fi
}

check_eq() {
    local label="$1" expected="$2" actual="$3"
    if [[ "$actual" == "$expected" ]]; then
        printf '  ok   %s\n' "$label"
        PASS=$((PASS + 1))
    else
        printf '  FAIL %s\n       ожидал: [%s]\n       получил: [%s]\n' "$label" "$expected" "$actual"
        FAIL=$((FAIL + 1))
    fi
}

check_nonempty() {
    local label="$1" actual="$2"
    if [[ -n "$actual" ]]; then
        printf '  ok   %s\n' "$label"
        PASS=$((PASS + 1))
    else
        printf '  FAIL %s\n       тело пустое\n' "$label"
        FAIL=$((FAIL + 1))
    fi
}

command_frontmatter() {
    python3 - "$1" <<'PY'
import sys

text = open(sys.argv[1], encoding="utf-8").read()
if text.startswith("---\n"):
    end = text.find("\n---", 4)
    if end != -1:
        text = text[:end]
print(text)
PY
}

command_frontmatter_closed() {
    python3 - "$1" <<'PY'
import sys

text = open(sys.argv[1], encoding="utf-8").read()
if not text.startswith("---\n"):
    print("absent")
elif text.find("\n---", 4) == -1:
    print("unclosed")
else:
    print("closed")
PY
}

command_body() {
    python3 - "$1" <<'PY'
import sys

text = open(sys.argv[1], encoding="utf-8").read()
if text.startswith("---\n"):
    end = text.find("\n---", 4)
    if end == -1:
        text = ""
    else:
        text = text[end + len("\n---"):]
print(text.strip())
PY
}

echo "== пустой конфиг =="
mkdir -p "$FAKE_CONFIG"
OUT="$(OPENCODE_CONFIG_DIR="$FAKE_CONFIG" "$REPO_DIR/install.sh" 2>&1)"

check "правила на месте" "$FAKE_CONFIG/AGENTS.md" "$(find "$FAKE_CONFIG" -name AGENTS.md | head -1)"
check "implementer установлен" "You implement changes" "$(cat "$FAKE_CONFIG/agent/implementer.md" 2>&1)"
check "open-harness-plan установлен" "You plan; you do not implement" \
    "$(cat "$FAKE_CONFIG/agent/open-harness-plan.md" 2>&1)"
check_absent "старый agent/plan.md не установлен" "plan.md" \
    "$(find "$FAKE_CONFIG/agent" -name 'plan.md' 2>&1)"
check "open-harness-plan: temp в проекте" '`temp/` at the project root' \
    "$(cat "$FAKE_CONFIG/agent/open-harness-plan.md" 2>&1)"
check "open-harness-plan: .gitignore без git" "even when the project has no git" \
    "$(cat "$FAKE_CONFIG/agent/open-harness-plan.md" 2>&1)"
check "open-harness-plan: можно править temp" 'resource: "temp/**"' \
    "$(cat "$FAKE_CONFIG/agent/open-harness-plan.md" 2>&1)"
check "open-harness-plan: можно править .gitignore" 'resource: ".gitignore"' \
    "$(cat "$FAKE_CONFIG/agent/open-harness-plan.md" 2>&1)"
check "reviewer установлен" "strict reviewer" "$(cat "$FAKE_CONFIG/agent/reviewer.md" 2>&1)"
check "команда prd" "Write a PRD for the following" "$(cat "$FAKE_CONFIG/commands/prd.md" 2>&1)"
check "скилл tdd-workflow" "TDD workflow" "$(cat "$FAKE_CONFIG/skill/tdd-workflow/SKILL.md" 2>&1)"
check "скилл tdd: исходное состояние" "Precondition" "$(cat "$FAKE_CONFIG/skill/tdd-workflow/SKILL.md" 2>&1)"
check "скилл tdd: чувствительность" "Sensitivity check" "$(cat "$FAKE_CONFIG/skill/tdd-workflow/SKILL.md" 2>&1)"
check "скилл tdd: известный дефект" "xfail" "$(cat "$FAKE_CONFIG/skill/tdd-workflow/SKILL.md" 2>&1)"
check "скилл prd-authoring" "PRD first" "$(cat "$FAKE_CONFIG/skill/prd-authoring/SKILL.md" 2>&1)"
check "скилл prd: источники и допущения" "Sources and assumptions" \
    "$(cat "$FAKE_CONFIG/skill/prd-authoring/SKILL.md" 2>&1)"
check "скилл prd: docs/prd" "docs/prd/" "$(cat "$FAKE_CONFIG/skill/prd-authoring/SKILL.md" 2>&1)"
check "скилл project-kit" "Documentation baseline" \
    "$(cat "$FAKE_CONFIG/skill/project-kit/SKILL.md" 2>&1)"
check "команда release" "VERSION" "$(cat "$FAKE_CONFIG/commands/release.md" 2>&1)"

echo
echo "== команды: шаблон в теле =="
for cmd in prd tdd review release; do
    FILE="$FAKE_CONFIG/commands/$cmd.md"
    check_eq "команда $cmd: frontmatter закрыт" "closed" \
        "$(command_frontmatter_closed "$FILE")"
    check_absent "команда $cmd: template не во frontmatter" "template:" \
        "$(command_frontmatter "$FILE")"
    check_nonempty "команда $cmd: тело не пустое" "$(command_body "$FILE")"
done
check "prd: промпт в теле" "Write a PRD for the following" \
    "$(command_body "$FAKE_CONFIG/commands/prd.md")"
check "prd: агент open-harness-plan" "agent: open-harness-plan" \
    "$(command_frontmatter "$FAKE_CONFIG/commands/prd.md")"
check "tdd: промпт в теле" "strict TDD" \
    "$(command_body "$FAKE_CONFIG/commands/tdd.md")"
check "review: промпт в теле" "Review my current changes" \
    "$(command_body "$FAKE_CONFIG/commands/review.md")"
check "release: промпт в теле" "Release the next SemVer version" \
    "$(command_body "$FAKE_CONFIG/commands/release.md")"

check "правило: проверка git на старте задачи" "git rev-parse --show-toplevel" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: авто git init" "run \`git init\` here" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: без спроса" '`git init`' "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: ветки" "feat/<slug>" "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: SemVer" "MAJOR.MINOR.PATCH" "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: CHANGELOG в релизе" "CHANGELOG.md" "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: docs baseline" "docs/prd/<slug>.md" "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: каркас проектного AGENTS.md" "required core" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: проверки проекта" "typecheck" "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: язык общения" "Reply in the language the user writes in" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: doctor" "tests/doctor.sh" "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: MCP по умолчанию выключен" "MCP servers default to off" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: MCP disabled в глобальном конфиге" '"disabled": true' \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: MCP включается проектным конфигом" "opencode.jsonc" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: MCP не через policies" "mcp.use" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check_absent "правила: нет личного сервера" "blender" "$(cat "$FAKE_CONFIG/AGENTS.md")"
check_absent "правила: нет личных путей" "WORKSPACE/BLENDER" "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: граница рабочего каталога" "Stay inside the session's working directory" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: temp в корне проекта" '`temp/` at the project root' \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: не системный temp" '`/tmp`, `$TMPDIR`' \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: temp сразу в .gitignore" 'add `temp/` to `.gitignore` immediately' \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: .gitignore даже без git" "even when the project is not a git" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: корень репозитория" "--show-toplevel" "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: домашний каталог — не проект" "home directory" "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: семь шагов" "seven explicit steps" "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: аппрув результата" "Approval of the result" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: согласия не наследуются" "never implies the next one" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: пуш отдельно" "One push may contain several commits" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "правило: клик не согласие" "safety net, not as consent" \
    "$(cat "$FAKE_CONFIG/AGENTS.md")"
check "model прописан" "opencode/big-pickle" "$(cat "$FAKE_CONFIG/opencode.json")"
check "default_agent прописан" "implementer" "$(cat "$FAKE_CONFIG/opencode.json")"
check "opencode.json: формат v2 (permissions)" '"permissions"' "$(cat "$FAKE_CONFIG/opencode.json")"
check_absent "opencode.json: нет deprecated permission" '"permission":' "$(cat "$FAKE_CONFIG/opencode.json")"
check "implementer: формат v2 (permissions)" "permissions:" "$(cat "$FAKE_CONFIG/agent/implementer.md")"
check_absent "implementer: нет deprecated permission" "permission:" "$(cat "$FAKE_CONFIG/agent/implementer.md")"
check "implementer: git merge запрещён" "git merge*" "$(cat "$FAKE_CONFIG/agent/implementer.md")"
check "reviewer: отдельная модель" "model: opencode/deepseek-v4-pro#high" "$(cat "$FAKE_CONFIG/agent/reviewer.md")"
check "reviewer: потолок шагов" "steps: 20" "$(cat "$FAKE_CONFIG/agent/reviewer.md")"
check "implementer: гейт коммита" "Commit these changes?" \
    "$(cat "$FAKE_CONFIG/agent/implementer.md")"
check "implementer: гейт пуша" "Push these" \
    "$(cat "$FAKE_CONFIG/agent/implementer.md")"
check_absent "в подсказках нет opencode debug skill" "debug skill" "$OUT"
check_absent "в подсказках нет opencode debug agent" "debug agent" "$OUT"
check_absent "в подсказках нет совета перезапуска" "запусти заново" "$OUT"
check "в подсказках есть /reload" "/reload" "$OUT"

echo
echo "== миграция command -> commands =="
MIGRATE="$FAKE_CONFIG/migrate"
mkdir -p "$MIGRATE/command"
for name in prd tdd review release; do
    printf -- '---\ndescription: old\n---\n\nold prompt\n' > "$MIGRATE/command/$name.md"
done
printf -- '---\ndescription: custom\n---\n\ncustom prompt\n' > "$MIGRATE/command/my.md"
cat > "$MIGRATE/harness-installed.txt" <<'EOF'
AGENTS.md
command/prd.md
command/release.md
command/review.md
command/tdd.md
EOF
OPENCODE_CONFIG_DIR="$MIGRATE" "$REPO_DIR/install.sh" >/dev/null
for name in prd tdd review release; do
    check "миграция: commands/$name.md создан" "$name.md" \
        "$(ls "$MIGRATE/commands" 2>&1)"
    check_absent "миграция: command/$name.md удалён" "$name.md" \
        "$(ls "$MIGRATE/command" 2>&1)"
done
check "миграция: пользовательская команда сохранена" "custom prompt" \
    "$(cat "$MIGRATE/command/my.md" 2>&1)"
check "миграция: манифест ведёт в commands/" "commands/prd.md" \
    "$(cat "$MIGRATE/harness-installed.txt" 2>&1)"
check_absent "миграция: в манифесте нет command/prd.md" "command/prd.md" \
    "$(cat "$MIGRATE/harness-installed.txt" 2>&1)"

OPENCODE_CONFIG_DIR="$MIGRATE" "$REPO_DIR/uninstall.sh" >/dev/null
check "миграция: пользовательская команда пережила снос" "custom prompt" \
    "$(cat "$MIGRATE/command/my.md" 2>&1)"
check_absent "миграция: commands/ очищен" "prd.md" \
    "$(ls "$MIGRATE/commands" 2>&1)"

echo
echo "== миграция plan -> open-harness-plan =="
MIGRATE_PLAN="$FAKE_CONFIG/migrate-plan"
mkdir -p "$MIGRATE_PLAN/agent"
printf -- '---\ndescription: old override\n---\n\nold plan\n' > "$MIGRATE_PLAN/agent/plan.md"
printf -- '---\ndescription: custom\n---\n\ncustom agent\n' > "$MIGRATE_PLAN/agent/my.md"
cat > "$MIGRATE_PLAN/harness-installed.txt" <<'EOF'
AGENTS.md
agent/plan.md
agent/implementer.md
agent/reviewer.md
EOF
OPENCODE_CONFIG_DIR="$MIGRATE_PLAN" "$REPO_DIR/install.sh" >/dev/null
check "миграция plan: open-harness-plan установлен" "You plan; you do not implement" \
    "$(cat "$MIGRATE_PLAN/agent/open-harness-plan.md" 2>&1)"
check_absent "миграция plan: старый agent/plan.md удалён" "plan.md" \
    "$(find "$MIGRATE_PLAN/agent" -name 'plan.md' 2>&1)"
check "миграция plan: пользовательский агент сохранён" "custom agent" \
    "$(cat "$MIGRATE_PLAN/agent/my.md" 2>&1)"

echo
echo "== шаблон конфига =="
TEMPLATE_KEYS="$(python3 - "$REPO_DIR/opencode.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    config = json.load(handle)
print(",".join(key for key in ("model", "default_agent") if key in config))
PY
)"
check_eq "шаблон не задаёт model и default_agent" "" "$TEMPLATE_KEYS"
check "шаблон задаёт permissions" '"permissions"' "$(cat "$REPO_DIR/opencode.json")"

echo
echo "== конфиг с провайдером и секретом =="
T2="$(mktemp -d /tmp/harness-test2-XXXX)"
trap 'rm -rf "$FAKE_CONFIG" "$T2"' EXIT
mkdir -p "$T2/agent" "$T2/skill/legacy-skill"
cat > "$T2/opencode.json" <<'JSON'
{
  "$schema": "https://opencode.ai/config.json",
  "model": "some/other-model",
  "provider": {
    "openai": { "options": { "apiKey": "sk-SECRET-KEEP-ME" } },
    "lmstudio": { "npm": "@ai-sdk/openai", "name": "LM Studio" }
  },
  "mcp": { "playwright": { "type": "local", "command": ["npx", "-y", "@playwright/mcp"] } }
}
JSON
echo "прежнее правило" > "$T2/AGENTS.md"
echo "устаревший агент" > "$T2/agent/stale.md"
echo "устаревший скилл" > "$T2/skill/legacy-skill/SKILL.md"

OPENCODE_CONFIG_DIR="$T2" "$REPO_DIR/install.sh" >/dev/null

RESULT="$(cat "$T2/opencode.json")"
check "секрет провайдера сохранён" "sk-SECRET-KEEP-ME" "$RESULT"
check "второй провайдер сохранён" "lmstudio" "$RESULT"
check "mcp-конфиг сохранён" "playwright" "$RESULT"
check "пользовательский model сохранён" "some/other-model" "$RESULT"
check_absent "дефолт харнесса не перетёр выбор модели" "opencode/big-pickle" "$RESULT"
check "default_agent по умолчанию" '"default_agent": "implementer"' "$RESULT"
check_eq "JSON валиден" "" "$(python3 -c "import json,sys; json.load(open('$T2/opencode.json'))" 2>&1)"

check "прежнее правило в бэкапе" "прежнее правило" \
    "$(cat "$T2"/backup-*/AGENTS.md 2>&1)"
check "прежний opencode.json в бэкапе" "sk-SECRET-KEEP-ME" \
    "$(cat "$T2"/backup-*/opencode.json 2>&1)"
check "прежнее правило сохранено" "прежнее правило" "$(cat "$T2/AGENTS.md")"
check "правила харнесса добавлены" "TDD is mandatory" "$(cat "$T2/AGENTS.md")"
check_eq "блок харнесса один" "1" "$(grep -c 'harness:begin' "$T2/AGENTS.md")"

echo
echo "== идемпотентность =="
OPENCODE_CONFIG_DIR="$T2" "$REPO_DIR/install.sh" >/dev/null
OPENCODE_CONFIG_DIR="$T2" "$REPO_DIR/install.sh" >/dev/null
check_eq "повторный запуск не ломает JSON" "" \
    "$(python3 -c "import json; json.load(open('$T2/opencode.json'))" 2>&1)"
check "секрет пережил три запуска" "sk-SECRET-KEEP-ME" "$(cat "$T2/opencode.json")"
check_eq "блок харнесса не дублируется" "1" "$(grep -c 'harness:begin' "$T2/AGENTS.md")"
check "правка пользователя пережила повторные прогоны" "прежнее правило" "$(cat "$T2/AGENTS.md")"

echo
echo "== миграция AGENTS.md без маркеров =="
T12="$(mktemp -d /tmp/harness-test12-XXXX)"
trap 'rm -rf "$FAKE_CONFIG" "$T2" "$T4" "$T8" "$T12"' EXIT
mkdir -p "$T12"
python3 - "$REPO_DIR/AGENTS.md" "$T12/AGENTS.md" <<'PY'
import sys

text = open(sys.argv[1], encoding="utf-8").read()
text = text.replace("<!-- harness:begin -->\n", "", 1)
text = text.replace("<!-- harness:end -->\n", "", 1)
open(sys.argv[2], "w", encoding="utf-8").write(text)
PY
OPENCODE_CONFIG_DIR="$T12" "$REPO_DIR/install.sh" >/dev/null
check_eq "старый файл получил ровно один блок" "1" "$(grep -c 'harness:begin' "$T12/AGENTS.md")"
check_eq "правила не задвоились" "1" "$(grep -c 'TDD is mandatory' "$T12/AGENTS.md")"

echo
echo "== dry-run =="
T13="$(mktemp -d /tmp/harness-test13-XXXX)"
trap 'rm -rf "$FAKE_CONFIG" "$T2" "$T4" "$T8" "$T12" "$T13"' EXIT
hash_tree() {
    python3 - "$1" <<'PY'
import hashlib
import os
import sys

root = sys.argv[1]
digest = hashlib.sha256()
for base, dirs, names in os.walk(root):
    dirs.sort()
    for name in sorted(names):
        path = os.path.join(base, name)
        digest.update(os.path.relpath(path, root).encode())
        with open(path, "rb") as handle:
            digest.update(handle.read())
print(digest.hexdigest())
PY
}
mkdir -p "$T13/empty"
OUT="$(OPENCODE_CONFIG_DIR="$T13/empty" "$REPO_DIR/install.sh" --dry-run 2>&1)" && RC=0 || RC=$?
check_eq "dry-run: код 0" "0" "$RC"
check_eq "dry-run: каталог не тронут" "" "$(ls -A "$T13/empty")"
check "dry-run: план правил" "создать AGENTS.md" "$OUT"
check "dry-run: план конфига" "создать opencode.json" "$OUT"
check "dry-run: план агента" "создать agent/implementer.md" "$OUT"
check "dry-run: план команды" "создать commands/prd.md" "$OUT"

mkdir -p "$T13/full"
cat > "$T13/full/opencode.json" <<'JSON'
{
  "$schema": "https://opencode.ai/config.json",
  "model": "opencode/deepseek-v4.1-flash",
  "mcp": { "servers": { "blender": { "type": "local", "disabled": true } } }
}
JSON
echo "мое правило" > "$T13/full/AGENTS.md"
BEFORE="$(hash_tree "$T13/full")"
OUT="$(OPENCODE_CONFIG_DIR="$T13/full" "$REPO_DIR/install.sh" --dry-run 2>&1)" && RC=0 || RC=$?
check_eq "dry-run на готовом конфиге: код 0" "0" "$RC"
check_eq "dry-run: файлы не изменены" "$BEFORE" "$(hash_tree "$T13/full")"
check_absent "dry-run: бэкап не создан" "backup-" "$(ls -A "$T13/full")"
check "dry-run: план обновления конфига" "обновить opencode.json" "$OUT"
check "dry-run: добавленные ключи" "+permissions" "$OUT"
check_absent "dry-run: mcp не удаляется" "-mcp" "$OUT"
check_absent "dry-run: выбранная модель не меняется" "~model" "$OUT"
check "dry-run: выбор модели сохранён" "opencode/deepseek-v4.1-flash" "$(cat "$T13/full/opencode.json")"

OUT="$(OPENCODE_CONFIG_DIR="$T13/empty" "$REPO_DIR/install.sh" --nope 2>&1)" && RC=0 || RC=$?
check_eq "неизвестный флаг: код 64" "64" "$RC"
check "неизвестный флаг: подсказка" "--dry-run" "$OUT"

echo
echo "== домашний репозиторий =="
T14="$(mktemp -d /tmp/harness-test14-XXXX)"
T15="$(mktemp -d /tmp/harness-test15-XXXX)"
trap 'rm -rf "$FAKE_CONFIG" "$T2" "$T4" "$T8" "$T12" "$T13" "$T14" "$T15"' EXIT
mkdir -p "$T14/cfg" "$T15/cfg"
git -C "$T14" init -q
OUT="$(HOME="$T14" OPENCODE_CONFIG_DIR="$T14/cfg" "$REPO_DIR/install.sh" 2>&1)"
check "предупреждение про домашний репозиторий" "git-репозиторий" "$OUT"
check "совет назван" "git add -A" "$OUT"
OUT="$(HOME="$T15" OPENCODE_CONFIG_DIR="$T15/cfg" "$REPO_DIR/install.sh" 2>&1)"
check_absent "без домашнего репозитория предупреждения нет" "git-репозиторий" "$OUT"

echo
echo "== uninstall =="
T4="$(mktemp -d /tmp/harness-test4-XXXX)"
trap 'rm -rf "$FAKE_CONFIG" "$T2" "$T3" "$T4"' EXIT
mkdir -p "$T4"
cat > "$T4/opencode.json" <<'JSON'
{
  "$schema": "https://opencode.ai/config.json",
  "model": "some/other-model",
  "provider": { "openai": { "options": { "apiKey": "sk-SECRET-KEEP-ME" } } }
}
JSON
echo "мои заметки" > "$T4/mynotes.md"

OPENCODE_CONFIG_DIR="$T4" "$REPO_DIR/install.sh" >/dev/null
check "перед сносом правила есть" "$T4/AGENTS.md" "$(find "$T4" -maxdepth 1 -name AGENTS.md)"
check "перед сносом провайдер цел" "sk-SECRET-KEEP-ME" "$(cat "$T4/opencode.json")"
check "перед сносом команда есть" "Write a PRD for the following" \
    "$(cat "$T4/commands/prd.md" 2>&1)"
printf '\nмое правило\n' >> "$T4/AGENTS.md"

OPENCODE_CONFIG_DIR="$T4" "$REPO_DIR/uninstall.sh" >/dev/null

check "пользовательский текст пережил снос" "мое правило" "$(cat "$T4/AGENTS.md" 2>&1)"
check_absent "правила харнесса убраны" "TDD is mandatory" "$(cat "$T4/AGENTS.md" 2>&1)"
check_absent "маркеры харнесса убраны" "harness:begin" "$(cat "$T4/AGENTS.md" 2>&1)"
check_absent "implementer убран" "implementer.md" "$(find "$T4/agent" -name 'implementer.md' 2>&1)"
check_absent "скилл убран" "tdd-workflow" "$(find "$T4/skill" -maxdepth 1 -name 'tdd-workflow' 2>&1)"
check_absent "команда убрана" "prd.md" "$(ls "$T4/commands" 2>&1)"
check "чужой файл не тронут" "мои заметки" "$(cat "$T4/mynotes.md" 2>&1)"
check "секрет провайдера пережил снос" "sk-SECRET-KEEP-ME" "$(cat "$T4/opencode.json")"
check_absent "default_agent убран" "implementer" "$(cat "$T4/opencode.json")"
check_eq "JSON валиден после сноса" "" \
    "$(python3 -c "import json; json.load(open('$T4/opencode.json'))" 2>&1)"
check_eq "повторный снос не падает" "0" \
    "$(OPENCODE_CONFIG_DIR="$T4" "$REPO_DIR/uninstall.sh" >/dev/null 2>&1; echo $?)"

echo
echo "== манифест: снос того, что появилось после 1.0 =="
T8="$(mktemp -d /tmp/harness-test8-XXXX)"
trap 'rm -rf "$FAKE_CONFIG" "$T2" "$T4" "$T8"' EXIT
cp -R "$REPO_DIR" "$T8/repo"
mkdir -p "$T8/repo/skills/extra-skill"
printf -- '---\nname: extra-skill\ndescription: probe\n---\n\nprobe\n' \
    > "$T8/repo/skills/extra-skill/SKILL.md"

OPENCODE_CONFIG_DIR="$T8/cfg" "$T8/repo/install.sh" >/dev/null
check "манифест создан" "harness-installed.txt" "$(ls "$T8/cfg" 2>&1)"
check "новый скилл в манифесте" "skill/extra-skill" "$(cat "$T8/cfg/harness-installed.txt" 2>&1)"
check "команда в манифесте ведёт в commands/" "commands/prd.md" \
    "$(cat "$T8/cfg/harness-installed.txt" 2>&1)"

OPENCODE_CONFIG_DIR="$T8/cfg" "$T8/repo/uninstall.sh" >/dev/null
check_absent "новый скилл снесён" "extra-skill" "$(ls "$T8/cfg/skill" 2>&1)"
check_absent "агент снесён" "implementer.md" "$(ls "$T8/cfg/agent" 2>&1)"
check_absent "команда снесена" "prd.md" "$(ls "$T8/cfg/commands" 2>&1)"
check_absent "AGENTS.md удалён, если в нём только харнесс" "AGENTS.md" "$(ls -A "$T8/cfg" 2>&1)"
check_absent "манифест удалён" "harness-installed" "$(ls -A "$T8/cfg" 2>&1)"

echo
echo "== снос установки 1.0, когда манифеста нет =="
T9="$(mktemp -d /tmp/harness-test9-XXXX)"
trap 'rm -rf "$FAKE_CONFIG" "$T2" "$T4" "$T8" "$T9"' EXIT
OPENCODE_CONFIG_DIR="$T9/cfg" "$REPO_DIR/install.sh" >/dev/null
mkdir -p "$T9/cfg/command"
printf 'legacy\n' > "$T9/cfg/command/prd.md"
rm -f "$T9/cfg/harness-installed.txt"
OPENCODE_CONFIG_DIR="$T9/cfg" "$REPO_DIR/uninstall.sh" >/dev/null
check_absent "агент снесён по старому списку" "implementer.md" "$(ls "$T9/cfg/agent" 2>&1)"
check_absent "open-harness-plan снесён по старому списку" "open-harness-plan.md" \
    "$(ls "$T9/cfg/agent" 2>&1)"
check_absent "скилл снесён по старому списку" "tdd-workflow" "$(ls "$T9/cfg/skill" 2>&1)"
check_absent "legacy command/ снесён по старому списку" "prd.md" \
    "$(ls "$T9/cfg/command" 2>&1)"
check_absent "команды снесены по старому списку" "prd.md" \
    "$(ls "$T9/cfg/commands" 2>&1)"

echo
echo "== битый вход =="
T3="$(mktemp -d /tmp/harness-test3-XXXX)"
trap 'rm -rf "$FAKE_CONFIG" "$T2" "$T3"' EXIT
mkdir -p "$T3"
BROKEN='{ "model": '
printf '%s' "$BROKEN" > "$T3/opencode.json"

ERR="$(OPENCODE_CONFIG_DIR="$T3" "$REPO_DIR/install.sh" 2>&1)" && RC=0 || RC=$?
check_eq "битый JSON валит установку" "1" "$RC"
check "причина названа" "не является валидным JSON" "$ERR"
check "битый файл не затёрт" "$BROKEN" "$(cat "$T3/opencode.json")"
check_eq "битый JSON: ничего не создано" "opencode.json" "$(ls -A "$T3")"

ERR="$(OPENCODE_CONFIG_DIR="$T3" "$REPO_DIR/install.sh" --dry-run 2>&1)" && RC=0 || RC=$?
check_eq "dry-run на битом JSON: код 1" "1" "$RC"
check "dry-run на битом JSON: причина названа" "не является валидным JSON" "$ERR"
check_eq "dry-run на битом JSON: ничего не создано" "opencode.json" "$(ls -A "$T3")"

echo
echo "== нет opencode =="
T5="$(mktemp -d /tmp/harness-test5-XXXX)"
trap 'rm -rf "$FAKE_CONFIG" "$T2" "$T3" "$T5"' EXIT
mkdir -p "$T5/path"
ln -s "$(command -v python3)" "$T5/path/python3"
NARROW_PATH="$T5/path:/usr/bin:/bin"

ERR="$(env PATH="$NARROW_PATH" OPENCODE_CONFIG_DIR="$T5" "$REPO_DIR/install.sh" 2>&1)" && RC=0 || RC=$?
check_eq "нет opencode валит установку" "1" "$RC"
check "причина названа" "opencode не найден" "$ERR"
check "ссылка на документацию дана" "opencode.ai/docs" "$ERR"
check_absent "бэкап не создан" "backup-" "$(ls -A "$T5")"
check_absent "правила не скопированы" "AGENTS.md" "$(ls -A "$T5")"

echo
echo "== нет python3 =="
T6="$(mktemp -d /tmp/harness-test6-XXXX)"
T7="$(mktemp -d /tmp/harness-test7-XXXX)"
trap 'rm -rf "$FAKE_CONFIG" "$T2" "$T3" "$T4" "$T5" "$T6" "$T7"' EXIT
mkdir -p "$T6"
for tool in bash mkdir cp date basename rm ls env dirname opencode; do
    ln -s "$(command -v "$tool")" "$T7/$tool"
done

ERR="$(env PATH="$T7" OPENCODE_CONFIG_DIR="$T6" "$REPO_DIR/install.sh" 2>&1)" && RC=0 || RC=$?
check_eq "нет python3 валит установку" "1" "$RC"
check "причина названа" "python3 не найден" "$ERR"
check "ссылка на загрузку дана" "python.org" "$ERR"
check_absent "ошибка не про opencode" "opencode не найден" "$ERR"
check_absent "бэкап не создан" "backup-" "$(ls -A "$T6")"
check_absent "правила не скопированы" "AGENTS.md" "$(ls -A "$T6")"

echo
echo "== opencode ниже минимума =="
T10="$(mktemp -d /tmp/harness-test10-XXXX)"
T11="$(mktemp -d /tmp/harness-test11-XXXX)"
trap 'rm -rf "$FAKE_CONFIG" "$T2" "$T3" "$T4" "$T5" "$T6" "$T7" "$T9" "$T10" "$T11"' EXIT
mkdir -p "$T10"
printf '#!/bin/sh\nprintf "opencode v2.0.0\\n"\n' > "$T11/opencode"
chmod +x "$T11/opencode"

ERR="$(env PATH="$T11:$(dirname "$(command -v python3)"):/usr/bin:/bin" \
    OPENCODE_CONFIG_DIR="$T10" "$REPO_DIR/install.sh" 2>&1)" && RC=0 || RC=$?
check_eq "старая версия валит установку" "1" "$RC"
check "причина названа" "ниже минимума" "$ERR"
check "пин назван" "2.3.0" "$ERR"
check_absent "бэкап не создан" "backup-" "$(ls -A "$T10")"
check_absent "правила не скопированы" "AGENTS.md" "$(ls -A "$T10")"

ERR="$(env PATH="$T11:$(dirname "$(command -v python3)"):/usr/bin:/bin" \
    OPENCODE_CONFIG_DIR="$T10" "$REPO_DIR/install.sh" --dry-run 2>&1)" && RC=0 || RC=$?
check_eq "dry-run на старой версии: код 1" "1" "$RC"
check_absent "dry-run на старой версии: ничего не создано" "AGENTS.md" "$(ls -A "$T10")"

echo
printf 'итого: %d ok, %d провалено\n' "$PASS" "$FAIL"
[[ "$FAIL" -eq 0 ]]