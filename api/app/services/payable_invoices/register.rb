module PayableInvoices
  # Registra una factura de proveedor.
  # - Duplicado exacto (proveedor + tipo + folio): se rechaza con 409. Lo decide el índice único de la base;
  #   el chequeo previo solo sirve para dar un mensaje claro sin ensuciar la transacción.
  # - Posible duplicado: se acepta, queda marcada "suspected" y no se puede pagar hasta que una persona decida.
  class Register
    def self.call(actor:, supplier:, attributes:)
      existing = PayableInvoice.find_by(supplier: supplier, dte_type: attributes[:dte_type], folio: attributes[:folio])
      raise duplicate_error(existing) if existing

      invoice = PayableInvoice.new(attributes.merge(supplier: supplier))
      invoice.validate!
      if (other = DetectSuspectedDuplicate.call(invoice))
        invoice.duplicate_review = "suspected"
        invoice.suspected_duplicate_of = other
      end

      PayableInvoice.transaction do
        invoice.save!
        AuditEvent.record!(actor: actor, action: "invoice.registered", subject: invoice,
                           data: { total_clp: invoice.total_clp, duplicate_review: invoice.duplicate_review,
                                   suspected_duplicate_of_id: other&.id }.compact)
      end
      invoice
    rescue ActiveRecord::RecordNotUnique
      # Carrera: otra petición insertó el mismo documento entre el chequeo y el INSERT.
      raise duplicate_error(PayableInvoice.find_by(supplier: supplier, dte_type: attributes[:dte_type], folio: attributes[:folio]))
    end

    def self.duplicate_error(existing)
      ApiError.conflict("duplicate_invoice",
                        "Ya existe la factura folio #{existing&.folio} de #{existing&.supplier&.legal_name}. No se registró de nuevo.",
                        details: { existing_invoice_id: existing&.id })
    end
  end
end
