class Supplier < ApplicationRecord
  has_many :payable_invoices, dependent: :restrict_with_error

  before_validation { self.rut = Rut.parse(rut)&.to_s || rut }

  validates :legal_name, presence: true
  validates :rut, presence: true, uniqueness: true
  validate :rut_is_valid

  private

  def rut_is_valid
    errors.add(:rut, "no es válido (revisa el dígito verificador)") if rut.present? && Rut.parse(rut).nil?
  end
end
