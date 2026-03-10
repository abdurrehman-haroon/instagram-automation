class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  rescue_from ActiveRecord::RecordNotFound, with: :handle_record_not_found
  rescue_from ActionController::ParameterMissing, with: :handle_parameter_missing
  rescue_from ActiveRecord::RecordInvalid, with: :handle_record_invalid
  rescue_from UnauthorizedError, with: :handle_unauthorized
  rescue_from AuthorizationError, with: :handle_forbidden
  rescue_from StandardError, with: :handle_internal_error

  private

  def render_success_response(data: {}, message: "Success", status: :ok, meta: {})
    return head :no_content if status.to_sym == :no_content

    render json: {
      success: true,
      message: message,
      data: data || {},
      meta: meta || {}
    }, status: status
  end

  def render_error_response(message: "Something went wrong", errors: [], status: :unprocessable_entity, error_code: nil)
    render json: {
      success: false,
      message: message,
      errors: Array(errors).compact,
      error_code: error_code
    }, status: status
  end

  def handle_record_not_found(exception)
    raise exception unless api_request?

    render_error_response(
      message: "Resource not found",
      errors: [exception.message],
      status: :not_found,
      error_code: "NOT_FOUND"
    )
  end

  def handle_parameter_missing(exception)
    raise exception unless api_request?

    render_error_response(
      message: "Missing required parameter",
      errors: [exception.message],
      status: :bad_request,
      error_code: "PARAMETER_MISSING"
    )
  end

  def handle_record_invalid(exception)
    raise exception unless api_request?

    render_error_response(
      message: "Validation failed",
      errors: exception.record.errors.full_messages,
      status: :unprocessable_entity,
      error_code: "VALIDATION_FAILED"
    )
  end

  def handle_unauthorized(exception)
    raise exception unless api_request?

    render_error_response(
      message: "Unauthorized",
      errors: [exception.message],
      status: :unauthorized,
      error_code: "UNAUTHORIZED"
    )
  end

  def handle_forbidden(exception)
    raise exception unless api_request?

    render_error_response(
      message: "Forbidden",
      errors: [exception.message],
      status: :forbidden,
      error_code: "FORBIDDEN"
    )
  end

  def handle_internal_error(exception)
    raise exception unless api_request?
    raise exception if Rails.env.development? || Rails.env.test?

    Rails.logger.error("[API_INTERNAL_ERROR] #{exception.class}: #{exception.message}")
    Rails.logger.error(exception.backtrace.join("\n")) if exception.backtrace

    render_error_response(
      message: "Internal server error",
      errors: [],
      status: :internal_server_error,
      error_code: "INTERNAL_SERVER_ERROR"
    )
  end

  def api_request?
    request.path.start_with?("/api/") || request.format.json?
  end
end
