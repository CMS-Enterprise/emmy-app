# Test fixtures and test personas

There are two kinds of aggregator test data. Use the one that fits what your spec checks.

## Recorded fixtures (`argyle/`, `pinwheel/`, `nsc/`)

These are real responses recorded from the Argyle, Pinwheel and NSC sandboxes, sometimes hand-edited to add an edge case.

Use them when the spec is about **the shape of real data**: odd values (null or negative amounts), pagination, unusual fields, or a bug a specific payload triggered. Because they're real, they catch changes in an aggregator's format when someone re-records them.

Their dates are fixed, so specs that use them usually freeze time, and their amounts are whatever the sandbox returned.

Argyle fixtures are recorded with `rake argyle_sandbox_data:fetch[folder,user_id]`.

## Test personas (`app/lib/personas/`)

These are made-up people with chosen employers, pay frequencies and amounts. `Personas::Renderers::Argyle` renders any persona as Argyle API responses for any date range.

Use them when the spec is about **a scenario or an outcome**: "a weekly W-2 worker meets the requirement," "two employers add up," "low hours but enough income." A persona's numbers sit clearly on one side of Emmy's thresholds in every full month, and its dates follow the range you give, so you don't need to freeze time.

The same personas drive LA testing and the Launcher, so a spec that uses one also checks what testers will see.

Two ways to use one in a spec:

- **Attach it to the flow.** `create(:activity_flow_invitation, :with_test_persona, test_persona: "w2_weekly")` gives an invitation with a persona. Any flow made from it gets persona data wherever we build an Argyle service for it (`ArgyleServiceResolver`), with no stubbing. Give its payroll accounts the persona's account IDs (`persona-w2_weekly-0`, …).
- **Stub Argyle's API.** `stub_persona(:w2_weekly)` (`include PersonaHelper`) answers Argyle's HTTP API with the persona's data, for code that builds its own `ArgyleService`. It returns the persona's account IDs.

## Keeping them in step

`spec/lib/personas/argyle_contract_spec.rb` checks that persona output and the recorded Argyle fixtures both have every key our parsers read. If you re-record a fixture and that spec fails, update `Personas::Renderers::Argyle` to match the new format.

Don't convert existing fixture specs to personas just for the sake of it. Switch one only when you're rewriting it for another reason.
