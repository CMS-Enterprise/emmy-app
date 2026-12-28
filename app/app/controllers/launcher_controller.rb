class LauncherController < ApplicationController
  helper_method :session_timeout_enabled?
  before_action :require_internal_environment

  def launcher
    set_flow_session(nil, :activity)
    @agencies = Launcher::Configuration.agencies
    @personas = Launcher::Configuration.personas
    @metadata_defaults = Launcher::Configuration.data.fetch("metadata_defaults")
    @metadata_fields = Launcher::Configuration.metadata_fields
    @indexing_fields = @metadata_fields.values.flat_map(&:values).flatten.uniq
    @invitation_types = @agencies.transform_values(&:keys)
    @invitation_groups = Launcher::Configuration.data.fetch("invitation_types").group_by { |_type, preset| preset.fetch("product") }
    @persona_groups = {
      nsc: @personas.slice(*Launcher::Configuration.data.fetch("personas").keys).except("sample"),
      education: @personas.except(*Launcher::Configuration.data.fetch("personas").keys)
    }
  end

  def create
    agency_id = params[:client_agency_id]
    preset = Launcher::Configuration.invitation_type(agency_id, params[:invitation_type])
    if preset["generic"]
      if params[:output] == "curl"
        return render json: { error: t("launcher.errors.curl_tokenized_only") }, status: :unprocessable_content
      end
      url = cbv_flow_new_url(client_agency_id: agency_id, **launcher_url_options)
    else
      persona = Launcher::Configuration.personas.fetch(params[:persona])
      metadata = Launcher::Configuration.data.fetch("metadata_defaults").merge(persona).merge(
        params.fetch(:indexing, ActionController::Parameters.new).permit(*preset.fetch("metadata_fields")).to_h
      )
      payload = preset.slice("verification_range", "unpaid_work_only").merge(
        "language" => "en",
        "agency_partner_metadata" => metadata.slice(*preset.fetch("metadata_fields")),
        "development_overrides" => launcher_overrides(preset)
      )
      if preset.key?("verification_range") && params[:verification_range] != "custom"
        payload["verification_range"] = params[:verification_range].presence || preset.fetch("verification_range")
      end
      if params[:output] == "curl"
        return render json: { curl: Launcher::CurlCommand.build(url: "#{request.base_url}#{preset.fetch('endpoint')}", payload: payload) }
      end
      status, result = Launcher::InvitationClient.create(agency_id: agency_id, endpoint: preset.fetch("endpoint"), payload: payload, origin: request.base_url)
      return render json: result, status: status unless status == 201

      # API URLs use agency domains; launcher links stay on the current preview.
      uri = URI.parse(result.fetch(preset.fetch("response_key")))
      url = "#{request.base_url}#{uri.request_uri}"
    end

    respond_to do |format|
      format.json { render json: { url: url } }
      format.html { redirect_to url, allow_other_host: false }
    end
  rescue KeyError
    render json: { error: t("launcher.errors.invalid_selection") }, status: :unprocessable_content
  end

  private

  def launcher_overrides(preset)
    fields = %i[session_timeout_minutes expire_immediately]
    if preset.key?("verification_range") && params[:verification_range] == "custom"
      fields += %i[reporting_window_months renewal_required_months reporting_window_start]
    end
    params.fetch(:overrides, ActionController::Parameters.new).permit(*fields).to_h.compact_blank
  end

  def require_internal_environment
    head :not_found unless internal_environment?
  end

  def session_timeout_enabled?
    false
  end

  def launcher_url_options
    { host: request.host_with_port, protocol: request.protocol, port: request.headers["X-Forwarded-Proto"].present? ? nil : request.port }
  end
end
