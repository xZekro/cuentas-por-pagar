module Api
  class SuppliersController < ApplicationController
    def index = render(json: Supplier.order(:legal_name).map { |s| SupplierSerializer.call(s) })

    def create
      supplier = Supplier.new(params.expect(supplier: %i[rut legal_name]))
      supplier.save!
      AuditEvent.record!(actor: current_user, action: "supplier.created", subject: supplier, data: { rut: supplier.rut })
      render json: SupplierSerializer.call(supplier), status: :created
    rescue ActiveRecord::RecordNotUnique
      raise ApiError.conflict("duplicate_supplier", "Ya existe un proveedor con ese RUT.")
    end
  end
end
