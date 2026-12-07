require "rails_helper"

# Estas pruebas se saltan los modelos (insert_all / update_columns) para demostrar que la BASE protege sola.
RSpec.describe "Restricciones de la base" do
  def raw_invoice(**over)
    s = over.delete(:supplier) || create(:supplier)
    { supplier_id: s.id, dte_type: 33, folio: 1, issued_on: Date.current, due_on: Date.current + 10,
      net_clp: 100, tax_clp: 19, total_clp: 119, status: "received", duplicate_review: "none",
      created_at: Time.current, updated_at: Time.current }.merge(over)
  end

  def insert!(attrs) = PayableInvoice.insert_all!([ attrs ])

  # Una violación aborta la transacción de la prueba; cada intento va en su propio savepoint.
  def in_savepoint(&block) = ActiveRecord::Base.transaction(requires_new: true, &block)

  it "rechaza el duplicado exacto (proveedor + tipo + folio)" do
    s = create(:supplier)
    insert!(raw_invoice(supplier: s))
    expect { in_savepoint { insert!(raw_invoice(supplier: s)) } }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "acepta el mismo folio con otro tipo de documento (33 y 34) y en otro proveedor" do
    s = create(:supplier)
    insert!(raw_invoice(supplier: s))
    expect { in_savepoint { insert!(raw_invoice(supplier: s, dte_type: 34)) } }.not_to raise_error
    expect { in_savepoint { insert!(raw_invoice) } }.not_to raise_error
  end

  it "exige total = neto + IVA, total > 0, vencimiento >= emisión y tipo 33/34" do
    expect { in_savepoint { insert!(raw_invoice(total_clp: 120)) } }.to raise_error(ActiveRecord::StatementInvalid, /invoices_total_sum/)
    expect { in_savepoint { insert!(raw_invoice(net_clp: 0, tax_clp: 0, total_clp: 0)) } }.to raise_error(ActiveRecord::StatementInvalid, /invoices_amounts_positive/)
    expect { in_savepoint { insert!(raw_invoice(due_on: Date.current - 1)) } }.to raise_error(ActiveRecord::StatementInvalid, /invoices_due_after_issue/)
    expect { in_savepoint { insert!(raw_invoice(dte_type: 61)) } }.to raise_error(ActiveRecord::StatementInvalid, /invoices_dte_type_check/)
  end

  it "no deja que una factura sospechosa quede programada o pagada, ni una programada sin lote" do
    expect { in_savepoint { insert!(raw_invoice(status: "scheduled")) } }.to raise_error(ActiveRecord::StatementInvalid, /invoices_batch_coherent/)
    batch = create(:payment_batch)
    expect { in_savepoint { insert!(raw_invoice(status: "scheduled", payment_batch_id: batch.id, duplicate_review: "suspected")) } }
      .to raise_error(ActiveRecord::StatementInvalid, /invoices_suspected_blocked/)
  end

  it "impide que quien crea el lote lo apruebe" do
    batch = create(:payment_batch)
    expect { in_savepoint { batch.update_columns(status: "approved", approved_by_id: batch.created_by_id, approved_at: Time.current) } }
      .to raise_error(ActiveRecord::StatementInvalid, /batches_two_people/)
  end

  it "exige coherencia entre estado y fechas del lote" do
    batch = create(:payment_batch)
    other = create(:user, :approver)
    expect { in_savepoint { batch.update_columns(status: "approved") } }.to raise_error(ActiveRecord::StatementInvalid, /batches_approval_coherent/)
    expect { in_savepoint { batch.update_columns(status: "paid", approved_by_id: other.id, approved_at: Time.current) } }
      .to raise_error(ActiveRecord::StatementInvalid, /batches_paid_at_coherent/)
  end

  it "la bitácora no se edita ni se borra" do
    ev = AuditEvent.record!(actor: nil, action: "x", subject: create(:supplier))
    expect { ev.update!(action: "y") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { ev.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end
end
