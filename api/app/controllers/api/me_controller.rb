module Api
  class MeController < ApplicationController
    def show = render(json: UserSerializer.call(current_user))
  end
end
