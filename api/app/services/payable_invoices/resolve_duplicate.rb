module PayableInvoices
  # Una persona con rol de aprobación decide sobre una factura sospechosa: "no es duplicado" o "anular".
  class ResolveDuplicate
    DECISIONS = %w[not_duplicate void].freeze

    def self.call(invoice_id:, decision:, comment:, actor:)
      raise ApiError.forbidden("Solo personal de aprobación puede resolver duplicados.") unless actor.approver?
      raise ApiError.invalid("La decisión debe ser not_duplicate o void.", code: "invalid_decision") unless DECISIONS.include?(decision)
      raise ApiError.invalid("Escribe un comentario con el motivo.", code: "comment_required") if comment.to_s.strip.empty?

      PayableInvoice.transaction do
        invoice = PayableInvoice.lock.find(invoice_id)
        raise ApiError.conflict("not_suspected", "Esta factura no está pendiente de revisión de duplicado.") unless invoice.suspected? && invoice.status == "received"

        if decision == "void"
          invoice.update!(status: "voided")
        else
          invoice.update!(duplicate_review: "cleared")
        end
        AuditEvent.record!(actor: actor, action: "invoice.duplicate_#{decision}", subject: invoice,
                           data: { comment: comment.to_s.strip, suspected_duplicate_of_id: invoice.suspected_duplicate_of_id })
        invoice
      end
    end
  end
end
