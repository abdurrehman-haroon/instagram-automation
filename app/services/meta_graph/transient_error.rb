module MetaGraph
  # A temporary failure where Meta did not act on the request, so it is safe to try again.
  class TransientError < Error
    # Downtime (1, 2) and rate limits.
    CODES = [ 1, 2, 4, 17, 32, 341, 613, 80001, 80002, 80006 ].freeze
  end
end
