require "csv"

module PaymentBatches
  # Nómina CSV genérica (NO es el formato de un banco real). Separador ";", UTF-8.
  # Los textos que un programa de planillas interpretaría como fórmula (= + - @) se neutralizan.
  class Export
    HEADERS = %w[rut_proveedor razon_social tipo_dte folio total_clp fecha_pago referencia].freeze

    def self.call(batch)
      unless %w[approved paid].include?(batch.status)
        raise ApiError.conflict("invalid_transition", "Solo se puede exportar un lote aprobado o pagado.")
      end

      CSV.generate(col_sep: ";") do |csv|
        csv << HEADERS
        batch.payable_invoices.includes(:supplier).order(:id).each do |inv|
          csv << [ inv.supplier.rut, safe(inv.supplier.legal_name), inv.dte_type, inv.folio, inv.total_clp,
                   batch.scheduled_for.iso8601, "LOTE#{batch.id}-F#{inv.folio}" ]
        end
      end
    end

    def self.safe(text) = text.to_s.match?(/\A[=+\-@\t\r]/) ? "'#{text}" : text.to_s
  end
end
