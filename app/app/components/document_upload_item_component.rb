# frozen_string_literal: true

class DocumentUploadItemComponent < ViewComponent::Base
  def initialize(filename:, remove_path: nil, pdf: false)
    @filename = filename
    @remove_path = remove_path
    @pdf = pdf
  end
end
