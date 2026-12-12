#!/bin/sh
# Runs `weft check` on base and every template that extends it under the
# answer combinations base's questions introduce, on every template under the
# combinations its own gates need (own_combinations in lib.sh, which alone
# check a template that extends nothing), and under each preset a template
# ships. It fails a check that rendered nothing, fails any base patch that
# installs skills and carries an answer reference and any nextjs patch that
# abstracts a choice outside the files that use it, then renders each template
# that extends base to prove what the commit_* answers promise.
#
#   scripts/check-templates.sh
. "$(dirname "$0")/lib.sh"

status=0
for t in "$BASE" $(templates); do
  name="$(basename "$t")"
  combinations "$t" | while IFS= read -r combo; do
    # shellcheck disable=SC2086  # the combination is a list of flags
    if out="$(check "$t" $combo)"; then
      printf 'ok    %-22s %s (%s)\n' "$name" "${combo:-defaults}" "$out"
    else
      printf 'FAIL  %-22s %s\n%s\n' "$name" "${combo:-defaults}" "$out"
      exit 1
    fi
  done || status=1
done

# A preset locks the answers of a variant its template ships, such as cube's
# Cube Cloud edition, so each one is checked as a combination of its own.
for t in "$BASE" $(templates); do
  name="$(basename "$t")"
  for p in "$t"/presets/*.toml; do
    [ -f "$p" ] || continue
    preset="$(basename "$p" .toml)"
    if out="$(check "$t" --preset "$preset")"; then
      printf 'ok    %-22s %s (%s)\n' "$name" "--preset $preset" "$out"
    else
      printf 'FAIL  %-22s %s\n%s\n' "$name" "--preset $preset" "$out"
      status=1
    fi
  done
done

# Each stack offers only its own stack skills, so only base can switch them
# all on at once, and prove the stack skills patches commute with the rest.
if out="$(check "$BASE" --answer stack_skills=dbt,lightdash,mastra,slides,sql,terraform)"; then
  printf 'ok    %-22s %s (%s)\n' base "--answer stack_skills=dbt,lightdash,mastra,slides,sql,terraform" "$out"
else
  printf 'FAIL  %-22s %s\n%s\n' base "--answer stack_skills=dbt,lightdash,mastra,slides,sql,terraform" "$out"
  status=1
fi

# Skill prose is recorded word for word, under the name SKILLS_RECORD_ANSWER
# sets, which no skill may quote. A skills patch that carries an answer
# reference was recorded under another name, or a skill quoted that one.
for p in "$BASE"/patches/*.json; do
  grep -q '"\.agents/skills/' "$p" || continue
  if grep -q '"answer"' "$p"; then
    printf 'FAIL  %-22s %s carries an answer reference; record skills under "%s"\n' base "$(basename "$p")" "${SKILLS_RECORD_ANSWER#*=}"
    status=1
  fi
done

# A choice answer is abstracted wherever its value appears in a recording,
# context lines included, and gated-off questions keep their defaults: recorded
# under them, any line holding "system", default_theme's default, would carry
# that answer. So each choice answer nextjs's content uses may appear only in
# the files that use it, in nextjs and the templates extending it.
choice_files='{
  "default_theme": ["apps/web/components/providers.tsx"],
  "shadcn_ui_base_color": ["apps/web/components.json", "packages/ui/components.json"],
  "prisma_driver_adapter": ["packages/database/prisma/schema.prisma", "packages/auth/src/config.ts"],
  "font_ui": ["packages/ui/src/styles/globals.css"],
  "font_text": ["packages/ui/src/styles/globals.css"],
  "font_heading": ["packages/ui/src/styles/globals.css"],
  "font_mono": ["packages/ui/src/styles/globals.css"],
  "font_brand": ["packages/ui/src/styles/globals.css"],
  "domain_provider": []
}'
for p in "$ROOT"/nextjs/patches/*.json "$ROOT"/invoice-management/patches/*.json "$ROOT"/shadcn-ui-registry/patches/*.json; do
  misplaced="$(jq -r --argjson files "$choice_files" '
    .ops[]? | .path as $path | [.. | objects | select(has("answer")) | .answer] | unique[]
    | select($files[.] != null and ($files[.] | index($path)) == null) | "\(.) in \($path)"' "$p")"
  if [ -n "$misplaced" ]; then
    printf 'FAIL  %-22s %s abstracts a choice outside the files that use it: %s\n' "$(basename "$(dirname "$(dirname "$p")")")" "$(basename "$p")" "$misplaced"
    status=1
  fi
done

# The commit_* answers reach .gitignore, .worktreeinclude, the README and
# slides' talk guide through hand-written expr segments, which `weft patch
# amend` flattens into literal text, and `weft check` would not notice. So
# render for real, with the services that add mise configuration on, and ask
# git: with every commit_* answer false the tooling is rendered but ignored,
# .worktreeinclude lists it for each new worktree, and no committed file says
# to run mise or points at the skills; with the defaults, git would commit it
# all.
tooling='^(\.agents/|\.claude/skills/|\.mcp\.json$|\.codex/|\.omp/|mise\.toml$|\.miserc\.toml$|\.config/mise/|AGENTS\.md$|paseo\.json$|\.weft/|\.worktreeinclude$)'
render() {
  src="$1" dest="$2"
  shift 2
  # shellcheck disable=SC2046  # template_answers prints a list of flags
  weft new "$src" "$dest" --answer "$RECORD_ANSWER" $(template_answers "$src") "$@" --skip-tasks --non-interactive >/dev/null 2>&1 &&
    git -C "$dest" init -q
}
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
for t in "$BASE" $(templates); do
  # A template that extends nothing has no commit_* answers; the templates
  # that mount it render it here.
  standalone "$t" && continue
  name="$(basename "$t")"
  private="$scratch/$name-private" committed="$scratch/$name-committed"
  # shellcheck disable=SC2086  # the answer variables are lists of flags
  if ! render "$t" "$private" $PRIVATE_ANSWERS $SERVICE_ANSWERS || ! render "$t" "$committed" $SERVICE_ANSWERS; then
    printf 'FAIL  %-22s could not render\n' "$name"
    status=1
    continue
  fi
  problems="$(
    git -C "$private" ls-files --others --exclude-standard | grep -E "$tooling" | sed 's/^/committed: /'
    for f in paseo.json mise.toml .miserc.toml .config/mise/conf.d/aws.toml AGENTS.md .agents/skills .worktreeinclude; do
      [ -e "$private/$f" ] || echo "not rendered: $f"
    done
    for p in /.agents/ /.codex/ /.config/mise/ /.mcp.json /.miserc.toml /.omp/ /.worktreeinclude /AGENTS.md /mise.toml; do
      grep -qxF "$p" "$private/.worktreeinclude" 2>/dev/null || echo "not copied into new worktrees: $p"
    done
    git -C "$private" grep -l --untracked 'mise install' | sed 's/^/says mise install: /'
    git -C "$private" grep -l --untracked '\.agents/skills' | sed 's/^/points at the skills: /'
    git -C "$committed" check-ignore paseo.json mise.toml .miserc.toml .config/mise/conf.d/aws.toml AGENTS.md .agents/skills .worktreeinclude | sed 's/^/ignored by default: /'
  )" || true
  if [ -n "$problems" ]; then
    printf 'FAIL  %-22s commit_* answers (%s problems)\n' "$name" "$(printf '%s\n' "$problems" | wc -l | tr -d ' ')"
    printf '%s\n' "$problems" | head -n 10
    status=1
  else
    printf 'ok    %-22s commit_* answers keep the tooling out of git\n' "$name"
  fi
done
exit "$status"
