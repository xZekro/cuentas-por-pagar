module PayableInvoices
  # Vencimientos agrupados en el servidor. "Hoy" es la fecha de Santiago, no la del navegador ni la de UTC.
  # Solo cuentan las facturas abiertas (recibidas o programadas): las pagadas y anuladas no se cobran.
  class DueBuckets
    BUCKETS = %w[overdue next_7_days later].freeze

    def self.scope(bucket, today: Date.current)
      open = PayableInvoice.open
      case bucket
      when "overdue" then open.where(due_on: ...today)
      when "next_7_days" then open.where(due_on: today..(today + 7))
      when "later" then open.where("due_on > ?", today + 7)
      else raise ApiError.invalid("El grupo debe ser overdue, next_7_days o later.", code: "invalid_bucket")
      end
    end
  end
end
