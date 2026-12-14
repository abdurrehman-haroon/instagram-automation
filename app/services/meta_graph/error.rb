module MetaGraph
  class Error < StandardError
    TOKEN_CODES = [ 102, 190 ].freeze

    attr_reader :code

    def initialize(message = nil, code: nil)
      super(message)
      @code = code
    end

    def token?
      TOKEN_CODES.include?(code)
    end
  end
end
