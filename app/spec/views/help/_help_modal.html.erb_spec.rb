require "rails_helper"

RSpec.describe "help/_help_modal", type: :view do
  let(:content) { Capybara.string(rendered) }

  context "with no locals (Income's default)" do
    before { render }

    it "uses Income's modal id and points aria attributes at elements that exist" do
      modal = content.find("#help-modal", visible: false)

      expect(modal["aria-labelledby"]).to eq("help-modal-heading")
      expect(modal["aria-describedby"]).to eq("help-modal-description")
      expect(content).to have_selector("##{modal['aria-labelledby']}", visible: false)
    end

    it "renders Income's help content" do
      expect(content).to have_content(I18n.t("help.index.title"))
    end

    it "points at the real help endpoint for resetting the modal on reopen" do
      modal = content.find("#help-modal", visible: false)
      expect(modal["data-help-url"]).to eq(help_path)
    end
  end

  context "with CE locals" do
    before do
      render locals: { modal_id: "ce-help-modal", help_template: "activities/help/index", help_url: nil }
    end

    it "uses the CE modal id and points aria attributes at elements that exist" do
      modal = content.find("#ce-help-modal", visible: false)

      expect(modal["aria-labelledby"]).to eq("ce-help-modal-heading")
      expect(modal["aria-describedby"]).to eq("ce-help-modal-description")
      expect(content).to have_selector("##{modal['aria-describedby']}", visible: false)
    end

    it "renders CE's help content instead of Income's" do
      expect(content).to have_content(I18n.t("activities.help.index.title"))
      expect(content).to have_no_content(I18n.t("help.index.title"))
    end

    it "has nothing to reset the modal to, since CE has no sub-navigation" do
      modal = content.find("#ce-help-modal", visible: false)
      expect(modal["data-help-url"]).to be_blank
    end
  end

  it "labels the close button identically regardless of variant" do
    render

    expect(content).to have_selector("button[aria-label='#{I18n.t('help.close_modal')}']")
  end
end
