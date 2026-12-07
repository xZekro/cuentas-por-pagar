require "csv"

module PayableInvoices
  # Importa facturas desde CSV (separador ";" o ","), TODO O NADA: si una línea falla, no se guarda ninguna
  # y se informa cada línea con su motivo. Columnas: rut_proveedor, tipo_dte, folio, emision, vencimiento, neto, iva
  class ImportCsv
    MAX_BYTES = 1_000_000
    MAX_ROWS = 500
    HEADERS = %w[rut_proveedor tipo_dte folio emision vencimiento neto iva].freeze

    def self.call(text:, actor:)
      text = text.to_s.delete_prefix("﻿")
      raise ApiError.invalid("El archivo está vacío.", code: "empty_file") if text.strip.empty?
      raise ApiError.new("file_too_large", "El archivo supera 1 MB.", status: :content_too_large) if text.bytesize > MAX_BYTES

      sep = text.lines.first.count(";") >= text.lines.first.count(",") ? ";" : ","
      table = CSV.parse(text, headers: true, col_sep: sep, skip_blanks: true, header_converters: ->(h) { h.to_s.strip.downcase })
      missing = HEADERS - table.headers
      raise ApiError.invalid("Faltan columnas: #{missing.join(', ')}.", code: "missing_columns") if missing.any?
      raise ApiError.invalid("Máximo #{MAX_ROWS} filas por archivo.", code: "too_many_rows") if table.size > MAX_ROWS

      create_all(table, actor)
    rescue CSV::MalformedCSVError => e
      raise ApiError.invalid("CSV mal formado: #{e.message}", code: "malformed_csv")
    end

    def self.create_all(table, actor)
      created = []
      errors = []
      suppliers = Supplier.all.index_by(&:rut)

      PayableInvoice.transaction do
        table.each.with_index(2) do |row, line| # línea 1 = encabezado
          created << register_row(row, suppliers, actor)
        rescue ApiError => e
          errors << { line: line, code: e.code, message: e.message }
        rescue ActiveRecord::RecordInvalid => e
          errors << { line: line, code: "validation_failed", message: e.record.errors.full_messages.to_sentence }
        end
        raise ActiveRecord::Rollback if errors.any?
      end

      if errors.any?
        raise ApiError.invalid("No se importó nada: #{errors.size} línea(s) con error.", code: "import_failed", details: { errors: errors })
      end
      created
    end

    def self.register_row(row, suppliers, actor)
      rut = Rut.parse(row["rut_proveedor"])
      raise ApiError.invalid("RUT de proveedor inválido.", code: "invalid_rut") unless rut
      supplier = suppliers[rut.to_s] or raise ApiError.invalid("No existe un proveedor con RUT #{rut}.", code: "unknown_supplier")

      Register.call(actor: actor, supplier: supplier, attributes: {
        dte_type: int(row["tipo_dte"], "tipo_dte"), folio: int(row["folio"], "folio"),
        issued_on: date(row["emision"], "emision"), due_on: date(row["vencimiento"], "vencimiento"),
        net_clp: int(row["neto"], "neto"), tax_clp: int(row["iva"], "iva"),
        total_clp: int(row["neto"], "neto") + int(row["iva"], "iva")
      })
    end

    def self.int(value, name)
      text = value.to_s.strip
      raise ApiError.invalid("#{name}: debe ser un entero sin puntos ni decimales.", code: "invalid_number") unless text.match?(/\A\d{1,15}\z/)
      text.to_i
    end

    def self.date(value, name)
      Date.iso8601(value.to_s.strip)
    rescue ArgumentError
      raise ApiError.invalid("#{name}: la fecha debe ser aaaa-mm-dd.", code: "invalid_date")
    end
  end
end
