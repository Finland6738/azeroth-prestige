# 0007. Git flow and automated shipping of milestone steps

- Status: Accepted
- Date: 2026-11-26 (the rules of Azeroth Accord, ADR 0012 there, without its deferred tests)

## Context

The project is developed in milestone steps by automated sessions, often while the owner is away. The owner asked that every finished step is committed, pushed, opened as a pull request and merged **automatically**, that the wiki follows every change, and that the history carries only the GitHub noreply address.

## Decision

1. `main` is always working; nobody commits to it directly. The only exception is the first commit of the empty repository (the technical specification, re-authored with the noreply address before its first push).
2. One branch per step from an up-to-date `main`: `step/m<N>-<k>-<name>` for roadmap steps, `fix/…`, `docs/…`, `chore/…` for the rest.
3. Commit messages, pull requests and issues in English.
4. **Authorized automation**: when a step is finished, `python -I -X utf8 tools/ship_step.py --title … --body-file … [--commit …]` runs `tools/check_docs.py` and the **whole offline suite**, merges `origin/main` if needed, squashes the step into **one commit authored and committed by the noreply address**, pushes, opens the pull request, **waits for the required CI checks** on that exact commit and, only if they are green, fast-forwards `main` to it and deletes the branch. On any failure it stops and the pull request stays open with the reason.
5. Unlike Accord (its ADR 0012 point 9) there is **no option to skip the tests**: every step runs them and waits for CI (owner, 2026-11-26). *Replaced by point 10.*
6. Every pull request says honestly what was **not** verified, especially anything that needs the real client.
7. Never `--force` on `main`, never rewrite published history, never skip hooks. Never `gh pr merge` and never a merge from GitHub's web interface: GitHub would author the commit with the account's personal email.
8. Choices that belong to the owner (licence, names, scope, deleting their data) are not made autonomously: they are asked, or opened as an issue with the options, and listed as open questions in [SPEC-11](../specs/SPEC-11-risks-open-questions.md) with a proposed answer that the code applies until the owner decides.

9. **No tests in the workflows (owner, 2026-12-26).** GitHub no longer runs the tests ([ADR 0009, amendment](0009-automatic-rules-ci-docs-rule-wiki-sync.md#amendment-owner-2026-12-26-no-tests-in-the-workflows)). Where points 4 and 5 speak of CI, only the *Docs rule* and DCO checks are left. `ship_step.py` still runs `tools/check_docs.py` and the whole offline suite on the computer before every push, with no option to skip them (until point 10).
10. **The full suite is the owner's choice (owner, 2026-12-31).** *Replaced by point 11.* This replaces point 5 and the last sentence of point 9. The owner decided that running the full suite is a choice they make each time, because it ran at every shipping, even for a change of a few words. A session runs the test files its change touches, then asks the owner once whether to run the whole suite, and ships without waiting: no answer means no (the owner's choice, the same day; at first the script stopped until it had an answer). `tools/ship_step.py` takes the answer as `--suite` or `--no-suite`; with neither it asks in a terminal, and anywhere else it ships without the suite and says so in its last line. It always runs the other local checks, and the pull request says whether the suite ran. What is lost: without the suite a change can break a part it does not seem to touch and reach `main` unseen, until somebody runs it.
11. **The full suite runs once, when the project is complete (owner, 2027-01-01).** That is at the release `v1.0.0`, step M7.11. Until then no step runs it and no session asks about it; a step runs the test files it touches, and a long scenario alone, with its filter and `--long`. `ship_step.py` does not ask any more: it runs the suite only with `--suite`, for M7.11 or when the owner asks for it by themselves. The loss named in point 10 grows with the time: what breaks far from a change may be found only at the end, among many changes.

## Consequences

- Positive: one readable, tested commit per step on `main`, no manual merge work, the local checks as the gate (CI too, until 2026-12-26).
- Negative: no human review before merge; the checks must be good enough to be trusted.
