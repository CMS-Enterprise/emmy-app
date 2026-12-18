class AgencySettingsPocController < ApplicationController
  before_action :authenticate_admin!
  before_action :load_configuration
  after_action :prevent_caching

  def edit
    @settings_json = JSON.pretty_generate(@configuration.settings)
    @effective_settings = CachedAgencySettings.new.resolve(@configuration.id)
  end

  def update
    input = params.require(:agency_configuration).permit(:settings_json, :lock_version)
    settings = JSON.parse(input.fetch(:settings_json))

    unless settings.is_a?(Hash)
      return render_error("Settings must be a JSON object.")
    end

    @configuration.update!(
      settings: settings,
      lock_version: Integer(input.fetch(:lock_version))
    )
    redirect_to edit_agency_settings_poc_path, notice: "Settings saved."
  rescue JSON::ParserError, ArgumentError => error
    render_error("Invalid settings: #{error.message}")
  rescue ActiveRecord::StaleObjectError
    redirect_to edit_agency_settings_poc_path, alert: "Settings changed. Reload and try again."
  end

  private

  def authenticate_admin!
    users = JSON.parse(ENV.fetch("AGENCY_SETTINGS_POC_USERS"))

    authenticate_or_request_with_http_basic do |username, password|
      user = users[username]
      next false unless user.is_a?(Hash)
      next false unless user["password"].is_a?(String) && user["password"].present?
      next false unless user["agency_id"].is_a?(String)
      next false if user["agency_id"] == AgencyConfiguration::BEDROCK_ID

      valid = ActiveSupport::SecurityUtils.secure_compare(user["password"], password)
      @agency_id = user["agency_id"] if valid
      valid
    end
  end

  def load_configuration
    @configuration = AgencyConfiguration.find(@agency_id)
  end

  def prevent_caching
    response.headers["Cache-Control"] = "no-store"
  end

  def render_error(message)
    @settings_json = params.dig(:agency_configuration, :settings_json)
    @effective_settings = CachedAgencySettings.new.resolve(@configuration.id)
    flash.now[:alert] = message
    render :edit, status: :unprocessable_entity
  end
end
