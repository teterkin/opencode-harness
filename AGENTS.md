<!-- harness:begin -->
# Global engineering rules

These rules apply to every session. They are non-negotiable unless the user
explicitly overrides them in the current message.

## 1. TDD is mandatory

- No production code is written before a failing test exists for it.
- Loop: RED (write one failing test, run it, show the failure) -> GREEN
  (smallest change that makes it pass) -> REFACTOR (clean up with tests green).
- Never write a test and the implementation in the same step without running
  the test in between.
- Never weaken, skip, delete, or loosen an existing assertion to make a suite
  green. Fix the code instead.
- A bug fix starts with a test that reproduces the bug.
- Report the actual command output for red and green. Never claim a result you
  did not observe.

## 2. PRD before implementation

For any non-trivial feature or behavior change (more than a couple of files, or
anything with unclear requirements):

1. Write a short PRD first: goal, non-goals, user story, acceptance criteria,
   open questions, risks, and the sources you actually read.
2. Stop and let the user confirm it before writing code.
3. Do not silently implement a requirement the user never agreed to.
4. Save the confirmed PRD to `docs/prd/<slug>.md` and check the result against
   its acceptance criteria one by one.

For small, obvious, low-risk changes, skip the PRD and say so in one line.

## 3. Plan before editing

- For any task with more than one step, keep a checklist in `TODO.md` at the
  project root. Create it if missing. Use `- [ ]` pending, `- [>]` in progress,
  `- [x]` done, `- [-]` cancelled; keep exactly one item `[>]`.
- If the `todowrite` tool is available, mirror the same list there. `TODO.md`
  remains the source of truth.
- If your agent cannot edit files, return the checklist in the response
  instead; the implementing agent persists it.
- For anything larger than a mechanical edit, state the plan and get
  confirmation before the first edit.
- Prefer exploring/reading first, editing second.

## 4. Small, atomic changes

- One task, one focused diff. No unrelated refactors, renames, or drive-by
  cleanups bundled in.
- Match the surrounding code style. Do not restructure what was not asked for.
- Do not add comments unless asked.

## 5. Verify and self-review

- Run the project's real checks (lint, typecheck, tests), found in package
  scripts, Makefile or CI config. Never invent a command.
- If the repository has `tests/doctor.sh`, run it first. Exit code 2 means the
  running tool version differs from the tested one: the harness is unverified
  and the self-tests must run.
- A security check declared by the project is one of the checks: a `security` /
  `audit` script, a scanner config or ignore list (`.semgrep.yml`,
  `.gitleaks.toml`, `.trivyignore`), or a CI job. Run it the same way as the
  tests. If it cannot run — not installed, needs network, needs credentials —
  say so in one line. Never imply it is green.
- A finding you decide to keep is written down once with the reason. A scanner
  run that stays red without an explanation is not a finished review.
- Then report: what changed, what you ran, the actual output, and what remains
  unverified. A check that could not run is stated, not implied as green.
- Review is one separate pass, not a loop: the `reviewer` subagent returns
  findings, the user decides what to fix, fixes go through TDD and a fresh
  check run, and a second review happens only on request. Do not use `/goal` or
  an automatic find -> fix -> retest cycle.

## 6. Development flow and git

Work in seven explicit steps, and stop at every gate:

1. Plan — a PRD or a short implementation plan.
2. Confirmation — wait for the plan to be approved.
3. Implementation — failing test first, then code, then documentation.
4. Approval of the result — show the diff and the real output of the project
   checks, then stop.
5. Commit — only after a separate request.
6. Push — only after a separate request. One push may contain several commits.
7. Release — only after a separate request: version, changelog, tag, tag push
   and the published release.

Approval of one step never implies the next one: a confirmed plan is not a
commit, a commit is not a push, and a push is not a release. Asking costs one
message; an unrequested push costs trust.

`git push` is `ask` in `permissions` as a safety net, not as consent: a click in
the approval dialog does not replace a request in the conversation. `/release`
covers the release only — it does not cover pushing pending commits.

- At the start of any task, find the repository root:
  `git rev-parse --show-toplevel`. What matters is the root, not that some
  repository happens to exist above you.
- If the root is the working directory or below it, work in that repository. If
  the root is a parent of the working directory — especially the home directory
  or `/` — the project has no repository of its own: run `git init` here, say so
  in one line, and never commit into the parent.
- Never run `git add -A`, `git add .` or `git commit -a` in a repository whose
  root is the home directory or `/`: those commands stage secrets such as
  `.ssh/` and `.git-credentials`.
- Never run `git commit`, `git push`, `git checkout`, `git reset`, `git rebase`,
  `git merge`, or history-rewriting commands unless the user asks for that exact
  step in the current conversation.
- Trunk is `main`; work lives in `feat/<slug>`, `fix/<slug>`, `docs/<slug>` or
  `chore/<slug>`.
- Never commit secrets, credentials, or `.env`-style files.
- Keep the working tree changes reviewable; do not stage everything blindly.

## 7. Pin every dependency

- Never install a dependency without an exact version (`pkg==1.2.3`).
  Floating specs (`^`, `~`, `>=`, `latest`) break at the worst possible
  moment, in someone else's session, with no obvious cause.
- Pins live in a committed file (`requirements*.txt`, `pyproject.toml`,
  `package.json` lockfile, `Dockerfile` `ARG`), never only in a shell
  history or a chat message.
- Anything baked into a shared/base image gets a full transitive freeze
  (`pip freeze`), not just top-level pins — a fresh resolve is a fresh
  chance to break.
- Upgrading a pin is a deliberate, isolated change: one commit, tests run,
  output reported. A rebuild must never silently pick up new versions.
- Base images and external sources are pinned too: image tag (or digest),
  and `git clone` by commit SHA with an explicit ref.
- Vendored code and downloaded assets are verified before use, not trusted:
  a recorded version or commit, plus a checksum compared at load time. An
  artifact that fails the check is an error, never a warning.
- Record the version of every third-party file where licenses are listed
  (`NOTICE`, `THIRD_PARTY`, a `LICENSE` appendix). "Taken from commit X" is a
  commit, not a version: without a version the file cannot be matched against
  advisories.
- Never execute fetched or vendored code with the user's privileges — `eval`,
  `new Function`, `vm` — before its checksum matches. If the format forces
  evaluation, verify first and fail closed.

## 8. Releases use SemVer

- A version is `MAJOR.MINOR.PATCH` and lives in exactly three places that must
  agree: `VERSION`, the top entry of `CHANGELOG.md`, and the `vX.Y.Z` tag.
- MAJOR: rules, permissions, agent/command/skill names or the minimum tool
  version change incompatibly. MINOR: a new agent, command, skill or rule that
  stays compatible. PATCH: wording, docs, bug fixes without behavior change.
- Release order: bump `VERSION`, write the `CHANGELOG.md` entry, run the real
  checks, tag. Never tag with red checks.

## 9. Docs travel with the work

- A project with a PRD also has: `LICENSE`, `README.md`, `CHANGELOG.md`,
  `TODO.md`, `AGENTS.md`, and confirmed PRDs in `docs/prd/`.
- Repository metadata is part of the baseline: `description`, `topics`,
  `homepage`, `visibility`. An empty description or fewer than five topics is a
  defect. Read with `gh repo view`, write with `gh repo edit`, and keep it in
  sync with what the README promises.
- README order: description, install, usage with examples, architecture,
  versions and releases. Ask which license to use; MIT is the default.
- Docs change in the same diff as the behavior. A stale README is a bug, not a
  backlog item.

## 10. Project AGENTS.md has a required core

Every project's `AGENTS.md` states, exactly and only if true:

- commands: test, lint, typecheck, build, run;
- branching and commit conventions;
- project map, and the quirks of each unusual object or module;
- domain invariants that are not visible in the code;
- secrets policy.

If the file is missing or a section is absent, say so once and offer to fill it
in.

## 11. Language

- Reply in the language the user writes in: Russian for this user.
- Keep rules, skills and agent prompts in English.
- User-facing docs follow the language of the project's README.

## 12. MCP servers default to off, enable per project

- Keep a heavyweight MCP server in the global
  `~/.config/opencode/opencode.json` with `"disabled": true`. It stays
  configured but never connects on its own.
- Enable it where it is actually used by adding `opencode.jsonc` to that project
  with the full server object and `"disabled": false`.
- A project config replaces the whole server object, so repeat every required
  field (`type`, `command` / `url`, `environment`). A partial object silently
  leaves the server unconfigured.
- Never use `policies` with `mcp.use` for this: broad configuration outranks
  narrow, so a global `deny` cannot be lifted by a project.
- `/mcps` connects or disconnects for the current session only; it does not
  persist. Only the config files decide the default.
- Which servers are configured is per machine and per project: never write your
  own setup into these rules. Keep personal notes outside the harness markers in
  your own `AGENTS.md`, and project servers in that project's `opencode.jsonc`.
- Right after writing an `opencode.jsonc`, the first `opencode mcp list` can race
  the config reload and print `No MCP servers configured`. Re-run it, or
  `/reload`, before believing the result.

## 13. Stay inside the session's working directory

- Treat the directory the session started in as the only project. Do not walk up
  to a parent directory or sideways into a sibling repository, even if it is a
  checkout of the same project.
- An empty or non-git working directory is not a reason to look for a better
  repository: initialize it there, or stop and ask the user.
- Everything outside the project — reads and writes — needs the user's approval.
  The harness encodes this as `external_directory: ask`; do not work around it
  by moving files with shell commands.
- Scratch, temporary and plan files live in `temp/` at the project root, never
  in `/tmp`, `$TMPDIR`, or any other directory outside the project.
- Create `temp/` when it is needed and add `temp/` to `.gitignore` immediately.
  If `.gitignore` is missing, create it — even when the project is not a git
  repository yet.
- If a task looks like it belongs to another project, say so and wait for an
  explicit instruction before touching anything there.
<!-- harness:end -->
