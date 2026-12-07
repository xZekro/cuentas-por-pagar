module Api
  class SessionsController < ApplicationController
    skip_before_action :authenticate!, only: :create
    rate_limit to: 10, within: 3.minutes, only: :create,
               with: -> { render_error("rate_limited", "Demasiados intentos. Espera unos minutos.", :too_many_requests) }

    def create
      user = User.find_by(email: params[:email].to_s.strip.downcase)&.authenticate(params[:password].to_s)
      return render_error("invalid_credentials", "Correo o contraseña incorrectos.", :unauthorized) unless user
      session = user.sessions.create!(ip_address: request.remote_ip, user_agent: request.user_agent.to_s.first(200))
      render json: { token: session.token, user: UserSerializer.call(user) }, status: :created
    end

    def destroy
      token = authenticate_with_http_token { |t, _| t }
      Session.where(token: token).destroy_all
      head :no_content
    end
  end
end
