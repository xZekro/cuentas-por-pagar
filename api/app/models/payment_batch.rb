class PaymentBatch < ApplicationRecord
  STATUSES = %w[draft approved paid cancelled].freeze

  belongs_to :created_by, class_name: "User"
  belongs_to :approved_by, class_name: "User", optional: true
  has_many :payable_invoices, dependent: :restrict_with_error

  # El total no se guarda: se calcula desde las facturas para que nunca quede desalineado.
  def total_clp = payable_invoices.sum(:total_clp)
end
