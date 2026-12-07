module InvoiceSerializer
  def self.call(i, today: Date.current)
    {
      id: i.id, supplier: { id: i.supplier_id, rut: i.supplier.rut, legal_name: i.supplier.legal_name },
      dte_type: i.dte_type, folio: i.folio, issued_on: i.issued_on, due_on: i.due_on,
      net_clp: i.net_clp, tax_clp: i.tax_clp, total_clp: i.total_clp,
      status: i.status, duplicate_review: i.duplicate_review, suspected_duplicate_of_id: i.suspected_duplicate_of_id,
      payment_batch_id: i.payment_batch_id, payable: i.payable?,
      overdue: PayableInvoice::OPEN_STATUSES.include?(i.status) && i.due_on < today,
      due_on_weekend: i.due_on.saturday? || i.due_on.sunday?
    }
  end
end
