require "rails_helper"

RSpec.describe PayableInvoices::Register do
  let(:supplier) { create(:supplier, legal_name: "Insumos Del Valle Ltda. (ficticia)") }
  let(:attrs) { { dte_type: 33, folio: 8841, issued_on: Date.current - 3, due_on: Date.current + 27, net_clp: 100_000, tax_clp: 19_000, total_clp: 119_000 } }

  def register(over = {}) = described_class.call(actor: clerk, supplier: supplier, attributes: attrs.merge(over))

  it "registra una factura normal y deja bitácora" do
    inv = register
    expect(inv).to be_persisted
    expect(inv.duplicate_review).to eq("none")
    expect(AuditEvent.about(inv).where(action: "invoice.registered")).to exist
  end

  it "rechaza el duplicado exacto con 409 y mensaje claro" do
    first = register
    expect { register }.to raise_error(ApiError) { |e|
      expect(e.code).to eq("duplicate_invoice")
      expect(e.status).to eq(:conflict)
      expect(e.message).to include("folio 8841", "Insumos Del Valle")
      expect(e.details).to eq(existing_invoice_id: first.id)
    }
    expect(PayableInvoice.count).to eq(1)
  end

  it "el mismo folio con otro tipo de documento NO es duplicado" do
    register
    expect(register(dte_type: 34, tax_clp: 0, net_clp: 119_000)).to be_persisted
  end

  it "una anulada sigue bloqueando el folio (no se reutiliza)" do
    register.update!(status: "voided")
    expect { register }.to raise_error(ApiError, /Ya existe/)
  end

  describe "posible duplicado" do
    before { register }

    it "marca sospechosa si mismo proveedor, mismo total, emisión a <= 7 días y distinto folio" do
      inv = register(folio: 8842, issued_on: Date.current + 4) # 7 días de diferencia: entra
      expect(inv.duplicate_review).to eq("suspected")
      expect(inv.suspected_duplicate_of_id).to eq(PayableInvoice.find_by(folio: 8841).id)
      expect(inv.payable?).to be(false)
    end

    it "no marca si pasan 8 días, si el total difiere o si es otro proveedor" do
      expect(register(folio: 8843, issued_on: Date.current + 5).duplicate_review).to eq("none")
      expect(register(folio: 8844, net_clp: 100_001, total_clp: 119_001).duplicate_review).to eq("none")
      other = create(:supplier)
      other_inv = described_class.call(actor: clerk, supplier: other, attributes: attrs.merge(folio: 1))
      expect(other_inv.duplicate_review).to eq("none")
    end

    it "una factura anulada no genera sospecha" do
      PayableInvoice.find_by(folio: 8841).update!(status: "voided")
      expect(register(folio: 8845).duplicate_review).to eq("none")
    end
  end

  it "rechaza totales que no cuadran" do
    expect { register(total_clp: 120_000) }.to raise_error(ActiveRecord::RecordInvalid, /neto \+ IVA/)
  end
end
