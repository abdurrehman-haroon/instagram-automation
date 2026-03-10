class BusinessContextsController < ApplicationController
  def index
    @business_contexts = BusinessContext.order(updated_at: :desc)
  end

  def show
    @business_context = BusinessContext.find(params[:id])
  end
end
