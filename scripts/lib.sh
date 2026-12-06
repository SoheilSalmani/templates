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

# The Alibaba Cloud features that need MaxCompute and DLF on, all at once.
ALIBABA_OPTIONS="--answer use_dlf_encryption=true --answer kms_instance_id=kst-hzz65f17dd7e0xxxxxxxx --answer use_external_project=true --answer use_spark=true"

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

# The choices of a template's multichoice question, comma-separated, for an
# --answer that turns every one of them on.
all_choices() {
  weft describe "$1" --json | jq -r --arg id "$2" '.questions[] | select(.id == $id) | .choices | join(",")'
}

# Every nextjs feature that adds patches, with Fumadocs rather than MDX, and
# every shadcn/ui and AI Elements component: the only answers under which the
# component patches meet each other and every feature at once.
everything_on() {
  printf '%s' "--answer use_shadcn_ui=true --answer use_shadcn_registry=true --answer use_themes=true --answer shadcn_ui_components=$(all_choices "$1" shadcn_ui_components) --answer shadcn_registries=ai-elements --answer ai_elements_components=$(all_choices "$1" ai_elements_components) --answer use_fastapi=true --answer use_prisma=true --answer use_better_auth=true --answer use_resend=true --answer use_cloudinary=true --answer use_fumadocs=true --answer use_mastra=true --answer use_typesense=true --answer use_posthog=true --answer use_cube=true --answer use_stripe=true --answer use_google_ad_manager=true"
}

# Answer combinations a template's own gates need, one set of --answer flags
# per line. They add to base's, or replace them for a standalone template.
# nextjs's follow the answer files the CI of the Copier template it was
# converted from rendered, then switch everything on. A template extending
# nextjs proves its own patches against the features they meet: the database
# and Cloudinary for invoice-management, the pages and components for
# shadcn-ui-registry.
own_combinations() {
  case "$(basename "$1")" in
    terraform-datalake)
      printf '%s\n' \
        "" \
        "--answer use_dlc=true" \
        "--answer use_tencentcloud=false --answer use_alicloud=true" \
        "--answer use_tencentcloud=false --answer use_alicloud=true --answer use_maxcompute=true --answer use_dlf=true" \
        "--answer use_tencentcloud=false --answer use_alicloud=true --answer use_dlf=true --answer use_paimon_tables=false --answer use_spark=true" \
        "--answer use_tencentcloud=false --answer use_alicloud=true --answer use_maxcompute=true --answer use_dlf=true $ALIBABA_OPTIONS" \
        "--answer use_tencentcloud=false"
      ;;
    terraform)
      printf '%s\n' \
        "--answer use_alicloud=true" \
        "--answer use_alicloud=true --answer use_maxcompute=true --answer use_dlf=true" \
        "--answer use_alicloud=true --answer use_maxcompute=true --answer use_dlf=true $ALIBABA_OPTIONS" \
        "--answer use_alicloud=true --answer use_remote_state=true" \
        "--answer use_alicloud=true --answer use_maxcompute=true --answer use_dlf=true --answer use_remote_state=true --answer use_github=false --answer use_gitlab=true" \
        "$PRIVATE_ANSWERS --answer use_alicloud=true --answer use_maxcompute=true --answer use_dlf=true --answer use_remote_state=true"
      ;;
    dbt)
      printf '%s\n' \
        "--answer stack_skills=dbt,lightdash" \
        "--answer use_tencentcloud=true" \
        "--answer use_tencentcloud=true --answer use_infrastructure=true" \
        "--answer use_tencentcloud=true --answer use_infrastructure=true --answer infrastructure.use_dlc=true" \
        "--answer use_alicloud=true" \
        "--answer use_alicloud=true --answer use_infrastructure=true" \
        "--answer use_alicloud=true --answer use_infrastructure=true --answer infrastructure.use_dlf=true" \
        "--answer use_alicloud=true --answer use_infrastructure=true --answer infrastructure.use_dlf=true $(printf '%s' "$ALIBABA_OPTIONS" | sed 's/--answer /--answer infrastructure./g')"
      ;;
    nextjs)
      printf '%s\n' \
        "--answer use_fastapi=true --answer font_ui=nunito --answer font_text=lora --answer font_heading=besley --answer font_mono=jetbrains-mono --answer font_brand=plein" \
        "--answer use_shadcn_ui=true --answer use_themes=true --answer default_theme=dark --answer use_mdx=true --answer use_mdx_components=true --answer use_mdx_page=true" \
        "--answer use_prisma=true --answer use_better_auth=true --answer use_resend=true --answer use_cloudinary=true" \
        "--answer use_prisma=true --answer prisma_driver_adapter=sqlite --answer use_better_auth=true --answer font_ui=nunito --answer font_text=newsreader --answer font_brand=tanker" \
        "--answer use_fumadocs=true --answer use_mastra=true --answer use_typesense=true --answer use_posthog=true --answer use_cube=true --answer use_stripe=true --answer use_google_ad_manager=true" \
        "$(everything_on "$1")"
      ;;
    invoice-management)
      printf '%s\n' \
        "--answer use_cloudinary=true --answer use_resend=true" \
        "--answer prisma_driver_adapter=sqlite --answer use_cloudinary=true"
      ;;
    shadcn-ui-registry)
      printf '%s\n' \
        "--answer use_themes=false" \
        "$(everything_on "$1")"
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
