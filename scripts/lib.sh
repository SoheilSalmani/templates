#!/bin/sh
# Shared helpers for the scripts in this directory. Source it; do not run it.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE="$ROOT/base"
RECORD_ANSWER="project_name=Demo Service"
# Skills patches get their own project name: a skill that quoted
# "Demo Service" in an example, recorded under it, would carry project_name
# references. No skill may contain this value.
SKILLS_RECORD_ANSWER="project_name=Skills Recording"

# Every template directory except base: a directory holding weft.toml. Most
# extend base; a template that other templates mount, such as
# terraform-datalake, extends nothing.
templates() {
  for t in "$ROOT"/*/weft.toml; do
    d="$(dirname "$t")"
    [ "$d" = "$BASE" ] && continue
    printf '%s\n' "$d"
  done
}

# True for a template other than base that extends nothing, so has none of
# base's questions.
standalone() {
  [ "$1" != "$BASE" ] && ! grep -q '^extends *=' "$1/weft.toml"
}

# Answers a template needs on top of the record answer before `weft check`
# renders it at all: with a question left unanswered, check validates only
# the manifest and still says ok.
template_answers() {
  case "$(basename "$1")" in
    terraform | terraform-datalake) printf '%s\n' "--answer bucket_name=demo-data-lake-1250000000" ;;
  esac
}

# Keeps every piece of the agent tooling out of git; commit_instructions follows.
PRIVATE_ANSWERS="--answer commit_skills=false --answer commit_mcp=false --answer commit_mise=false"

# Turns on every patch that writes mise configuration besides mise.toml, so the
# commit_* proof covers .miserc.toml and .config/mise/ as well.
SERVICE_ANSWERS="--answer use_aws=true --answer use_snowflake=true"

# Answer combinations every template that extends base must pass `weft check`
# under. Each line is a set of --answer flags.
check_combinations() {
  printf '%s\n' \
    "" \
    "--answer use_linear=false --answer use_jira=true" \
    "--answer use_github=false --answer use_linear=false --answer commit_skills=false --answer commit_mise=false" \
    "--answer use_jira=true --answer use_notion=true --answer use_aws=true --answer use_snowflake=true" \
    "--answer use_github=false --answer use_gitlab=true --answer gitlab_mcp_url=https://gitlab.example.com/api/v4/mcp --answer use_jira=true --answer use_notion=true --answer use_aws=true --answer use_snowflake=true" \
    "--answer use_snowflake=true" \
    "$PRIVATE_ANSWERS"
}

# Answer combinations a template's own gates need, one set of --answer flags
# per line. They add to base's, or replace them for a standalone template.
own_combinations() {
  case "$(basename "$1")" in
    terraform-datalake)
      printf '%s\n' \
        "" \
        "--answer use_dlc=true" \
        "--answer use_tencentcloud=false --answer use_alicloud=true" \
        "--answer use_tencentcloud=false --answer use_alicloud=true --answer use_maxcompute=true --answer use_dlf=true" \
        "--answer use_tencentcloud=false"
      ;;
    terraform)
      printf '%s\n' \
        "--answer use_alicloud=true" \
        "--answer use_alicloud=true --answer use_maxcompute=true --answer use_dlf=true" \
        "$PRIVATE_ANSWERS --answer use_alicloud=true --answer use_maxcompute=true --answer use_dlf=true"
      ;;
    dbt)
      printf '%s\n' \
        "--answer stack_skills=dbt,lightdash" \
        "--answer use_tencentcloud=true" \
        "--answer use_tencentcloud=true --answer use_infrastructure=true" \
        "--answer use_tencentcloud=true --answer use_infrastructure=true --answer infrastructure.use_dlc=true" \
        "--answer use_alicloud=true" \
        "--answer use_alicloud=true --answer use_infrastructure=true" \
        "--answer use_alicloud=true --answer use_infrastructure=true --answer infrastructure.use_dlf=true"
      ;;
  esac
}

# Every combination a template is checked under.
combinations() {
  standalone "$1" || check_combinations
  own_combinations "$1"
}

# Runs `weft check` on template $1 with the --answer flags that follow, plus
# the record answer for a template that extends base and the answers
# template_answers names. Prints what it rendered, such as `153 files`, or the
# whole output when it fails or rendered nothing: check says ok without
# rendering when an answer is missing, or names a question the template lacks.
# Call it in a command substitution, which keeps its variables to itself.
check() {
  checked="$1"
  shift
  # shellcheck disable=SC2046  # template_answers prints a list of flags
  if standalone "$checked"; then
    out="$(weft check "$checked" $(template_answers "$checked") "$@" 2>&1)"
  else
    out="$(weft check "$checked" --answer "$RECORD_ANSWER" $(template_answers "$checked") "$@" 2>&1)"
  fi || {
    printf '%s\n' "$out"
    return 1
  }
  rendered="$(printf '%s\n' "$out" | sed -n 's/^check: render ok (\(.*\))$/\1/p')"
  if [ -z "$rendered" ]; then
    printf '%s\n' "$out"
    return 1
  fi
  printf '%s\n' "$rendered"
}
