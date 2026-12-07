module PayableInvoices
  # Posible duplicado: mismo proveedor, mismo total, emisión a 7 días o menos y DISTINTO folio.
  # Devuelve la factura parecida más antigua (o nil). Las anuladas no cuentan.
  class DetectSuspectedDuplicate
    def self.call(invoice)
      window = (invoice.issued_on - PayableInvoice::SUSPECT_WINDOW_DAYS)..(invoice.issued_on + PayableInvoice::SUSPECT_WINDOW_DAYS)
      PayableInvoice
        .where(supplier_id: invoice.supplier_id, total_clp: invoice.total_clp, issued_on: window)
        .where.not(folio: invoice.folio)
        .where.not(status: "voided")
        .where.not(id: invoice.id)
        .order(:issued_on, :id)
        .first
    end
  end
end
