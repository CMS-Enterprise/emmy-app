# frozen_string_literal: true

class ActivityFlowHeaderComponent < ViewComponent::Base
  attr_reader :title, :exit_url, :back_url, :track_event_prefix, :discard_url

  def initialize(title:, exit_url: nil, back_url: nil, track_event_prefix: nil, discard_url: nil)
    @title = title
    @exit_url = exit_url
    @back_url = back_url
    @track_event_prefix = track_event_prefix
    @discard_url = discard_url
  end

  def confirm_on_exit?
    discard_url.present? || helpers.params[:from_edit].blank?
  end
end
