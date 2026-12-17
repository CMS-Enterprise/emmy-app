# Release Process

Releases are cut from the GitHub UI. No local checkout or tooling is needed.
Two workflows do the work:

- [Prepare release](../.github/workflows/prepare-release.yml) opens a release PR
  that bumps the version and adds the `CHANGELOG.md` entry.
- [Publish release](../.github/workflows/publish-release.yml) runs when that PR
  merges and creates the `v<version>` tag and GitHub release.

## 1. Label every PR

Every PR needs exactly one release label before it merges. The `release-label`
check fails until it has one.

| Label | Meaning |
| --- | --- |
| `release: both` | User-facing change to **both** Emmy Income and Emmy CE |
| `release: income` | User-facing change to **Emmy Income** only |
| `release: ce` | User-facing change to **Emmy CE** only |
| `release: other` | Other / Maintenance (not user-facing) |
| `release: skip` | Omit from the release notes |

Dependabot, auto-fix, and repolinter PRs are labeled `release: other`
automatically. PRs opened by the Update Code.json workflow are not, so label
them by hand.

## 2. Decide the version number

Classify the release **MAJOR**, **MINOR**, or **PATCH** using the rubric in
[versioning.md](./versioning.md). The tiebreaker: *could a state's existing
training material now mislead someone?* If yes, it's MAJOR.

While Emmy App is pre-1.0, a MAJOR-tier release bumps the middle digit
(`0.1.0` → `0.2.0`) and a MINOR- or PATCH-tier release bumps the last digit
(`0.1.0` → `0.1.1`). Prepare release and `bin/will-deploy` take the tier and
pick the digit.

## 3. Run Prepare release

1. In the repository's **Actions** tab, select **Prepare release**.
2. Click **Run workflow**, leave the branch as `main`, choose the release tier,
   and click **Run workflow**.

The workflow:

1. Reads the version running in production from `https://emmy.cms.gov/health`.
2. Collects every commit on `main` since that version's tag and sorts it by its
   PR's release label. Dependabot bumps are collapsed into one line.
3. Updates [`app/version.txt`](../app/version.txt), the `"version"` field in
   [`code.json`](../code.json), and [`CHANGELOG.md`](../CHANGELOG.md).
4. Opens a `Release v<version>` PR labeled `release: skip`, with you as the
   reviewer.
5. Writes the deploy message for Slack to the run summary.

If a commit has no PR or its PR doesn't have exactly one release label, the
workflow fails and lists those commits in the run summary. Label the PRs in the
GitHub UI (merged PRs can still be labeled) and run the workflow again.

The workflow also fails if a release PR is already open. Merge or close it
first.

## 4. Post the deploy message

Copy the deploy message from the run summary and post it in the Slack channel
`#ohtp-shared-emmy-platform` to start the deployment thread.

## 5. Review and merge the release PR

> ⚠️ **Check the language in the `CHANGELOG.md` entry for anything not
> appropriate for public viewing.** The entry is built from commit subjects
> (which include the merged PR titles), and it becomes the body of the public
> GitHub release. Look for internal-only jargon, customer or partner names that
> shouldn't be disclosed, joke titles, or anything that reveals non-public
> security details. Edit `CHANGELOG.md` in the PR from the GitHub UI if needed.

If the release is MAJOR, annotate the breaking changes in the `CHANGELOG.md`
entry.

The engineer who ran Prepare release and will run the deploy approves and
merges the release PR. The reviewer lottery skips release PRs.

When the PR merges, Publish release creates the `v<version>` tag on the merge
commit and publishes the GitHub release, using the `CHANGELOG.md` entry as the
body. Its first line is the release tier. If it fails, fix the cause and re-run
**Publish release** from the **Actions** tab with the release PR's merge commit
SHA as the ref. It refuses any other commit and any tag that already points
elsewhere.
Re-running updates the existing release rather than creating a second one.

The `deploy/prod/<timestamp>` tags created by the deploy pipeline are deploy
markers, not releases.

## Manual fallback

If the workflows are unavailable, run `bin/will-deploy` from the `app/`
directory on an up-to-date `main` in a new branch. It prompts for each commit's
category and the release tier, updates the same files, and copies the deploy
message to your clipboard. Open the release PR yourself. After it merges, create
the release at <https://github.com/CMS-Enterprise/emmy-app/releases/new> with a
`v<version>` tag on the merge commit and the `CHANGELOG.md` entry as the body,
or run Publish release.

## 6. Notify teams
Send a message to the appropriate channels with a link to this week's release PR, and request a freeze on all merges to main.

## 7. Smoke test
Merge the release PR before smoke testing, triggering the automatic `dev` deployment. Then, wait for `verify-demo` to show the release SHA, so that you can smoke test that SHA.

## 8. Deploy!
With smoke tests complete, you can deploy to demo, prod, and CMS deploys, all using the same SHA

## 8. Notify of a successful deployment
Let the team know that deployments are complete and the code freeze can end.

## 10. Notify states on a MAJOR release

MAJOR means a state's training materials or integration may no longer match the
application. Send the notification with before/after screenshots and enough lead
time for states to update their materials. MINOR and PATCH releases ship on the
normal cadence and appear in the changelog only.

## Edge cases

### Failed Smoke Testing or Deployment
In the case of failed smoke testing or problems in deployment requiring code changes, you should cut a new release (for example Release 0.6.1 could be released to fix an issue in Release 0.6.0)

### A long delay in deployment
If you cut the release PR, and don’t deploy for a couple of days. The team can’t always code freeze from the cut PR to the deploy. The team should only be obeying a code freeze during smoke testing, between that starting and the deploy to prod.
