module PaymentBatches
  # Arma un lote en borrador. Una factura solo entra si está recibida, sin sospecha de duplicado y sin lote.
  # Las filas se bloquean (SELECT ... FOR UPDATE) para que dos lotes simultáneos no tomen la misma factura.
  class Create
    def self.call(actor:, scheduled_for:, invoice_ids:)
      date = begin
        Date.iso8601(scheduled_for.to_s)
      rescue ArgumentError
        raise ApiError.invalid("La fecha de pago debe ser aaaa-mm-dd.", code: "invalid_date")
      end
      raise ApiError.invalid("La fecha de pago no puede ser anterior a hoy.", code: "date_in_past") if date < Date.current

      ids = Array(invoice_ids).map { |i| Integer(i, exception: false) }.compact.uniq
      raise ApiError.invalid("Elige al menos una factura.", code: "no_invoices") if ids.empty?

      PaymentBatch.transaction do
        invoices = PayableInvoice.where(id: ids).order(:id).lock.to_a
        problems = problems_for(ids, invoices)
        raise ApiError.invalid("Algunas facturas no se pueden pagar.", code: "invoices_not_payable", details: { invoices: problems }) if problems.any?

        batch = PaymentBatch.create!(scheduled_for: date, created_by: actor)
        invoices.each { |inv| inv.update!(status: "scheduled", payment_batch: batch) }
        AuditEvent.record!(actor: actor, action: "batch.created", subject: batch,
                           data: { invoice_ids: ids, total_clp: batch.total_clp, scheduled_for: date.to_s })
        batch
      end
    end

    def self.problems_for(ids, invoices)
      found = invoices.index_by(&:id)
      ids.filter_map do |id|
        inv = found[id]
        reason =
          if inv.nil? then "not_found"
          elsif inv.suspected? then "suspected_duplicate"
          elsif inv.status == "voided" then "voided"
          elsif inv.status == "paid" then "already_paid"
          elsif inv.payment_batch_id then "in_other_batch"
          end
        { id: id, reason: reason } if reason
      end
    end
  end
end
