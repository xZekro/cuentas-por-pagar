# Decisiones y límites

Cada decisión dice **qué se eligió, por qué y qué costo tiene**.

## Dinero y fechas
- Pesos chilenos como **enteros** (`bigint`). El CLP no usa decimales y así no hay redondeos con floats.
- Se exige `neto + IVA = total` (CHECK en la base). No se calcula el IVA por nuestra cuenta: se valida lo que informa el documento.
- Fechas de emisión y vencimiento son `date`, sin hora. "Hoy" es `Date.current` en `America/Santiago`, para que el balde "vencidas" cambie a medianoche de Chile y no de UTC.

## Qué es un duplicado
- **Exacto**: proveedor + `dte_type` + folio. Se incluye el tipo porque un folio 100 de factura y un folio 100 de nota de crédito son documentos distintos. Un índice único lo hace cumplir incluso con peticiones simultáneas.
- **Sospechoso**: mismo proveedor y mismo total con otro folio, emitido a ±7 días. Es una **heurística**: no bloquea el registro (podría ser un pedido legítimo repetido), bloquea el **pago** hasta que una persona decide. Se ignoran facturas anuladas.
- Una factura **anulada sigue ocupando su folio**: reutilizar un folio anulado confundiría la contabilidad. Costo: si se anuló por error, hay que registrar el caso aparte.
- Carrera conocida: dos facturas *sospechosas entre sí* ingresadas exactamente al mismo tiempo podrían no detectarse una a la otra. El exacto sí está protegido; el sospechoso es ayuda, no garantía.

## Lotes y permisos
- Crear, aprobar y pagar son pasos separados. **Dos personas**: el creador no aprueba. Está en el servicio (mensaje claro) y en la base (`batches_two_people`), por si alguien llama al modelo sin pasar por el servicio.
- Los servicios que mueven dinero toman `SELECT … FOR UPDATE` sobre el lote y sus facturas, y el lote lleva `lock_version`. Hay pruebas con hilos reales: dos lotes no pueden tomar la misma factura y dos "marcar pagado" simultáneos pagan una vez.
- Anular un lote lo deja disponible de nuevo; un lote **pagado no se anula**.
- Resolver un duplicado sospechoso exige comentario y rol de aprobación, y queda en la bitácora.

## Seguridad
- Sesiones con token (`has_secure_token`), cierre de sesión que lo invalida, login con límite de intentos y mensaje igual para correo o clave incorrectos.
- Errores siempre `{ "error": { "code", "message", "details" } }`, con mensajes en español para personas y códigos estables para programas.
- La bitácora no se puede editar ni borrar desde el modelo.
- Exportación CSV: los textos que empiezan con `= + - @` se neutralizan para evitar inyección de fórmulas al abrir en Excel.

## Lo que NO hace (a propósito)
- **No es un formato bancario real.** El CSV es genérico; cada banco exige el suyo.
- No hay pagos parciales, notas de crédito que descuenten, retenciones ni multi-moneda.
- No consulta al SII ni valida que el folio exista allá.
- No tiene datos bancarios de proveedores ni mueve dinero real.
- No hay interfaz web: es solo backend.
- Un único tenant: no separa empresas.
