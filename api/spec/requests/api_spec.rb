require "rails_helper"

RSpec.describe "API", type: :request do
  let!(:supplier) { create(:supplier, rut: "76123450-1", legal_name: "Insumos Del Valle Ltda. (ficticia)") }
  let(:body) { { payable_invoice: { supplier_id: supplier.id, dte_type: 33, folio: 8841, issued_on: Date.current - 3, due_on: Date.current + 27, net_clp: 100_000, tax_clp: 19_000, total_clp: 119_000 } } }

  describe "autenticación" do
    it "exige token" do
      get "/api/payable_invoices"
      expect(response).to have_http_status(:unauthorized)
      expect(json["error"]["code"]).to eq("unauthorized")
    end

    it "inicia sesión, entrega token y cierra sesión" do
      create(:user, email: "ana@ejemplo.cl", password: "demo1234")
      post "/api/session", params: { email: "ANA@ejemplo.cl", password: "demo1234" }
      expect(response).to have_http_status(:created)
      token = json["token"]
      get "/api/me", headers: { "Authorization" => "Bearer #{token}" }
      expect(json["email"]).to eq("ana@ejemplo.cl")
      expect(json).not_to have_key("password_digest")
      delete "/api/session", headers: { "Authorization" => "Bearer #{token}" }
      get "/api/me", headers: { "Authorization" => "Bearer #{token}" }
      expect(response).to have_http_status(:unauthorized)
    end

    it "rechaza credenciales malas sin revelar cuál falló" do
      create(:user, email: "ana@ejemplo.cl")
      post "/api/session", params: { email: "ana@ejemplo.cl", password: "mala" }
      expect(response).to have_http_status(:unauthorized)
      expect(json["error"]["code"]).to eq("invalid_credentials")
    end
  end

  describe "facturas" do
    it "crea y luego responde 409 duplicate_invoice con mensaje en español" do
      post "/api/payable_invoices", params: body, headers: auth_headers(clerk), as: :json
      expect(response).to have_http_status(:created)
      expect(json["duplicate_review"]).to eq("none")

      post "/api/payable_invoices", params: body, headers: auth_headers(clerk), as: :json
      expect(response).to have_http_status(:conflict)
      expect(json["error"]).to include("code" => "duplicate_invoice")
      expect(json["error"]["message"]).to eq("Ya existe la factura folio 8841 de Insumos Del Valle Ltda. (ficticia). No se registró de nuevo.")
      expect(json["error"]["details"]["existing_invoice_id"]).to be_present
    end

    it "una parecida se acepta con 201 pero queda sospechosa y bloquea el lote" do
      post "/api/payable_invoices", params: body, headers: auth_headers(clerk), as: :json
      body[:payable_invoice][:folio] = 8842
      post "/api/payable_invoices", params: body, headers: auth_headers(clerk), as: :json
      expect(response).to have_http_status(:created)
      expect(json["duplicate_review"]).to eq("suspected")
      expect(json["payable"]).to be(false)

      post "/api/payment_batches", params: { scheduled_for: (Date.current + 1).to_s, invoice_ids: [ json["id"] ] }, headers: auth_headers(clerk), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]["details"]["invoices"].first["reason"]).to eq("suspected_duplicate")
    end

    it "valida montos (422) y proveedor inexistente (404)" do
      body[:payable_invoice][:total_clp] = 1
      post "/api/payable_invoices", params: body, headers: auth_headers(clerk), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      body[:payable_invoice][:supplier_id] = 0
      post "/api/payable_invoices", params: body, headers: auth_headers(clerk), as: :json
      expect(response).to have_http_status(:not_found)
    end

    it "lista por vencimiento, con aviso de fin de semana" do
      saturday = Date.current.next_occurring(:saturday)
      create(:payable_invoice, supplier: supplier, due_on: saturday, issued_on: saturday - 10)
      create(:payable_invoice, supplier: supplier, due_on: Date.current - 3, issued_on: Date.current - 20)
      get "/api/payable_invoices?bucket=overdue", headers: auth_headers(clerk)
      expect(json.size).to eq(1)
      expect(json.first["overdue"]).to be(true)
      get "/api/payable_invoices", headers: auth_headers(clerk)
      expect(json.find { |i| i["due_on"] == saturday.to_s }["due_on_weekend"]).to be(true)
      get "/api/payable_invoices?bucket=otro", headers: auth_headers(clerk)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "importa CSV (todo o nada) y detalla las líneas con error" do
      csv = "rut_proveedor;tipo_dte;folio;emision;vencimiento;neto;iva\n76123450-1;33;1;#{Date.current};#{Date.current + 30};1000;190\n"
      post "/api/payable_invoices/import", params: csv, headers: auth_headers(clerk).merge("Content-Type" => "text/csv")
      expect(response).to have_http_status(:created)
      expect(json["created"]).to eq(1)

      bad = csv + "76123450-1;33;1;#{Date.current};#{Date.current + 30};1000;190\n"
      post "/api/payable_invoices/import", params: bad, headers: auth_headers(clerk).merge("Content-Type" => "text/csv")
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]["details"]["errors"].map { |e| e["line"] }).to eq([ 2, 3 ])
      expect(PayableInvoice.count).to eq(1)
    end

    it "resolver duplicado: 403 para quien solo registra, 200 para aprobación" do
      a = create(:payable_invoice, supplier: supplier, folio: 1)
      s = create(:payable_invoice, supplier: supplier, folio: 2, duplicate_review: "suspected", suspected_duplicate_of: a)
      post "/api/payable_invoices/#{s.id}/resolve_duplicate", params: { decision: "not_duplicate", comment: "Es otro pedido" }, headers: auth_headers(clerk), as: :json
      expect(response).to have_http_status(:forbidden)
      post "/api/payable_invoices/#{s.id}/resolve_duplicate", params: { decision: "not_duplicate", comment: "Es otro pedido" }, headers: auth_headers(approver), as: :json
      expect(response).to have_http_status(:ok)
      expect(json["duplicate_review"]).to eq("cleared")
    end
  end

  describe "lotes: flujo completo" do
    it "crea → otra persona aprueba → exporta → marca pagado → no paga dos veces" do
      inv = create(:payable_invoice, supplier: supplier, due_on: Date.current - 2, issued_on: Date.current - 30)

      post "/api/payment_batches", params: { scheduled_for: Date.current.to_s, invoice_ids: [ inv.id ] }, headers: auth_headers(clerk), as: :json
      expect(response).to have_http_status(:created)
      id = json["id"]
      expect(json["total_clp"]).to eq(119_000)

      get "/api/payment_batches/#{id}/export", headers: auth_headers(approver)
      expect(response).to have_http_status(:conflict) # aún borrador

      post "/api/payment_batches/#{id}/approve", headers: auth_headers(clerk)
      expect(response).to have_http_status(:forbidden)

      creator_approver = clerk.update!(role: "approver")
      post "/api/payment_batches/#{id}/approve", headers: auth_headers(clerk)
      expect(response).to have_http_status(:forbidden) # es quien lo creó
      expect(json["error"]["message"]).to include("otra persona")
      expect(creator_approver).to be(true)

      post "/api/payment_batches/#{id}/approve", headers: auth_headers(approver)
      expect(response).to have_http_status(:ok)
      expect(json["status"]).to eq("approved")

      get "/api/payment_batches/#{id}/export", headers: auth_headers(approver)
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      expect(response.body.lines.first.strip).to eq(PaymentBatches::Export::HEADERS.join(";"))

      post "/api/payment_batches/#{id}/mark_paid", headers: auth_headers(approver)
      expect(response).to have_http_status(:ok)
      post "/api/payment_batches/#{id}/mark_paid", headers: auth_headers(approver)
      expect(response).to have_http_status(:conflict)
      expect(json["error"]["code"]).to eq("already_paid")

      get "/api/payable_invoices?bucket=overdue", headers: auth_headers(approver)
      expect(json).to be_empty # la pagada sale de "vencidas"
    end

    it "anular libera las facturas" do
      inv = create(:payable_invoice, supplier: supplier)
      post "/api/payment_batches", params: { scheduled_for: Date.current.to_s, invoice_ids: [ inv.id ] }, headers: auth_headers(clerk), as: :json
      post "/api/payment_batches/#{json['id']}/cancel", headers: auth_headers(clerk)
      expect(response).to have_http_status(:ok)
      expect(inv.reload.status).to eq("received")
    end
  end

  describe "bitácora" do
    it "solo la ve personal de aprobación" do
      create(:payable_invoice, supplier: supplier)
      PayableInvoices::Register.call(actor: clerk, supplier: supplier, attributes: { dte_type: 33, folio: 99, issued_on: Date.current, due_on: Date.current + 5, net_clp: 10, tax_clp: 2, total_clp: 12 })
      get "/api/audit_events", headers: auth_headers(clerk)
      expect(response).to have_http_status(:forbidden)
      get "/api/audit_events", headers: auth_headers(approver)
      expect(json.map { |e| e["action"] }).to include("invoice.registered")
    end
  end

  describe "proveedores" do
    it "valida el RUT y no repite" do
      post "/api/suppliers", params: { supplier: { rut: "12.345.678-4", legal_name: "Mala (ficticia)" } }, headers: auth_headers(clerk), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      post "/api/suppliers", params: { supplier: { rut: "12.345.678-5", legal_name: "Buena (ficticia)" } }, headers: auth_headers(clerk), as: :json
      expect(response).to have_http_status(:created)
      expect(json["rut"]).to eq("12345678-5")
      post "/api/suppliers", params: { supplier: { rut: "12345678-5", legal_name: "Otra (ficticia)" } }, headers: auth_headers(clerk), as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
