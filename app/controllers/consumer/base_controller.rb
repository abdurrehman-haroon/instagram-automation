module Consumer
  # The business's own pages use their own layout and Tailwind styles.
  class BaseController < ApplicationController
    layout "consumer"
  end
end
