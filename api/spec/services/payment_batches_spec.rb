require "rails_helper"

RSpec.describe "Lotes de pago" do
  let(:supplier) { create(:supplier) }
  let!(:inv1) { create(:payable_invoice, supplier: supplier, total_clp: 119_000) }
  let!(:inv2) { create(:payable_invoice, supplier: supplier, net_clp: 200_000, tax_clp: 38_000, total_clp: 238_000, issued_on: Date.current - 40, due_on: Date.current - 10) }
  let(:boss) { create(:user, :approver, name: "Jefatura (otra persona)") }

  def make_batch(ids = [ inv1.id, inv2.id ], actor: clerk, date: Date.current + 1) =
    PaymentBatches::Create.call(actor: actor, scheduled_for: date.to_s, invoice_ids: ids)

  describe PaymentBatches::Create do
    it "programa las facturas y calcula el total desde ellas" do
      batch = make_batch
      expect(batch.status).to eq("draft")
      expect(batch.total_clp).to eq(357_000)
      expect(inv1.reload).to have_attributes(status: "scheduled", payment_batch_id: batch.id)
    end

    it "rechaza sospechosas, anuladas, pagadas, ya programadas y ajenas, y no toca ninguna" do
      sus = create(:payable_invoice, supplier: supplier, duplicate_review: "suspected", suspected_duplicate_of: inv1)
      voided = create(:payable_invoice, supplier: supplier, status: "voided")
      first = make_batch([ inv1.id ])
      expect { make_batch([ inv2.id, inv1.id, sus.id, voided.id, 999_999 ]) }.to raise_error(ApiError) { |e|
        reasons = e.details[:invoices].to_h { |x| [ x[:id], x[:reason] ] }
        expect(reasons).to eq(inv1.id => "in_other_batch", sus.id => "suspected_duplicate", voided.id => "voided", 999_999 => "not_found")
      }
      expect(inv2.reload.status).to eq("received")
      expect(PaymentBatch.count).to eq(1)
      expect(first.reload.payable_invoices).to contain_exactly(inv1)
    end

    it "valida fecha (no pasada, aaaa-mm-dd) y que haya facturas" do
      expect { make_batch(date: Date.current - 1) }.to raise_error(ApiError) { |e| expect(e.code).to eq("date_in_past") }
      expect { PaymentBatches::Create.call(actor: clerk, scheduled_for: "mañana", invoice_ids: [ inv1.id ]) }.to raise_error(ApiError) { |e| expect(e.code).to eq("invalid_date") }
      expect { make_batch([]) }.to raise_error(ApiError) { |e| expect(e.code).to eq("no_invoices") }
    end
  end

  describe PaymentBatches::Approve do
    it "aprueba otra persona con rol de aprobación" do
      batch = make_batch
      described_class.call(batch_id: batch.id, actor: boss)
      expect(batch.reload).to have_attributes(status: "approved", approved_by_id: boss.id)
      expect(AuditEvent.about(batch).where(action: "batch.approved")).to exist
    end

    it "quien crea el lote no lo aprueba, aunque sea aprobador" do
      creator = create(:user, :approver)
      batch = make_batch(actor: creator)
      expect { described_class.call(batch_id: batch.id, actor: creator) }.to raise_error(ApiError) { |e| expect(e.status).to eq(:forbidden) }
      expect(batch.reload.status).to eq("draft")
    end

    it "un rol sin aprobación no aprueba, y no se aprueba dos veces" do
      batch = make_batch
      expect { described_class.call(batch_id: batch.id, actor: create(:user)) }.to raise_error(ApiError) { |e| expect(e.status).to eq(:forbidden) }
      described_class.call(batch_id: batch.id, actor: boss)
      expect { described_class.call(batch_id: batch.id, actor: boss) }.to raise_error(ApiError) { |e| expect(e.status).to eq(:conflict) }
    end
  end

  describe PaymentBatches::MarkPaid do
    let(:batch) { make_batch.tap { |b| PaymentBatches::Approve.call(batch_id: b.id, actor: boss) } }

    it "paga el lote y sus facturas" do
      described_class.call(batch_id: batch.id, actor: boss)
      expect(batch.reload).to have_attributes(status: "paid")
      expect(batch.paid_at).to be_present
      expect(batch.payable_invoices.pluck(:status).uniq).to eq([ "paid" ])
    end

    it "pagar dos veces responde 409 y no repite nada (ni bitácora ni fechas)" do
      described_class.call(batch_id: batch.id, actor: boss)
      paid_at = batch.reload.paid_at
      expect { described_class.call(batch_id: batch.id, actor: boss) }.to raise_error(ApiError) { |e|
        expect(e.status).to eq(:conflict)
        expect(e.code).to eq("already_paid")
      }
      expect(batch.reload.paid_at).to eq(paid_at)
      expect(AuditEvent.where(action: "batch.paid").count).to eq(1)
    end

    it "no paga un borrador" do
      draft = make_batch([ create(:payable_invoice, supplier: supplier).id ])
      expect { described_class.call(batch_id: draft.id, actor: boss) }.to raise_error(ApiError) { |e| expect(e.code).to eq("invalid_transition") }
    end

    it "una factura pagada no puede volver a entrar a un lote" do
      described_class.call(batch_id: batch.id, actor: boss)
      expect { make_batch([ inv1.id ]) }.to raise_error(ApiError) { |e| expect(e.details[:invoices].first[:reason]).to eq("already_paid") }
    end
  end

  describe PaymentBatches::Cancel do
    it "anula un borrador y libera las facturas para otro lote" do
      batch = make_batch
      described_class.call(batch_id: batch.id, actor: clerk)
      expect(batch.reload.status).to eq("cancelled")
      expect(inv1.reload).to have_attributes(status: "received", payment_batch_id: nil)
      expect(make_batch.status).to eq("draft")
    end

    it "anula uno aprobado, pero no uno pagado ni uno ya anulado" do
      batch = make_batch
      PaymentBatches::Approve.call(batch_id: batch.id, actor: boss)
      described_class.call(batch_id: batch.id, actor: boss)
      expect(batch.reload.status).to eq("cancelled")
      expect { described_class.call(batch_id: batch.id, actor: boss) }.to raise_error(ApiError) { |e| expect(e.status).to eq(:conflict) }

      paid = make_batch.tap { |b| PaymentBatches::Approve.call(batch_id: b.id, actor: boss); PaymentBatches::MarkPaid.call(batch_id: b.id, actor: boss) }
      expect { described_class.call(batch_id: paid.id, actor: boss) }.to raise_error(ApiError) { |e| expect(e.status).to eq(:conflict) }
      expect(paid.reload.payable_invoices.pluck(:status).uniq).to eq([ "paid" ])
    end

    it "no la anula alguien ajeno sin rol de aprobación" do
      batch = make_batch
      expect { described_class.call(batch_id: batch.id, actor: create(:user)) }.to raise_error(ApiError) { |e| expect(e.status).to eq(:forbidden) }
    end
  end

  describe PaymentBatches::Export do
    it "solo exporta lotes aprobados o pagados, con formato documentado" do
      batch = make_batch
      expect { described_class.call(batch) }.to raise_error(ApiError) { |e| expect(e.status).to eq(:conflict) }
      PaymentBatches::Approve.call(batch_id: batch.id, actor: boss)
      lines = CSV.parse(described_class.call(batch.reload), col_sep: ";", headers: true)
      expect(lines.headers).to eq(PaymentBatches::Export::HEADERS)
      expect(lines.map { |l| l["total_clp"].to_i }.sum).to eq(357_000)
      expect(lines.first["referencia"]).to eq("LOTE#{batch.id}-F#{inv1.folio}")
    end

    it "neutraliza razones sociales que parecen fórmulas de planilla" do
      s = create(:supplier, legal_name: "=HYPERLINK(\"http://x\")")
      i = create(:payable_invoice, supplier: s)
      batch = make_batch([ i.id ])
      PaymentBatches::Approve.call(batch_id: batch.id, actor: boss)
      expect(described_class.call(batch.reload)).to include("'=HYPERLINK")
    end
  end
end
