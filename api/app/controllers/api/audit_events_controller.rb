module Api
  class AuditEventsController < ApplicationController
    def index
      raise ApiError.forbidden("Solo personal de aprobación ve la bitácora.") unless current_user.approver?
      scope = AuditEvent.order(id: :desc).limit(200)
      scope = scope.where(subject_type: params[:subject_type], subject_id: params[:subject_id]) if params[:subject_type].present? && params[:subject_id].present?
      render json: scope.map { |e| { id: e.id, actor_id: e.actor_id, action: e.action, subject_type: e.subject_type, subject_id: e.subject_id, data: e.data, created_at: e.created_at } }
    end
  end
end
