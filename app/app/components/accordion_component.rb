# frozen_string_literal: true

class AccordionComponent < ViewComponent::Base
  attr_reader :base_id

  renders_one :title
  renders_one :body
  renders_many :accordion_items

  def self.for_common_question(page:, section:)
    new(
      id: "#{page.dasherize}-#{section.dasherize}",
      data_action: "click->common-questions#view",
      data_section_identifier: section,
      data_page: page
    )
  end

  def initialize(
    id:,
    heading_level: 3,
    data_action: "",
    data_section_identifier: "",
    data_page: "",
    expanded: false,
    items_as_list: false
  )
    @base_id = id
    @heading_level = heading_level.to_i.clamp(1, 6)
    @data_action = data_action
    @data_section_identifier = data_section_identifier
    @data_page = data_page
    @expanded = expanded
    @items_as_list = items_as_list
  end
end
