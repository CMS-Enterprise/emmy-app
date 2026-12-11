require "rails_helper"

RSpec.describe "help/_feedback_section", type: :view do
  let(:content) { Capybara.string(rendered) }

  context "with no locals" do
    before { render }

    it "defaults to Income's existing heading id" do
      expect(content).to have_selector("section[aria-labelledby='help-feedback-heading']")
      expect(content).to have_selector("h3#help-feedback-heading")
    end
  end

  context "with a heading_id local" do
    before { render locals: { heading_id: "ce-help-feedback-heading" } }

    it "uses the given id instead, so two renders on one page don't collide" do
      expect(content).to have_selector("section[aria-labelledby='ce-help-feedback-heading']")
      expect(content).to have_selector("h3#ce-help-feedback-heading")
      expect(content).to have_no_selector("#help-feedback-heading")
    end
  end

  it "renders the shared copy and an outlined feedback link that opens in a new tab" do
    render

    expect(content).to have_content(I18n.t("help.index.feedback_description"))
    expect(content).to have_content(I18n.t("help.index.feedback_heading"))
    expect(content).to have_selector("a.usa-button--outline.width-full[target='_blank']", text: I18n.t("shared.footer.feedback"))
  end
end
