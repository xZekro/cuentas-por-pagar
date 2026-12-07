module Api
  class PaymentBatchesController < ApplicationController
    def index = render(json: PaymentBatch.order(id: :desc).map { |b| BatchSerializer.call(b) })

    def show = render(json: BatchSerializer.call(PaymentBatch.find(params[:id]), with_invoices: true))

    def create
      batch = PaymentBatches::Create.call(actor: current_user, scheduled_for: params[:scheduled_for], invoice_ids: params[:invoice_ids])
      render json: BatchSerializer.call(batch, with_invoices: true), status: :created
    end

    def approve = render(json: BatchSerializer.call(PaymentBatches::Approve.call(batch_id: params[:id], actor: current_user), with_invoices: true))

    def mark_paid = render(json: BatchSerializer.call(PaymentBatches::MarkPaid.call(batch_id: params[:id], actor: current_user), with_invoices: true))

    def cancel = render(json: BatchSerializer.call(PaymentBatches::Cancel.call(batch_id: params[:id], actor: current_user), with_invoices: true))

    def export
      csv = PaymentBatches::Export.call(PaymentBatch.find(params[:id]))
      send_data csv, type: "text/csv; charset=utf-8", filename: "lote-#{params[:id]}.csv"
    end
  end
end
