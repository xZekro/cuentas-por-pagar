class User < ApplicationRecord
  ROLES = %w[clerk approver admin].freeze

  has_secure_password
  has_many :sessions, dependent: :destroy

  normalizes :email, with: ->(e) { e.strip.downcase }

  validates :email, presence: true, uniqueness: true
  validates :name, presence: true
  validates :role, inclusion: { in: ROLES }

  # Solo aprobación y administración pueden aprobar lotes, marcarlos pagados y resolver duplicados.
  def approver? = role.in?(%w[approver admin])
end
