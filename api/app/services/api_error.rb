# Error con formato único de la API: { error: { code, message, details } }
class ApiError < StandardError
  attr_reader :code, :status, :details

  def initialize(code, message, status:, details: {})
    super(message)
    @code, @status, @details = code, status, details
  end

  def self.conflict(code, message, details: {}) = new(code, message, status: :conflict, details: details)
  def self.stale = conflict("stale_record", "Otra persona modificó esto al mismo tiempo. Recarga para ver el estado actual.")
  def self.forbidden(msg = "No tienes permiso para hacer esto.") = new("forbidden", msg, status: :forbidden)
  def self.invalid(msg, code: "validation_failed", details: {}) = new(code, msg, status: :unprocessable_content, details: details)
end
