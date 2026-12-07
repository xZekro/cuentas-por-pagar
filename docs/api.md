# API

Base: `/api`. Todas las rutas (salvo `POST /session`) piden `Authorization: Bearer <token>`.
Errores: `{ "error": { "code": "...", "message": "...", "details": {} } }`.

| Código HTTP | Cuándo |
|---|---|
| 401 `unauthorized` / `invalid_credentials` | Sin sesión válida / credenciales malas |
| 403 `forbidden` | Rol insuficiente o intentar aprobar tu propio lote |
| 404 `not_found` | No existe |
| 409 | `duplicate_invoice`, `duplicate_supplier`, `already_paid`, `invalid_transition`, `not_suspected`, `stale_record` |
| 422 | `validation_failed`, `param_missing`, otras validaciones de negocio |

## Sesión
- `POST /session` `{ email, password }` → `201 { token, user }`
- `DELETE /session` cierra la sesión. `GET /me` devuelve el usuario.

## Proveedores
- `GET /suppliers`
- `POST /suppliers` `{ supplier: { rut, legal_name } }`: valida el dígito verificador (módulo 11) y guarda el RUT normalizado (`12345678-5`).

## Facturas
- `GET /payable_invoices?bucket=overdue|next_7_days|later`: solo abiertas. Cada factura trae `overdue`, `due_on_weekend` y `payable` (falso si está sospechosa o ya en un lote).
- `POST /payable_invoices` `{ payable_invoice: { supplier_id, dte_type, folio, issued_on, due_on, net_clp, tax_clp, total_clp } }`
  - `201` registrada (puede venir `duplicate_review: "suspected"`).
  - `409 duplicate_invoice` con `details.existing_invoice_id`.
- `POST /payable_invoices/import` con `Content-Type: text/csv`, separador `;`, columnas `rut_proveedor;tipo_dte;folio;emision;vencimiento;neto;iva`. Todo o nada: si una línea falla, no se crea ninguna y `details.errors` trae `[{ line, message }]`.
- `POST /payable_invoices/:id/resolve_duplicate` `{ decision: "not_duplicate"|"void", comment }` (aprobación).

## Lotes
- `GET /payment_batches`, `GET /payment_batches/:id`
- `POST /payment_batches` `{ scheduled_for, invoice_ids: [] }`: rechaza con 422 si alguna factura no es pagable (`details.invoices[].reason`).
- `POST /payment_batches/:id/approve` (aprobación, distinta persona que el creador)
- `GET /payment_batches/:id/export`: CSV `rut_proveedor;razon_social;tipo_dte;folio;total_clp;fecha_pago;referencia` (solo aprobado o pagado)
- `POST /payment_batches/:id/mark_paid` → `409 already_paid` si ya estaba pagado.
- `POST /payment_batches/:id/cancel`

## Bitácora
- `GET /audit_events` (aprobación): quién hizo qué y cuándo, más reciente primero.
