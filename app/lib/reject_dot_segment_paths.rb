# Rejects requests whose path contains "." or ".." segments, including
# percent-encoded and ";"-suffixed spellings (e.g. /health/../assets,
# /health/%2e%2e/up, /health/..;/up, /health%2f..%2fup).
#
# Browsers and well-behaved clients normalize these segments before sending a
# request, so legitimate traffic never contains them. Downstream components
# disagree about how to interpret them: the WAF matches on the raw path, while
# ActionDispatch::Static cleans the path before looking up files. That mismatch
# let /health/../assets/... pass a "/health" WAF allow rule and still be served
# (FFS-5119). Rejecting these paths before anything else runs removes the
# ambiguity.
class RejectDotSegmentPaths
  DOT_SEGMENTS = %w[. ..].freeze

  def initialize(app)
    @app = app
  end

  def call(env)
    return bad_request if dot_segment_path?(env["PATH_INFO"])

    @app.call(env)
  end

  private

  def dot_segment_path?(path)
    return false if path.nil? || path.empty?

    decoded = Rack::Utils.unescape_path(path)
    decoded.split(%r{[/\\]}).any? do |segment|
      DOT_SEGMENTS.include?(segment.split(";", 2).first)
    end
  rescue ArgumentError
    true
  end

  def bad_request
    [ 400, { "content-type" => "text/plain", "content-length" => "11" }, [ "Bad Request" ] ]
  end
end
