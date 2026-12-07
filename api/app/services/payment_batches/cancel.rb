module PaymentBatches
  # Anula un lote (borrador o aprobado) y libera sus facturas para que puedan ir en otro. Uno pagado no se anula.
  class Cancel
    def self.call(batch_id:, actor:)
      PaymentBatch.transaction do
        batch = PaymentBatch.lock.find(batch_id)
        unless actor.approver? || batch.created_by_id == actor.id
          raise ApiError.forbidden("Solo quien creó el lote o personal de aprobación puede anularlo.")
        end
        unless %w[draft approved].include?(batch.status)
          raise ApiError.conflict("invalid_transition", "Un lote pagado o ya anulado no se puede anular.")
        end

        released = batch.payable_invoices.order(:id).lock.to_a
        released.each { |inv| inv.update!(status: "received", payment_batch: nil) }
        batch.update!(status: "cancelled")
        AuditEvent.record!(actor: actor, action: "batch.cancelled", subject: batch, data: { released_invoice_ids: released.map(&:id) })
        batch
      end
    end
  end
end
