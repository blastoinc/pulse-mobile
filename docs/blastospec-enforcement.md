# BlastoSpec enforcement

BlastoSpec files use the `.blastospec` extension by default. The checks also read older `.json` spec files.

`python3 scripts/blastospec_coverage.py` runs these checks:

1. `coverage_check`: scans API routes, CLI commands and screens in the code and reports any that the repo's BlastoSpec does not list.
2. `require_spec`: reports a repo with no BlastoSpec file, or a CLAUDE.md or AGENTS.md that does not point at it.
3. `cross_repo`: reports an endpoint this repo's BlastoSpec consumes when the service that serves it does not list that endpoint. It needs sibling checkouts: pass `--repos DIR` or set `BLASTOSPEC_REPOS_DIR`.
4. `scheduled_review`: the same drift scan, used by the daily Core spec review (`scripts/blastospec_review.py`). When it is not off and drift is found, the review opens a pull request with `docs/blastospec-drift.md`. It never merges.
5. `pr_reminder`: reports a missing pull request template, or one that does not ask whether the BlastoSpec was updated.

Each check is `off`, `warn` or `required`. With `warn`, findings are printed and the check passes. With `required`, a finding fails the check. A check that is not set defaults to `warn`.

This repository sets `coverage_check` and `require_spec` to `required`. A pull request that adds an API route, CLI command or screen must list it in `spec/service.blastospec`. The other checks stay at `warn`.

## What the route scan reads

- Dart: `_call` and `_send` paths in `lib/server.dart`, which are relative to `/api/`, wrappers such as `_item` and `_sheet`, and quoted paths that start with `/api/`. Pass these paths as string literals. The scan cannot see a path passed in a variable.
- `.blasto`: route comparisons, match arms, prefixes and route tables. Comments and top-level `test(...)` assertions are ignored.

The scan compares paths, not HTTP methods. Run `python3 scripts/test_blastospec_coverage.py` after changing it. The workflow runs these tests before the check.

## Settings

The repository setting is `blastospec.enforcement.json` in the repo root. It is committed, so it works the same on GitHub, Bitbucket and Origin.

```json
{
  "coverage_check": "required",
  "require_spec": "required",
  "cross_repo": "warn",
  "scheduled_review": "warn",
  "pr_reminder": "warn"
}
```

A repository variable overrides the file, so leave `BLASTOSPEC_COVERAGE_CHECK` and `BLASTOSPEC_REQUIRE_SPEC` unset or set to `required`:

- GitHub: Settings, Secrets and variables, Actions, Variables. The workflow passes each variable to the check.
- Bitbucket: Repository settings, Pipelines, Repository variables. Pipelines exposes them as environment variables.
- Origin: if the repository has no variables, change the committed file.

Variable names: `BLASTOSPEC_COVERAGE_CHECK`, `BLASTOSPEC_REQUIRE_SPEC`, `BLASTOSPEC_CROSS_REPO`, `BLASTOSPEC_SCHEDULED_REVIEW`, `BLASTOSPEC_PR_REMINDER`.
