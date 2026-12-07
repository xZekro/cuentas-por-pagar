module SupplierSerializer
  def self.call(s) = { id: s.id, rut: s.rut, legal_name: s.legal_name }
end
