class ApplicationController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods

  before_action :authenticate!

  rescue_from ApiError do |e|
    render_error(e.code, e.message, e.status, e.details)
  end
  rescue_from ActiveRecord::RecordNotFound do
    render_error("not_found", "No encontramos lo que buscas.", :not_found)
  end
  rescue_from ActiveRecord::StaleObjectError do
    render_error("stale_record", ApiError.stale.message, :conflict)
  end
  rescue_from ActiveRecord::RecordInvalid do |e|
    render_error("validation_failed", e.record.errors.full_messages.to_sentence, :unprocessable_content, e.record.errors.to_hash)
  end
  rescue_from ActionController::ParameterMissing do |e|
    render_error("param_missing", "Falta el dato #{e.param}.", :unprocessable_content)
  end

  private

  def authenticate!
    token = authenticate_with_http_token { |t, _| t }
    session = token && Session.includes(:user).find_by(token: token)
    return render_error("unauthorized", "Tu sesión no es válida. Ingresa de nuevo.", :unauthorized) unless session
    Current.user = session.user
  end

  def current_user = Current.user

  def render_error(code, message, status, details = {})
    render json: { error: { code: code, message: message, details: details } }, status: status
  end
end
