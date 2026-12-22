require "pdf-reader"

# Reconstructs reading order for horizontal, left-to-right report text. Adjacent
# table rows need vertical padding: runs separated by at most line_spacing times
# the smaller font size merge into one row and are read column by column. Pass a
# lower line_spacing (for example, 1.0) for layouts with unpadded rows. Coordinates
# alone cannot distinguish adjacent rows from wrapped lines within a cell.
class PdfTextExtractor
  def initialize(pdf, line_spacing: 1.75, column_gap: 1.0, baseline_tolerance: 0.25)
    @pdf = pdf
    @line_spacing = line_spacing
    @column_gap = column_gap
    @baseline_tolerance = baseline_tolerance
  end

  def text
    @pdf.pages.flat_map do |page|
      runs = page.runs.reject { |run| run.text.strip.empty? }
      rows(runs).flat_map do |row|
        columns(row).map { |column| column_text(column) }
      end
    end.join(" ").gsub(/\s+/, " ").strip
  end

  private

  def rows(runs)
    runs.sort_by { |run| [ -run.y, run.x ] }.chunk_while do |above, below|
      above.y - below.y <= [ above.font_size, below.font_size ].min * @line_spacing
    end
  end

  def columns(runs)
    columns = []
    rightmost = nil

    runs.sort_by(&:x).each do |run|
      if rightmost.nil? || run.x - rightmost.endx > [ rightmost.font_size, run.font_size ].min * @column_gap
        columns << [ run ]
        rightmost = run
      else
        columns.last << run
        rightmost = run if run.endx > rightmost.endx
      end
    end

    columns
  end

  def column_text(runs)
    lines = []
    runs.sort_by { |run| [ -run.y, run.x ] }.each do |run|
      first = lines.last&.first
      if first && first.y - run.y <= [ first.font_size, run.font_size ].min * @baseline_tolerance
        lines.last << run
      else
        lines << [ run ]
      end
    end

    lines.map do |line|
      previous = nil
      line.sort_by(&:x).each_with_object("") do |run, text|
        if previous && run.x - previous.endx >= [ previous.font_size, run.font_size ].min * 0.2
          text << " "
        end
        text << run.text
        previous = run
      end
    end.join(" ")
  end
end
