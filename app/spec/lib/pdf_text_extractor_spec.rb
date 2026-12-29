require "rails_helper"

RSpec.describe PdfTextExtractor do
  subject(:text) { described_class.new(pdf).text }

  let(:pdf) { instance_double(PDF::Reader, pages: [ page ]) }
  let(:page) { instance_double(PDF::Reader::Page, runs: runs) }
  let(:runs) { [] }

  def run(text, x:, y:, width:, font_size: 12)
    PDF::Reader::TextRun.new(x, y, width, font_size, text)
  end

  it "returns an empty string for a blank page" do
    expect(text).to eq("")
  end

  context "with a wrapped label and a vertically centered value" do
    let(:runs) do
      [
        run("created", x: 50, y: 682, width: 40),
        run("June 18, 2024", x: 300, y: 691, width: 80),
        run("Date the income report was", x: 50, y: 700, width: 160)
      ]
    end

    it "finishes the label before reading the value regardless of run order" do
      expect(text).to eq("Date the income report was created June 18, 2024")
    end
  end

  context "with a wrapped value and a vertically centered label" do
    let(:runs) do
      [
        run("September 23, 2026 to December 22,", x: 300, y: 700, width: 210),
        run("Date range for the income report", x: 50, y: 691, width: 185),
        run("2026", x: 300, y: 682, width: 30)
      ]
    end

    it "reads the label before the complete value" do
      expect(text).to eq("Date range for the income report September 23, 2026 to December 22, 2026")
    end
  end

  context "with wrapping in both columns and another row below" do
    let(:runs) do
      [
        run("Reporting", x: 50, y: 700, width: 60),
        run("September 23, 2026 to", x: 300, y: 700, width: 130),
        run("period", x: 50, y: 682, width: 40),
        run("December 22, 2026", x: 300, y: 682, width: 110),
        run("Confirmation code", x: 50, y: 646, width: 110),
        run("SANDBOX123", x: 300, y: 646, width: 80)
      ]
    end

    it "unwraps each cell while preserving row order" do
      expect(text).to eq("Reporting period September 23, 2026 to December 22, 2026 Confirmation code SANDBOX123")
    end
  end

  context "with three columns and right-aligned wrapped text" do
    let(:runs) do
      [
        run("Reported", x: 50, y: 700, width: 55),
        run("$100.00", x: 250, y: 691, width: 50),
        run("Forty hours of", x: 400, y: 700, width: 90),
        run("income", x: 65, y: 682, width: 40),
        run("work", x: 460, y: 682, width: 30)
      ]
    end

    it "uses horizontal extents to keep wrapped text in its column" do
      expect(text).to eq("Reported income $100.00 Forty hours of work")
    end
  end

  context "with inline font changes and slightly different baselines" do
    let(:runs) do
      [
        run("Income", x: 50, y: 700, width: 40),
        run("report", x: 94, y: 700.5, width: 35, font_size: 13),
        run("ing", x: 129, y: 700, width: 16),
        run("period", x: 149, y: 700, width: 40)
      ]
    end

    it "orders fragments by x and preserves word boundaries" do
      expect(text).to eq("Income reporting period")
    end
  end

  context "with whitespace-only runs and a wrapped paragraph" do
    let(:runs) do
      [
        run("First line", x: 50, y: 700, width: 70),
        run("  ", x: 50, y: 691, width: 400),
        run("second  line", x: 50, y: 682, width: 80)
      ]
    end

    it "normalizes whitespace and joins the paragraph" do
      expect(text).to eq("First line second line")
    end
  end

  context "with tightly spaced rows" do
    subject(:text) { described_class.new(pdf, line_spacing: 1.0).text }

    let(:runs) do
      [
        run("First", x: 50, y: 700, width: 30),
        run("$100", x: 300, y: 700, width: 30),
        run("Second", x: 50, y: 682, width: 40),
        run("$200", x: 300, y: 682, width: 30)
      ]
    end

    it "allows a smaller row-spacing threshold" do
      expect(text).to eq("First $100 Second $200")
    end
  end

  context "with more than one page" do
    let(:runs) { [ run("First page", x: 50, y: 20, width: 60) ] }
    let(:next_page) do
      instance_double(PDF::Reader::Page, runs: [ run("Second page", x: 50, y: 700, width: 70) ])
    end
    let(:pdf) { instance_double(PDF::Reader, pages: [ page, next_page ]) }

    it "preserves page order and separates text at page boundaries" do
      expect(text).to eq("First page Second page")
    end
  end
end
