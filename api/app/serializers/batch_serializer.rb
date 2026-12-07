module BatchSerializer
  def self.call(b, with_invoices: false)
    h = { id: b.id, status: b.status, scheduled_for: b.scheduled_for, total_clp: b.total_clp,
          invoice_count: b.payable_invoices.size, created_by_id: b.created_by_id,
          approved_by_id: b.approved_by_id, approved_at: b.approved_at, paid_at: b.paid_at }
    h[:invoices] = b.payable_invoices.includes(:supplier).order(:id).map { |i| InvoiceSerializer.call(i) } if with_invoices
    h
  end
end
