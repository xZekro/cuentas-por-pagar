require "rails_helper"

RSpec.describe PayableInvoices::DueBuckets do
  let(:supplier) { create(:supplier) }

  def inv(due, **over) = create(:payable_invoice, supplier: supplier, issued_on: Date.new(2026, 11, 1), due_on: due, **over)

  it "agrupa por vencimiento y deja fuera pagadas y anuladas" do
    travel_to Time.find_zone("Santiago").local(2026, 12, 9, 10) do
      overdue = inv(Date.new(2026, 12, 8))
      today = inv(Date.new(2026, 12, 9))
      d7 = inv(Date.new(2026, 12, 16))
      later = inv(Date.new(2026, 12, 17))
      inv(Date.new(2026, 12, 1), status: "voided")
      expect(described_class.scope("overdue")).to contain_exactly(overdue)
      expect(described_class.scope("next_7_days")).to contain_exactly(today, d7)
      expect(described_class.scope("later")).to contain_exactly(later)
    end
  end

  it "'hoy' es la fecha de Santiago: a las 22:30 de Santiago ya es el día siguiente en UTC, pero sigue siendo hoy" do
    inv = inv(Date.new(2026, 12, 9))
    travel_to Time.utc(2026, 12, 10, 1, 30) do # 22:30 del 9 de dic. en Santiago (UTC-3 en verano)
      expect(Date.current).to eq(Date.new(2026, 12, 9))
      expect(described_class.scope("next_7_days")).to include(inv)
      expect(described_class.scope("overdue")).not_to include(inv)
    end
    travel_to Time.utc(2026, 12, 10, 3, 30) do # 00:30 del 10 en Santiago: ahora sí venció
      expect(described_class.scope("overdue")).to include(inv)
    end
  end

  it "rechaza un grupo desconocido" do
    expect { described_class.scope("hoy") }.to raise_error(ApiError) { |e| expect(e.code).to eq("invalid_bucket") }
  end
end
