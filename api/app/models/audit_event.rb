# Bitácora solo de inserción: una vez guardado, un evento no se edita ni se borra.
class AuditEvent < ApplicationRecord
  belongs_to :actor, class_name: "User", optional: true

  scope :about, ->(record) { where(subject_type: record.class.name, subject_id: record.id) }

  validates :action, :subject_type, :subject_id, presence: true

  before_update { raise ActiveRecord::ReadOnlyRecord, "La bitácora no se edita" }
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "La bitácora no se borra" }

  def self.record!(actor:, action:, subject:, data: {})
    create!(actor: actor, action: action, subject_type: subject.class.name, subject_id: subject.id, data: data, created_at: Time.current)
  end
end
