class PayableInvoice < ApplicationRecord
  DTE_TYPES = [ 33, 34 ].freeze # 33 factura afecta, 34 factura exenta
  STATUSES = %w[received scheduled paid voided].freeze
  OPEN_STATUSES = %w[received scheduled].freeze
  SUSPECT_WINDOW_DAYS = 7

  belongs_to :supplier
  belongs_to :payment_batch, optional: true
  belongs_to :suspected_duplicate_of, class_name: "PayableInvoice", optional: true

  validates :dte_type, inclusion: { in: DTE_TYPES, message: "debe ser 33 o 34" }
  validates :folio, numericality: { only_integer: true, greater_than: 0 }
  validates :issued_on, :due_on, presence: true
  validates :net_clp, :tax_clp, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :total_clp, numericality: { only_integer: true, greater_than: 0 }
  validate :total_is_net_plus_tax
  validate :due_not_before_issue

  scope :open, -> { where(status: OPEN_STATUSES) }

  def suspected? = duplicate_review == "suspected"

  # Se puede incluir en un lote solo si está recibida, sin sospecha y sin lote.
  def payable? = status == "received" && !suspected? && payment_batch_id.nil?

  private

  def total_is_net_plus_tax
    return if net_clp.nil? || tax_clp.nil? || total_clp.nil?
    errors.add(:total_clp, "debe ser neto + IVA") unless total_clp == net_clp + tax_clp
  end

  def due_not_before_issue
    errors.add(:due_on, "no puede ser anterior a la emisión") if issued_on && due_on && due_on < issued_on
  end
end
