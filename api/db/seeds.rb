# Datos ficticios y deterministas. Contraseña de todos los usuarios de prueba: demo1234
pw = "demo1234"
mk = ->(email, name, role) {
  User.find_or_create_by!(email: email) { |u| u.name = name; u.role = role; u.password = pw }
}
mk.("ingreso@ejemplo.cl", "Rosa Campos (ingreso de facturas, ficticia)", "clerk")
mk.("aprobacion@ejemplo.cl", "Andrés Lagos (aprobación, ficticio)", "approver")
mk.("admin@ejemplo.cl", "Admin Demo (ficticio)", "admin")

# RUT con dígito verificador válido calculado por Rut.dv_for.
suppliers = [
  [ "76123450", "Insumos Del Valle Ltda. (ficticia)" ],
  [ "77234560", "Transportes Cordillera SpA (ficticia)" ],
  [ "78345670", "Imprenta Del Sur (ficticia)" ],
  [ "79456780", "Servicios Nube Chica SpA (ficticia)" ]
].map do |body, name|
  Supplier.find_or_create_by!(rut: "#{body}-#{Rut.dv_for(body)}") { |s| s.legal_name = name }
end

today = Date.current
# [proveedor, folio, emitida hace N días, vence en N días, neto]
rows = [
  [ 0, 1001, 60, -25, 250_000 ], [ 1, 2001, 45, -10, 480_000 ], [ 2, 3001, 40, -2, 90_000 ],
  [ 0, 1002, 20, 3, 130_000 ], [ 3, 4001, 15, 6, 310_000 ], [ 1, 2002, 12, 14, 75_000 ],
  [ 2, 3002, 8, 22, 220_000 ], [ 3, 4002, 5, 30, 1_000_000 ], [ 0, 1003, 3, 35, 56_000 ]
]
rows.each do |s, folio, issued_ago, due_in, net|
  tax = (net * 0.19).round
  PayableInvoice.find_or_create_by!(supplier: suppliers[s], dte_type: 33, folio: folio) do |i|
    i.issued_on = today - issued_ago
    i.due_on = today + due_in
    i.net_clp = net; i.tax_clp = tax; i.total_clp = net + tax
  end
end
puts "Seed listo: #{User.count} usuarios, #{Supplier.count} proveedores, #{PayableInvoice.count} facturas."
