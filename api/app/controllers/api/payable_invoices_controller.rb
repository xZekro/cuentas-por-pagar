module Api
  class PayableInvoicesController < ApplicationController
    def index
      scope = params[:bucket].present? ? PayableInvoices::DueBuckets.scope(params[:bucket]) : PayableInvoice.all
      scope = scope.where(duplicate_review: params[:duplicate_review]) if params[:duplicate_review].present?
      render json: scope.includes(:supplier).order(:due_on, :id).map { |i| InvoiceSerializer.call(i) }
    end

    def create
      attrs = params.expect(payable_invoice: %i[supplier_id dte_type folio issued_on due_on net_clp tax_clp total_clp]).to_h.symbolize_keys
      supplier = Supplier.find(attrs.delete(:supplier_id))
      invoice = PayableInvoices::Register.call(actor: current_user, supplier: supplier, attributes: attrs)
      render json: InvoiceSerializer.call(invoice), status: :created
    end

    def import
      text = params[:file].respond_to?(:read) ? params[:file].read : request.raw_post
      invoices = PayableInvoices::ImportCsv.call(text: text.to_s.dup.force_encoding("UTF-8"), actor: current_user)
      render json: { created: invoices.size, invoices: invoices.map { |i| InvoiceSerializer.call(i) } }, status: :created
    end

    def resolve_duplicate
      invoice = PayableInvoices::ResolveDuplicate.call(invoice_id: params[:id], decision: params[:decision].to_s,
                                                       comment: params[:comment], actor: current_user)
      render json: InvoiceSerializer.call(invoice)
    end
  end
end
