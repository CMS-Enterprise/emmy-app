class ActivityFlowInvitation < ApplicationRecord
  include Redactable
  include InvitationExpiration

  has_redactable_fields(
    auth_token: :unique_string,
    reference_id: :string
  )

  belongs_to :cbv_applicant, optional: true
  has_many :activity_flows
  has_one :household_member

  has_secure_token :auth_token, length: 10

  validates :verification_range, inclusion: {
    in: Flow::VALID_VERIFICATION_RANGES,
    message: :invalid_format,
    case_sensitive: true
  }, on: :v2

  # A test persona (a Personas::Catalog key) for internal testing, and how its
  # data reaches the flow: already loaded on first click, or through the real
  # Argyle modal. Read it through Flow#test_persona, which re-checks the
  # environment; don't read these columns directly.
  enum :test_persona_mode, { data_loaded: "data_loaded", through_flow: "through_flow" }, prefix: true
  validates :test_persona, allow_nil: true, inclusion: { in: ->(_) { Personas::Catalog.all.map { |persona| persona.key.to_s } } }
  validates :test_persona_mode, presence: true, if: :test_persona
  validates :test_persona_mode, absence: true, unless: :test_persona

  def to_url(host: ENV.fetch("DOMAIN_NAME", "localhost"), **url_params)
    Rails.application.routes.url_helpers.activities_flow_start_url(token: auth_token, host: host, **url_params)
  end

  def expired?
    expires_at.nil? || Time.current.after?(expires_at)
  end

  def used?
    activity_flows.completed.exists?
  end
end
