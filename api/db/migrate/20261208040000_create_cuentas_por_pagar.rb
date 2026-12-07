class CreateCuentasPorPagar < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :email, null: false
      t.string :name, null: false
      t.string :password_digest, null: false
      t.string :role, null: false, default: "clerk"
      t.timestamps
    end
    add_index :users, :email, unique: true
    add_check_constraint :users, "role IN ('clerk','approver','admin')", name: "users_role_check"

    create_table :sessions do |t|
      t.references :user, null: false, foreign_key: true
      t.string :token, null: false
      t.string :ip_address
      t.string :user_agent
      t.timestamps
    end
    add_index :sessions, :token, unique: true

    create_table :suppliers do |t|
      t.string :rut, null: false
      t.string :legal_name, null: false
      t.timestamps
    end
    add_index :suppliers, :rut, unique: true

    create_table :payment_batches do |t|
      t.date :scheduled_for, null: false
      t.string :status, null: false, default: "draft"
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.references :approved_by, foreign_key: { to_table: :users }
      t.datetime :approved_at
      t.datetime :paid_at
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_check_constraint :payment_batches, "status IN ('draft','approved','paid','cancelled')", name: "batches_status_check"
    # Quien crea el lote no puede aprobarlo: lo exige la base, aunque la aplicación falle.
    add_check_constraint :payment_batches, "approved_by_id <> created_by_id", name: "batches_two_people"
    # Aprobado o pagado => tiene aprobador y fecha. Borrador => no los tiene. (Anulado puede conservarlos.)
    add_check_constraint :payment_batches,
      "status = 'cancelled' OR ((status IN ('approved','paid')) = (approved_by_id IS NOT NULL AND approved_at IS NOT NULL))",
      name: "batches_approval_coherent"
    add_check_constraint :payment_batches, "(status = 'paid') = (paid_at IS NOT NULL)", name: "batches_paid_at_coherent"

    create_table :payable_invoices do |t|
      t.references :supplier, null: false, foreign_key: true
      t.integer :dte_type, null: false
      t.bigint :folio, null: false
      t.date :issued_on, null: false
      t.date :due_on, null: false
      t.bigint :net_clp, null: false
      t.bigint :tax_clp, null: false
      t.bigint :total_clp, null: false
      t.string :status, null: false, default: "received"
      t.string :duplicate_review, null: false, default: "none"
      t.references :suspected_duplicate_of, foreign_key: { to_table: :payable_invoices }
      t.references :payment_batch, foreign_key: true
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    # Duplicado exacto: mismo proveedor, mismo tipo de documento y mismo folio.
    add_index :payable_invoices, %i[supplier_id dte_type folio], unique: true, name: "idx_invoices_exact_duplicate"
    add_index :payable_invoices, %i[status due_on]
    add_index :payable_invoices, %i[supplier_id total_clp]
    add_check_constraint :payable_invoices, "dte_type IN (33, 34)", name: "invoices_dte_type_check"
    add_check_constraint :payable_invoices, "total_clp = net_clp + tax_clp", name: "invoices_total_sum"
    add_check_constraint :payable_invoices, "total_clp > 0 AND net_clp >= 0 AND tax_clp >= 0", name: "invoices_amounts_positive"
    add_check_constraint :payable_invoices, "folio > 0", name: "invoices_folio_positive"
    add_check_constraint :payable_invoices, "due_on >= issued_on", name: "invoices_due_after_issue"
    add_check_constraint :payable_invoices, "status IN ('received','scheduled','paid','voided')", name: "invoices_status_check"
    add_check_constraint :payable_invoices, "duplicate_review IN ('none','suspected','cleared')", name: "invoices_review_check"
    # Programada o pagada <=> pertenece a un lote. Recibida o anulada <=> no pertenece a ninguno.
    add_check_constraint :payable_invoices,
      "(status IN ('scheduled','paid')) = (payment_batch_id IS NOT NULL)", name: "invoices_batch_coherent"
    # Una factura sospechosa de duplicada no puede estar programada ni pagada.
    add_check_constraint :payable_invoices,
      "duplicate_review <> 'suspected' OR status IN ('received','voided')", name: "invoices_suspected_blocked"

    create_table :audit_events do |t|
      t.references :actor, foreign_key: { to_table: :users }
      t.string :action, null: false
      t.string :subject_type, null: false
      t.bigint :subject_id, null: false
      t.jsonb :data, null: false, default: {}
      t.datetime :created_at, null: false
    end
    add_index :audit_events, %i[subject_type subject_id created_at]
  end
end
