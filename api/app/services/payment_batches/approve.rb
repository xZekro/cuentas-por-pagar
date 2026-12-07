module PaymentBatches
  # Aprueba un lote. Reglas: rol de aprobación, y la persona NO puede ser quien lo creó
  # (control de dos personas; la base lo exige además con un CHECK).
  class Approve
    def self.call(batch_id:, actor:)
      raise ApiError.forbidden("Solo personal de aprobación puede aprobar lotes.") unless actor.approver?

      PaymentBatch.transaction do
        batch = PaymentBatch.lock.find(batch_id)
        raise ApiError.forbidden("No puedes aprobar un lote que creaste tú. Debe aprobarlo otra persona.") if batch.created_by_id == actor.id
        raise ApiError.conflict("invalid_transition", "Solo se puede aprobar un lote en borrador.") unless batch.status == "draft"
        raise ApiError.invalid("El lote no tiene facturas.", code: "empty_batch") if batch.payable_invoices.none?

        batch.update!(status: "approved", approved_by: actor, approved_at: Time.current)
        AuditEvent.record!(actor: actor, action: "batch.approved", subject: batch, data: { total_clp: batch.total_clp })
        batch
      end
    end
  end
end
