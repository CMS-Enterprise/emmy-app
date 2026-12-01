# Argyle connection and verification events

These definitions cover three Argyle connection outcomes and verification order
creation failures. Publish the entries in the
[CBV Events taxonomy](https://confluenceent.cms.gov/spaces/SFIV/pages/805845981/CBV+Events)
when deploying this change.

## Event definitions

| Mixpanel event | Trigger | Interpretation |
| --- | --- | --- |
| `ApplicantEncounteredArgylePersonalDataAccessNotGrantedError` | Link `login - opened` with `properties.errorCode = personal_data_access_not_granted` | The account requires permission to share personal data. |
| `ApplicantCancelledArgyleLogin` | Link `login - opened` with `properties.errorCode = login_cancelled_by_the_user` | The user left credential entry during a multi-step login. |
| `ApplicantRedirectedToArgyleEmployerLogin` | Link `login - opened` with `properties.errorCode = known_employer_redirect` | Argyle identified the employer and redirected to its login screen. This is progress toward login, not an authentication failure. |
| `ApplicantEncounteredArgyleVerificationCreationFailure` | Signed `verifications.creation_failed` webhook for a known flow | Argyle could not create a verification order. This is separate from payroll data synchronization. |

The three Link events preserve the existing callback payload, including `name`
and `properties.errorCode`, and receive the usual flow, applicant, agency, and
invitation attributes from the analytics endpoint. They replace the unknown-login
event for these three codes. Other Argyle event handling remains unchanged.

The verification event includes `argyle_attempted_at`, `argyle_channel`,
`argyle_data_source`, and `argyle_report_type`, plus `cbv_flow_id`,
`cbv_applicant_id`, `client_agency_id`, `device_id`, `invitation_id`, `flow_type`,
and `time`. Loan and billing context are excluded from analytics.

## User experience

Argyle documents `known_employer_redirect` in its error-code catalog, but describes
a successful redirect with no error message. The application leaves Link open so
the user can continue entering credentials. Cancellation and permission events
also retain the existing Link behavior. See
[Account Connection Errors](https://docs.argyle.com/api-reference/account-connection-errors).

The verification creation failure payload identifies a user and an order context,
but has no payroll account ID. This application retrieves payroll data through
Argyle's Data APIs and does not order verifications. Consequently, the webhook is
acknowledged and tracked without redirecting the user or marking payroll accounts
failed. A blanket synchronization-failure redirect would risk interrupting an
unrelated payroll connection. If verification ordering is introduced, correlate
failures to the pending order before deciding how to recover. See
[Verifications creation failed](https://docs.argyle.com/api-reference/verifications-webhooks/creation-failed)
and [Verifications vs. Data APIs](https://docs.argyle.com/overview/verifications-vs-data-apis).

## Deployment and acceptance

1. Add `verifications.creation_failed` to the deployed Argyle webhook subscription
   targeting `/webhooks/argyle/events`, preserving its URL, secret, and existing
   events. The repository's `ArgyleWebhooksManager` includes it in subscriptions
   it manages; deployed subscriptions still need reconciliation.
2. Publish the four event definitions above to the CBV Events taxonomy.
3. Add the permission error to connection-failure reports. Show login cancellation
   separately as abandonment and the employer redirect as progress. Do not count
   the redirect as a failed login or as a completed account connection.
4. Add a separate verification-creation-failure report, broken down by
   `argyle_channel`, `argyle_data_source`, and `argyle_report_type`. Note the
   deployment date when comparing historical unknown-login counts.
5. Verify the events arrive in the intended Mixpanel project using synthetic
   test flows. Have Aaron Chafetz verify the dashboard changes and product/design
   verify the user experience.

Confluence publication, deployed subscriptions, live Mixpanel delivery/dashboard
verification, and human acceptance are deployment follow-ups; local tests do not
establish that these steps are complete.
