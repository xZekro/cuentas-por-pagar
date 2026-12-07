require "rails_helper"

# Estas pruebas usan hilos reales y conexiones reales: no pueden correr dentro de la transacción de la prueba.
RSpec.describe "Concurrencia", type: :model do
  self.use_transactional_tests = false

  after do
    [ AuditEvent, PayableInvoice, PaymentBatch, Supplier, Session, User ].each(&:delete_all)
  end

  def in_threads(count)
    gate = Queue.new
    threads = Array.new(count) do |i|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          gate.pop
          yield i
        rescue ApiError => e
          e
        end
      end
    end
    count.times { gate << :go }
    threads.map(&:value)
  end

  it "dos lotes simultáneos no pueden tomar la misma factura" do
    inv = create(:payable_invoice)
    users = Array.new(2) { create(:user) }
    results = in_threads(2) { |i| PaymentBatches::Create.call(actor: users[i], scheduled_for: Date.current.to_s, invoice_ids: [ inv.id ]) }
    expect(results.count { |r| r.is_a?(PaymentBatch) }).to eq(1)
    expect(results.count { |r| r.is_a?(ApiError) }).to eq(1)
    expect(PaymentBatch.count).to eq(1)
  end

  it "marcar pagado dos veces a la vez paga una sola vez" do
    inv = create(:payable_invoice)
    batch = PaymentBatches::Create.call(actor: clerk, scheduled_for: Date.current.to_s, invoice_ids: [ inv.id ])
    PaymentBatches::Approve.call(batch_id: batch.id, actor: approver)
    results = in_threads(2) { PaymentBatches::MarkPaid.call(batch_id: batch.id, actor: approver) }
    expect(results.count { |r| r.is_a?(PaymentBatch) }).to eq(1)
    expect(results.count { |r| r.is_a?(ApiError) && r.status == :conflict }).to eq(1)
    expect(AuditEvent.where(action: "batch.paid").count).to eq(1)
  end

  it "dos registros simultáneos del mismo folio: uno entra, el otro recibe 409" do
    supplier = create(:supplier)
    attrs = { dte_type: 33, folio: 555, issued_on: Date.current, due_on: Date.current + 10, net_clp: 1000, tax_clp: 190, total_clp: 1190 }
    results = in_threads(2) { PayableInvoices::Register.call(actor: clerk, supplier: supplier, attributes: attrs) }
    expect(results.count { |r| r.is_a?(PayableInvoice) }).to eq(1)
    expect(results.count { |r| r.is_a?(ApiError) && r.code == "duplicate_invoice" }).to eq(1)
    expect(PayableInvoice.count).to eq(1)
  end
end
