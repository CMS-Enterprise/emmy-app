class ContactInfoReviewTableComponent < ViewComponent::Base
  def initialize(rows:, field_header:, value_header:, empty_value: I18n.t("shared.not_applicable"))
    @rows = rows
    @field_header = field_header
    @value_header = value_header
    @empty_value = empty_value
  end

  def display_value(value)
    value.presence || @empty_value
  end
end
