require "rails_helper"

RSpec.describe PayableInvoices::ResolveDuplicate do
  let(:supplier) { create(:supplier) }
  let!(:original) { create(:payable_invoice, supplier: supplier, folio: 1) }
  let!(:suspect) do
    PayableInvoices::Register.call(actor: clerk, supplier: supplier,
      attributes: { dte_type: 33, folio: 2, issued_on: original.issued_on + 1, due_on: original.due_on, net_clp: 100_000, tax_clp: 19_000, total_clp: 119_000 })
  end

  def resolve(decision, comment: "Revisé el PDF", actor: approver) = described_class.call(invoice_id: suspect.id, decision: decision, comment: comment, actor: actor)

  it "'no es duplicado' la libera para pago y deja el motivo en la bitácora" do
    expect(suspect.duplicate_review).to eq("suspected")
    resolve("not_duplicate")
    expect(suspect.reload).to have_attributes(duplicate_review: "cleared", status: "received")
    expect(suspect.payable?).to be(true)
    expect(AuditEvent.find_by(action: "invoice.duplicate_not_duplicate").data["comment"]).to eq("Revisé el PDF")
  end

  it "'anular' la deja anulada" do
    resolve("void")
    expect(suspect.reload.status).to eq("voided")
  end

  it "exige comentario, decisión válida y rol de aprobación" do
    expect { resolve("void", comment: "  ") }.to raise_error(ApiError) { |e| expect(e.code).to eq("comment_required") }
    expect { resolve("maybe") }.to raise_error(ApiError) { |e| expect(e.code).to eq("invalid_decision") }
    expect { resolve("void", actor: clerk) }.to raise_error(ApiError) { |e| expect(e.status).to eq(:forbidden) }
    expect(suspect.reload.duplicate_review).to eq("suspected")
  end

  it "no se puede resolver dos veces" do
    resolve("not_duplicate")
    expect { resolve("void") }.to raise_error(ApiError) { |e| expect(e.code).to eq("not_suspected") }
  end
end
