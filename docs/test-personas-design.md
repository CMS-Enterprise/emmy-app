# Test Personas: Design

Nov 6, 2026 · Tim Miller

> **Implementation status (Dec 2026).** Ticket 1 (catalog and Argyle generator) is in `app/lib/personas/`. Ticket 2 (the swap point) and ticket 9 (`stub_persona` and the factory trait) are built: `ActivityFlowInvitation` stores `test_persona` and `test_persona_mode`, `Flow#test_persona` reads it (internal environments only), and `ArgyleServiceResolver.for(flow)` gives a persona flow a `Personas::ArgyleService`. Ticket 3 (the API name trigger) is built: `Personas::ApiTrigger` attaches the persona in `hub_data_preloaded` mode to the `ActivityFlowInvitation` the v2 Invitations API creates, and a new `ApplicantClickedActivityInvitationLink` event, sent when an applicant opens any activity invitation link, carries `test_persona` and `test_persona_mode` (nil unless a persona is in effect). Ticket 4 (Mode 1 seeding) is built: `Personas::HubSeeder`, called from `FlowController#create_invited_flow` after the launcher overrides, gives a `hub_data_preloaded` flow its persona's synced payroll accounts and summaries when the link is first opened. Differences from the design below:
>
> - The API name trigger is gated by `is_internal_environment` only. There is no agency flag; any agency can use it in internal environments.
> - Both names match case-insensitively, ignoring surrounding spaces: "w2daily persona" works the same as "W2Daily Persona".
> - Only activity invitations get a persona. The Income `CbvFlowInvitation` the API also creates gets none.
> - `test_persona_mode` is `hub_data_preloaded` (Mode 1) or `user_connects_payroll` (Mode 2). Code reads it through `Flow#test_persona_mode`, which is nil whenever `Flow#test_persona` is. Mode 1 seeding acts on it; ticket 6 will act on Mode 2.
> - Mode 1 seeded accounts are published, so the tester skips the payment-details step for persona jobs and lands on a Hub that already shows them.
> - Mode 1 seeding mirrors `Webhooks::Argyle::EventsController#process_webhook_event` (the same webhook events, report, success rule and `after_payroll_sync_succeeded`), but sends none of its sync analytics events.
> - Mode 1 has no NSC step yet (design step 4). It comes with ticket 7, which moves the education fakes into the catalog. Household-member links don't seed either.
> - On a deployed environment (production Rails), a seeding error is logged and sent to New Relic, and the tester gets an ordinary empty flow. Elsewhere it raises.
> - The stand-in answers only the persona's own account IDs. Any other account, such as one connected through the real Argyle modal, still gets Argyle's data until ticket 6 maps connections to persona employers.
> - `w2_quarterly` (LA scenario 2) is left out of the catalog until LA says how quarterly pay should read against the monthly rule. Under that rule, two of every three months have no pay.
> - The catalog is Ruby (`Personas::Catalog`), not YAML, so summaries are computed from the same data the generator uses.
> - Persona Argyle account IDs look like `persona-<key>-<index>`.
> - `spec/lib/personas/argyle_contract_spec.rb` checks the generator against the recorded fixtures in `spec/support/fixtures/argyle/`, which stay as they are (see `spec/support/fixtures/README.md`).
> - `NscForwardDatingService` lives in `app/services/launcher/`, not `lib/launcher/`. `ArgyleService` is built for a flow in 4 places, not 5: the webhooks controller goes through `argyle_for`, and provider search isn't tied to a flow.

We'll build one catalog of test personas that gives Louisiana (LA) predictable test data through our Invitations API, powers the Launcher for internal testing, and later feeds RSpec and E2E tests. All persona data runs through our real data pipeline, and only in internal environments. Draft for team feedback.

## Why

LA wants to test Emmy against fixed scenarios. They start in their own system (SSP), request an Emmy invitation through our API as usual, open the link, and check the report that comes back to their SSP. We can't produce these scenarios reliably today: the Argyle sandbox returns data that changes from run to run and doesn't let us pick a case like "quarterly pay."

We also want the same personas for our own testing (Launcher), and later for RSpec and E2E tests. One catalog, many consumers.

| # | LA scenario | Expected data |
| --- | --- | --- |
| 1 | W-2, daily pay | One active W-2 employer, daily pay |
| 2 | W-2, quarterly pay | One active W-2 employer, quarterly pay |
| 3 | Multiple employers | Employer 1 biweekly, Employer 2 monthly |
| 4 | W-2, weekly pay | One active W-2 employer, weekly pay |
| 5 | W-2 + gig | W-2 biweekly/weekly (Target-like) + gig weekly/semi-monthly with mileage (Uber-like) |
| 6 | Hourly | One active employer, hourly pay |
| 7 | Hours/income thresholds | Active W-2 with < 80 monthly hours and/or < $500 monthly income |

## Goals, non-goals and anti-goals

**Goals**

- LA testers get any persona by typing a special name into their SSP. They open the Emmy link, see the data already loaded, then review and submit. The report reaches their SSP with the persona's data.
- Internal testers pick a persona in the Launcher, see a summary of what to expect, and launch in either mode.
- Personas run through our real pipeline (report building, hours/income calculations, transmission), so they test our code, not just the screens.
- Launcher summaries and the published LA catalog come from the same definition as the generated data, so they can't drift apart.
- Later: RSpec and E2E tests use the same personas.

**Non-goals**

- No sending the report automatically. The tester still opens the link and submits.
- No change to the Invitations API contract. LA picks a persona using fields they already send.
- No personas for Emmy Income (the CBV flow) or Pinwheel in this work. The design must still be extensible to Emmy Income (see below).
- Not replacing the static Argyle fixtures in `spec/support/fixtures/argyle/` or existing E2E recordings.

**Anti-goals (failure even if it "works")**

- Persona data ever appearing in production, or a real person named "… Persona" getting fake data there.
- Personas that skip our report-building and calculation code (e.g. writing finished rows straight into the database), so a calculation bug stays hidden.
- A Launcher summary or LA catalog that says one thing while the generated data does another.
- Two or three separate persona systems again. Education already has two today.

## Current state

Education has two fake-data mechanisms; employment has none.

| Area | Today |
| --- | --- |
| Education fakes (1) | `lib/launcher/fake_nsc_scenarios.rb` builds fake NSC responses relative to the reporting window. `NscSynchronizationJob` selects it by matching first name, last name and DOB on `activity_flow.identity`. |
| Education fakes (2) | `Launcher::NscForwardDatingService` uses real NSC sandbox people (lynette, rick, …) and shifts their dates forward. Selected by `reference_id = "demo-<key>"`. |
| Environment gate | Both education fakes run only when `is_internal_environment` is true. `lib/internal_environment.rb` includes `uat.emmy.cms.gov`; dev and test also count. |
| Employment | No fakes. Argyle data is fetched live every time a report is built (`ArgyleReport#fetch_report_data_for_account`). `ArgyleService` is built in several places: `ApplicationController#argyle_for`, `AggregatorReportFetcher`, `PayrollAccount::Argyle#delete_aggregator_account`, webhooks, provider search. |
| Sync state | `PayrollAccount::Argyle#has_fully_synced?` and `necessary_jobs_succeeded?` come from stored `webhook_events`. `ActivityFlowMonthlySummary.upsert_from_report` builds monthly summaries. |
| Flow creation | The `ActivityFlow` is created when the link is first opened, not when the invitation is created. |
| Launcher | Hardcoded `TEST_SCENARIOS` (NSC sandbox people) plus `FAKE_SCENARIO_KEYS` from `FakeNscScenarios`. |
| LA's v2 API fields | Community Engagement requires `individual_id`, `first_name`, `last_name`, `date_of_birth`. Employment requires `individual_id`, `first_name`, `last_name` (no DOB). |
| E2E | Replays recorded real Argyle sessions and webhooks. |

## Persona catalog

One catalog in code is the single source of truth. Each persona has:

- a key (e.g. `w2_daily`)
- a trigger first name (e.g. `W2Daily`); the last name is always `Persona`
- a plain-language summary, e.g. "Riverbend Grocery · weekly · ~$210/wk · ~18 hrs/wk → under both thresholds"
- employment data: employers, each with name, W-2 vs gig, pay frequency (daily, weekly, biweekly, semi-monthly, monthly, quarterly), hourly vs salaried, typical hours and gross per period; for gig work, trips, earnings and mileage
- optional education data (the shape `FakeNscScenarios` uses today)

The catalog describes what stays the same (employer, frequency, rate, outcome). A generator turns a persona plus a date range into responses in Argyle's API format (identities, account, paystubs, gigs) and NSC's format, with dates inside the range.

We pick the numbers. They should land clearly on one side of every threshold, never right at the line. Emmy's rule (`ActivityFlowProgressCalculator`): a month meets the requirement if hours ≥ 80 **or** earnings ≥ $580. LA's "$500" is an example of income below that threshold, not a separate one.

| Persona | LA # | Employment | Activity outcome |
| --- | --- | --- | --- |
| `w2_daily` | 1 | One W-2 employer, daily pay | Meets |
| `w2_quarterly` | 2 | One W-2 employer, quarterly pay | Meets |
| `multi_employer` | 3 | Two employers: biweekly + monthly | Meets |
| `w2_weekly` | 4 | One W-2 employer, weekly pay | Meets |
| `w2_plus_gig` | 5 | W-2 biweekly + gig weekly with mileage | Meets |
| `hourly` | 6 | One employer, hourly pay | Meets |
| `low_hours_and_income` | 7 | Under 80 hrs and under $580 (e.g. ~$500) | Does not meet |
| `low_hours` | 7 | Under 80 hrs, well over $580 | Meets (via income) |
| `low_income` | 7 | Well over 80 hrs, under $580 | Meets (via hours) |

Scenario 7 is split into three because "and/or" covers three different outcomes. Existing `FakeNscScenarios` education personas move into this catalog. The NSC forward-dating sandbox people (lynette, rick, dominique, linda) stay as they are for now.

## Attaching a persona to an invitation

A persona is attached to the invitation when it's created, along with a mode (Hub data preloaded, or user connects payroll). Everything downstream reads the persona from the invitation, not by re-matching names.

- **API (LA):** if the applicant's last name is exactly `Persona` and the first name matches a persona's trigger name (case-insensitive), attach that persona in Hub data preloaded mode. An unknown first name gives an ordinary invitation with no persona.
- **Launcher:** the tester picks a persona and a mode.
- **Tests:** factories and helpers set it directly.

**Safety**

- Every path (API, Launcher, tests) requires `is_internal_environment`. Persona data paths re-check the environment too, not only the invitation.
- The API name trigger also requires the agency to opt in through a new per-agency config flag (e.g. `test_personas_enabled`), off by default.
- The Launcher and tests attach personas explicitly and aren't gated by the agency flag, so internal testers can use any agency in internal environments.
- If a check fails, nothing is attached and the invitation behaves normally.

**Existing education fakes:** today these trigger by matching name and DOB (e.g. "Jordan Testuser") on any agency. When they move into the catalog, they get `Persona` trigger names like every other persona, and the old matching is removed. Anyone who types those names by hand today will need to switch.

## Two modes

**Mode 1: Hub data preloaded (`hub_data_preloaded`, LA's default).** When the tester opens the link and the flow is created, we create the persona's data through the real pipeline:

1. Create a `PayrollAccount::Argyle` per persona employer, with fake, clearly marked account IDs.
2. Record the webhook events needed so sync status reads as complete.
3. Build the report through the normal `ArgyleReport` path, with Argyle calls answered by the persona generator, and run `ActivityFlowMonthlySummary.upsert_from_report` as usual.
4. Education: run the normal NSC sync with the persona's NSC response.

The tester lands on the Hub with the persona's activities in place, then reviews and submits. Transmission to LA rebuilds the report from the same persona data. This happens on first click, not at invitation creation, because the flow and its reporting window don't exist until then. To the tester it looks the same.

**Mode 2: User connects payroll (`user_connects_payroll`, internal testing).** The tester goes through the real flow, including the real Argyle sandbox modal and credentials. Argyle's real webhooks drive sync status and timing. When we fetch data from Argyle for that flow, the persona generator answers instead of Argyle's sandbox.

For multi-employer personas, each Argyle connection gets the persona's next unused employer. Connect twice and you get both. We record which persona employer each `PayrollAccount` was given.

## Where fake data comes in, and who uses it

**One swap point.** Anywhere we'd build an `ArgyleService` for a flow, a persona-backed stand-in with the same fetch methods is used instead when the flow has a persona. This covers report building, transmission and the webhook-driven report path. Calls that change things at Argyle (e.g. `delete_aggregator_account` on redaction) are skipped for persona accounts. For education, `NscSynchronizationJob` checks whether the flow has a persona with education data instead of matching names.

**Launcher**

- A persona dropdown sourced from the catalog, replacing `FAKE_SCENARIO_KEYS`
- A mode choice: Hub data preloaded, or user connects payroll
- Each persona's summary shown next to it, so testers know what to expect
- Existing `TEST_SCENARIOS` (NSC sandbox people) keep working

**Published catalog for LA.** A page generated from the catalog lists, for each persona, the name to type (`W2Daily Persona`), the scenario, employers, pay frequency, rate, approximate amounts and expected outcome. It states Emmy's thresholds (80 hours or $580 a month). Exact dates and month totals vary with the reporting window, and the page says so. It must be generated from code or checked against it, never hand-maintained.

**RSpec and E2E (secondary)**

- RSpec: a helper like `stub_persona(:w2_daily)` that answers Argyle and NSC calls from the generator, plus a factory trait to attach a persona. Lets us assert on report outputs and calculations per persona.
- E2E: start a flow with a Mode 1 persona and assert on the Hub, review page and report, with no recording needed.

## Extending to Emmy Income

Emmy Income is out of scope, but nothing we build now should need a rewrite to support it.

| Area | How Income differs |
| --- | --- |
| Models | Uses `CbvFlowInvitation` and `CbvFlow`. Both flows inherit from `Flow`, and `PayrollAccount` is already polymorphic on flow. |
| Date range | Comes from lookback days (`aggregator_lookback_days`, `pay_income_days`), not an activity reporting window. |
| Aggregators | Some agencies use Pinwheel as well as Argyle, and a flow can have both (`CompositeReport`). |
| Education | None. |
| Outcome | No hours/income threshold; the report itself is the result. |
| Entry points | The v2 API already creates a `CbvFlowInvitation` on every call, and the Launcher already has a CBV path. |

**Constraints on this work**

1. **Persona lookup is flow-agnostic.** One method on `Flow` answers "what persona does this flow have?" Code never reaches into `ActivityFlowInvitation` directly.
2. **The generator takes a date range, not an `ActivityFlow`.**
3. **Personas are aggregator-neutral, with pluggable output formats.** Argyle comes first. Pinwheel can be added without changing persona definitions.
4. **One swap point covers every `ArgyleService` built for a flow**, including `AggregatorReportFetcher`, which Income uses. The same pattern should work for `PinwheelService`.
5. **Mode 1 seeding has a generic part and a flow-specific part.** Generic: payroll accounts and sync events for any `Flow`. Activity-specific: monthly summaries and NSC.
6. **Expected outcomes in the catalog are per flow type**, so an Income outcome can sit beside the activity one.
7. **The Launcher persona picker isn't hardwired to activity flows.**

**What adding Income later would take (rough)**

- Attach personas to `CbvFlowInvitation` through the API name trigger and the Launcher
- Run Mode 1 seeding on `CbvFlow` creation
- A Pinwheel output format and persona-backed Pinwheel service, if needed
- Income expected outcomes in the catalog and Launcher
- Verify Income transmission and the PDF with persona data
- Check Income-only screens (employer search, payment details) with persona accounts

## Suggested ticket order

LA testing comes first, the Launcher close second, RSpec and E2E after. The Launcher can start once tickets 1 and 2 land, which helps us test while building.

| # | Ticket | Scope | Needs |
| --- | --- | --- | --- |
| 1 | Persona catalog + generator (employment) | Aggregator-neutral catalog, Argyle-format generator that takes a date range, LA personas with chosen numbers. Check we handle daily, quarterly and semi-monthly pay and gig mileage; gaps become their own tickets. | — |
| 2 | Persona-backed Argyle data source | The single swap point, flow-agnostic persona lookup on `Flow`, skip destructive Argyle calls for persona accounts | 1 |
| 3 | Attach persona via API + safety checks | Name trigger, persona and mode on the invitation, agency flag, internal-environment check. Turn on for LA in lower environments. | 2 |
| 4 | Mode 1: Hub data preloaded | Seed payroll accounts, sync events, report and summaries on first click | 2, 3 |
| 5 | Launcher | Persona picker, mode choice, summaries | 1, 2 (Mode 1 option needs 4) |
| 6 | Mode 2: user connects payroll (real Argyle modal) | Next employer per connection | 2 |
| 7 | Move education fakes into the catalog | Fold in `FakeNscScenarios`; NSC job reads persona from the flow | 1 |
| 8 | Published LA persona catalog | Generated page; share with LA | 1 |
| 9 | RSpec helper + factory trait | `stub_persona` and invitation trait | 1, 2 |
| 10 | E2E persona specs | Mode 1 persona flows asserted end to end | 4 |

## Open for the implementer

- Catalog format (Ruby objects or YAML) and location
- Exact numbers per persona, within the rules above
- How persona and mode are stored on the invitation, and how the persona employer is recorded on `PayrollAccount`
- Fake Argyle account ID format
- Mode 2 behavior when someone connects more times than the persona has employers
- Whether the NSC forward-dating sandbox people move into the catalog later
- Where the LA catalog is published (Confluence, `docs/`, or both)
