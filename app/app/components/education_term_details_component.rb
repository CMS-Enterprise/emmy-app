# frozen_string_literal: true

class EducationTermDetailsComponent < ViewComponent::Base
  def initialize(activity:, tokenized: false)
    @activity = activity
    @tokenized = tokenized
  end

  private

  attr_reader :activity

  def term_date(date)
    date&.strftime(@tokenized ? "%m/%Y" : "%m/%d/%Y") || t("shared.not_applicable")
  end
end
