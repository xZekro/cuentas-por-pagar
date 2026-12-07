module ApiHelpers
  def auth_headers(user) = { "Authorization" => "Bearer #{user.sessions.create!.token}" }

  def json = JSON.parse(response.body)

  def clerk = @clerk ||= create(:user, name: "Camila (registra)")
  def approver = @approver ||= create(:user, :approver, name: "Paula (aprueba)")
end

RSpec.configure do |c|
  c.include FactoryBot::Syntax::Methods
  c.include ApiHelpers
  c.include ActiveSupport::Testing::TimeHelpers
end
