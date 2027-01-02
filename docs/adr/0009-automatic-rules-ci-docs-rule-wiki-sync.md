# 0009. Automatic rules: CI, a docs rule and the wiki sync

- Status: Accepted, amended on 2026-12-26 (no tests in the workflows)
- Date: 2026-11-26 (as in Azeroth Accord, ADR 0014 there)

## Decision

1. **CI** (`ci.yml`, job `Tests`): `tools/check_docs.py` (relative links, wiki sidebar, links and Italian twins, ADR index, privacy scan for emails, personal paths and the owner's names listed locally, LF endings, the docs rule's own cases, the changelog) and, from M1, the package check and the offline addon tests.
2. **Docs rule** (`docs-check.yml`, job `Docs rule`): a pull request that changes `AzerothPrestige/` must also change `CHANGELOG.md` and a documentation file, unless it has the label `no-docs-needed`.
3. **Long tests** (`long-tests.yml`): the network simulator and the large scenarios, on changes to the network layer, weekly and on request.
4. **Wiki sync** as in [ADR 0008](0008-github-wiki-generated-from-docs-wiki.md); **Release** as in [RELEASING](../RELEASING.md); **DCO** as an advisory warning for external commits.
5. **Branch protection on `main`**: `Tests` and `Docs rule` required; no required reviews (shipping fast-forwards `main`); no force pushes; no deletion. The owner turns it on in the repository settings.
6. Actions are pinned to a commit and declare the least permissions they need.

## Amendment (owner, 2026-12-26): no tests in the workflows

The owner decided that GitHub workflows no longer run the tests, as in Azeroth Accord the same day. This replaces points 1, 3 and 5 where they differ.

- `ci.yml` (job `Tests`) and `long-tests.yml` (on pull requests, every Monday and on request) are **removed**: nothing runs the tests on a push, on a pull request or on a timer.
- The checks are not lost: `tools/ship_step.py` runs `tools/check_docs.py` (documentation, addon and package checks) and, with `--suite`, the whole offline suite before a push; since 2027-01-01 that is for `v1.0.0` only ([ADR 0007](0007-git-flow-and-automated-shipping.md) point 11). The long scenarios (from M4 on) are part of that suite for a merge that changes `AzerothPrestige/Network/`, `AzerothPrestige/Domain/`, `AzerothPrestige/Core/Compat/` (the file `Compat.lua` until S.4), `Tests/sim/`, `Tests/lib/` or `Tests/run_tests.py`, the paths that started `long-tests.yml`: `ship_step.py` then adds `--long` by itself, and by hand it is `python -X utf8 Tests/run_tests.py --long`. The weekly run is gone.
- `Docs rule`, the DCO warning, `Wiki sync` and `Release` stay: none of them runs the tests. `Release` still checks the package.
- Branch protection, if the owner turns it on, can require `Docs rule` only: `Tests` never reports any more.
- **Branch protection is on since 2027-01-02** (the owner's yes): the GitHub ruleset *Protect main* blocks force pushes and the deletion of `main`, for administrators too, because every push is made with the owner's account. No check is required there: `tools/ship_step.py` waits for `Docs rule` before it moves `main`. To rewrite `main` one day, the owner turns the ruleset off in Settings → Rules → Rulesets.
- Negative: the tests run on Windows only, so a difference with Linux is not seen; and nothing checks an external pull request until the maintainer runs the suite on it.

## Consequences

- Positive: no merge with failing checks; docs and wiki travel with the code.
- Negative: a pull request that touches the addon needs a changelog entry and a doc (or the label).
