# Cuentas por pagar

API en Rails para registrar facturas de proveedores chilenos, evitar pagos duplicados y armar lotes de pago que **aprueba una persona distinta de quien los creó**.

> Proyecto de portafolio con **datos ficticios**. No se conecta a ningún banco ni al SII.

## Qué resuelve

- **Duplicado exacto** (mismo proveedor + tipo de documento + folio): se rechaza con `409 duplicate_invoice`. Lo garantiza un índice único en la base, no solo el código.
- **Posible duplicado** (mismo proveedor, mismo total, emitida dentro de ±7 días, otro folio): se acepta, queda marcada `suspected` y **no se puede pagar** hasta que una persona de aprobación decida (con comentario obligatorio).
- **Lotes de pago**: `borrador → aprobado → pagado`, o `anulado` (libera las facturas). Quien crea el lote no puede aprobarlo; esto se exige en el servicio y también con un `CHECK` en la base.
- **Pagar dos veces es imposible**: marcar pagado un lote ya pagado responde `409 already_paid` y no repite nada.
- **Vencimientos**: vencidas / próximos 7 días / después, calculadas en hora de Santiago, solo con facturas abiertas.
- **Exportación CSV** de un lote aprobado (formato genérico, con protección contra inyección de fórmulas) e **importación CSV** todo-o-nada con el detalle de cada línea con error.
- **Bitácora** append-only de cada acción.

## Probarlo

```bash
cd api
bundle install
bin/rails db:create db:migrate db:seed   # necesita PostgreSQL
bin/rails server
```

Usuarios de prueba (clave `demo1234`): `ingreso@ejemplo.cl` (registra), `aprobacion@ejemplo.cl` (aprueba), `admin@ejemplo.cl`.

```bash
bundle exec rspec        # 62 ejemplos, incluida concurrencia con hilos reales
bin/rubocop && bin/brakeman && bin/bundler-audit
```

## Más detalle

- [docs/api.md](docs/api.md): endpoints, errores y ejemplos.
- [docs/decisiones.md](docs/decisiones.md): por qué está hecho así y qué **no** hace.

## Stack

Rails 8.1 (modo API), PostgreSQL 16, RSpec + FactoryBot. Dinero en pesos enteros (sin decimales), fechas como `date`, zona horaria Santiago.
