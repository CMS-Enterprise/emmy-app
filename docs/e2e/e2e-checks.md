# End-to-End (E2E) Tests

## Overview
How to run E2E tests:
* **Run in *replay* mode:** `E2E_RUN_TESTS=1 bin/rspec spec/e2e`
  * Note: Soon, we will enable these to run by default, so the environment variable prefix won't be necessary.
  * By default, tests run in a *headless browser*. To instead run the tests in an interactable browser, run them with `E2E_SHOW_BROWSER=1` as well.
* **Run in *record* mode:** `E2E_RECORD_MODE=1 bin/rspec [spec/e2e/your_spec.rb:123]`
  * You will need environment variables set for Argyle and Pinwheel. Add these to `.env.local` or `.env.test.local`.

Example boilerplate for a new test:

```ruby
RSpec.describe "Test name here", type: :feature, js: true do
  around do |ex|
    @e2e = E2e::MockingService.new(server_url: URI(page.server_url))
    @e2e.use_recording("your_test_name_here", &ex)
  end

  it "proceeds through the CBV flow" do
    # ... Initial page navigation through the flow ...

    # Uncomment for pinwheel only:
    # update_cbv_flow_with_deterministic_end_user_id_for_pinwheel(@e2e.cassette_name)

    @e2e.replay_modal_callbacks(page.driver.browser) do
      click_button "Uber"               # The click event that opens the modal must be within this block.
      # In replay mode, the callbacks will be sent to the ModalAdapter instead of the aggregator modal opening.
    end

    @e2e.record_modal_callbacks(page.driver.browser) do
      # In record mode, this is where to interact with the aggregator modal.
      # In replay mode, this will be skipped.
    end

    @e2e.replay_webhooks # Only invoked in "replay" mode.

    # ...
  end
end
```

## Percy visual snapshots

Percy captures named checkpoints in existing E2E tests at 375 and 1280 pixels.
The checkpoints cover Income Verification, Community Engagement, employment
reporting, and shared screens. Use the Percy command to opt in locally.

Run these commands from `app/` after completing the local app setup:

```bash
bundle install
npm install
```

Ask an engineer for access to the Nava Percy organization. Open the
[Emmy project](https://percy.io/0aa1a93f/web/Emmy-Snapshot-Spike-0fa3da7f)
and select **Project settings** to copy its project-level `PERCY_TOKEN`.
Save it once in `app/.env.local` or `app/.env.test.local`:

```dotenv
PERCY_TOKEN=your-project-token
```

The npm command loads only `PERCY_TOKEN` from these files before starting Percy.
An exported token takes precedence, followed by `.env.test.local` and then
`.env.local`. It also sets `PERCY_VISUAL_RUN=1` and `E2E_RUN_TESTS=1`, so running
the command is the opt-in. Keep the token out of source control.

```bash
npm run percy:e2e
```

To capture just the empty hub, the hub with a community service activity, and
review and submit:

```bash
npm run percy:e2e -- --example "opens the review page when activities have been added"
```

The CLI prints a build URL. Open it to review the rendered snapshots against
the baseline.

To add a checkpoint, call the shared helper after `verify_page` and any other
assertions needed to confirm the page is ready:

```ruby
verify_page(page, title: I18n.t("activities.hub.title"))
take_percy_snapshot("Activity Hub - empty")
```

Add one checkpoint when a new screen or a distinct state needs visual coverage.
Use a unique, stable name beginning with a group from
`app/config/percy_snapshots.yml`. Reuse the existing checkpoint for repeated
visits to the same state. Use synthetic data and freeze dates when they appear
on screen. For a before-and-after comparison of a currently uncovered screen,
capture the existing UI on `main` before changing it.

### Reviewing Percy on a pull request

When a PR from an Emmy branch has UI changes and is ready for design review, add
the `visual-review` label. Open the **E2E Tests** run summary and share its
**Review in Percy** link with the reviewer. Remove and re-add the label to
review a later commit. In Actions, **Re-run jobs** uses the original commit.
Reviewers need access to the Emmy Percy project. If the Percy GitHub App is
installed, its advisory status also links to the build and turns green after
visual approval.

CI uses the whole PR diff to select snapshot groups from
`app/config/percy_snapshots.yml`. Shared or unmapped UI paths add a fixed set
of representative snapshots. If no changed files match the configured UI
paths, the run skips E2E and Percy upload and explains why in the Actions
summary. Reapplying the label captures the full selection for the latest PR
diff again. With four browsers at two widths, a 15-snapshot
review uses 120 screenshots each time that same selection runs. CI captures
GitHub’s merge commit, which includes the base branch. The Actions summary
identifies the PR head commit and lists the snapshot count and names. Open the
build in Percy to see which baseline it used.

### Setting up Percy in CI

Set the write-only Emmy project token as the `PERCY_TOKEN` Actions secret and
make sure the `visual-review` label exists in the repository. To verify an
upload with one checkpoint locally, run this from `app/` with the token
configured:

```bash
selection=$(mktemp)
printf '%s\n' 'Activity Hub - empty' > "$selection"
PERCY_SNAPSHOT_SELECTION="$selection" PERCY_PARTIAL_BUILD=1 \
  npm run percy:e2e -- --example "opens the review page when activities have been added"
rm "$selection"
```

Verify that Percy renders one screenshot at each width per enabled browser.
The free plan renders all four desktop browsers, so expect eight screenshots
for this checkpoint.

If a CMS-Enterprise organization owner approves the optional Percy GitHub App,
link the Emmy project to the repository to enable the advisory PR status.
[Percy GitHub integration guide](https://www.browserstack.com/docs/percy/integrations/source-control/github)

Set the Percy default base branch and auto-approved branch to `main`. The
engineer coordinating visual review should use **Actions → E2E Tests → Run
workflow** on `main` to refresh the full baseline after a batch of UI merges.
Use a full `main` build and a partial PR build to verify the comparison during
rollout.

For the first design review, pick a PR with a visible change to a screen that
already has a checkpoint. Add `visual-review`, then confirm the Percy build
used the expected `main` baseline and shows the change at both widths. Share
the build link with a designer so they can approve the change or flag an
unexpected diff.

A full baseline refresh uses the same screenshot budget as a full review.
During the pilot, use Actions summaries to count PR requests, repeat requests,
and baseline refreshes. Use Percy’s **Usage** page for screenshot totals. Ask
designers which diffs helped them review a change and which screens they expected
to see.

CI archives the selected captures during the requested run. A retry reruns the
full suite into a fresh archive with the same selection. CI uploads the archive
from the passing attempt after checking that it contains every selected name.
The review link appears after Percy confirms each upload and finalizes the build.
Percy reports failures in its own check and summary. The regular **E2E Rspec**
check runs for app PRs and retries with `--only-failures`.
When upgrading `@percy/cli`, verify that replay still reports each uploaded
snapshot and the finalized build URL.

## "Record mode" vs "Replay mode"
Tests run by default in "replay mode", which replays E2E recordings so we don't make requests to third-party systems (like Argyle/Pinwheel). When adding or changing a test, we first need to use "record mode" to save the aggregator data recordings, and commit the `spec/support/fixtures/e2e/` folder for that recording.

The recording has three different types of mocks for our three main external integrations. Each has different record/replay semantics:
1. **Modal Callbacks:** To record/replay the aggregator modals themselves, we have `E2eCallbackRecorder.ts` to record/replay the callbacks.
  * **Record mode:** The `E2eCallbackRecorder` intercepts all callbacks between the ModalAdapter and the actual modal SDK. They are stored in `aggregator_modal_callbacks.yml`.
  * **Replay mode:** No aggregator modal is instantiated. Instead, `E2eCallbackRecorder` invokes the ModalAdapter callbacks in the original order (and with the same arguments) as in the recording.
2. **Aggregator API Requests:** We also fetch data from the Aggregator APIs when rendering the report pages. We record these using the `vcr` gem.
  * **Record mode:** VCR will record all HTTP requests and save them into `vcr_http_requests.yml`
  * **Replay mode:** VCR is configured to use the given API responses from that file whenever a matching HTTP request is seen.
3. **Aggregator Webhooks:** We also receive webhooks from the aggregators during the sync process.
  * **Record mode:** Using ngrok, we record all incoming webhooks. They are store in `ngrok_requests.yml`
  * **Replay mode:** We re-send all saved webhooks in order.

To record the data for these methods, you must include the following method calls in your test:
* **`@e2e.replay_modal_callbacks`**
* **`@e2e.record_modal_callbacks`**
* **`@e2e.replay_webhooks`**

In order to record E2E tests, you will need to set the following environment variables to sandbox values:

```bash
# Put these in .env.test.local, and comment it out when you're done recording
PINWHEEL_API_TOKEN_SANDBOX=
ARGYLE_API_TOKEN_SANDBOX_ID=
ARGYLE_API_TOKEN_SANDBOX_SECRET=
NSC_CLIENT_SECRET_TEST=
NSC_CLIENT_ID_TEST=
NSC_ACCOUNT_ID_TEST=
```

## Developing on E2E classes
The E2E test framework lives in `spec/support/e2e`. If you need to update a file in there, here are some tips:
* To reproduce the CI environment, unset your PINWHEEL_API_TOKEN_SANDBOX, ARGYLE_API_TOKEN_SANDBOX_ID, and ARGYLE_API_TOKEN_SANDBOX_SECRET. Unset these, then run your test in "replay mode" to see how it will fare in CI.
* The tests need to freeze time. To test this locally, try changing your computer's date into the future.
* The E2e::MockService and a couple other classes log their status to the test log. I recommend having `tail -f log/test.log` running in a terminal tab when recording examples.

When editing the `E2eCallbackRecorder.js` file:
* Make sure you're running the esbuild command in another terminal (or `bin/dev`).

## Currently unsupported E2E test conditions
* Multiple openings of the aggregator modals (either multiple Pinwheel, or Pinwheel then Argyle)
* Anything regarding session expiration (as we currently remove session expiration during E2E testing)
* Pinwheel only supports linking 25 accounts to a given `end_user_id`. So, after re-recording a Pinwheel cassette 25 times, we will have to change its name in order to generate a new `end_user_id`.
