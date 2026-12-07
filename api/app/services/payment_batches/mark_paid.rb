module PaymentBatches
  # Marca como pagado (simulado) un lote aprobado. Repetirlo responde 409 y no cambia nada: no hay segundo pago.
  class MarkPaid
    def self.call(batch_id:, actor:)
      raise ApiError.forbidden("Solo personal de aprobación puede marcar un lote como pagado.") unless actor.approver?

      PaymentBatch.transaction do
        batch = PaymentBatch.lock.find(batch_id)
        raise ApiError.conflict("already_paid", "Este lote ya fue marcado como pagado. No se repitió nada.") if batch.status == "paid"
        raise ApiError.conflict("invalid_transition", "Solo se puede pagar un lote aprobado.") unless batch.status == "approved"

        invoices = batch.payable_invoices.order(:id).lock.to_a
        invoices.each { |inv| inv.update!(status: "paid") }
        batch.update!(status: "paid", paid_at: Time.current)
        AuditEvent.record!(actor: actor, action: "batch.paid", subject: batch, data: { total_clp: invoices.sum(&:total_clp), invoices: invoices.size })
        batch
      end
    end
  end
end
