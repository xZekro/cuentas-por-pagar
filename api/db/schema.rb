# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_08_040000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "audit_events", force: :cascade do |t|
    t.bigint "actor_id"
    t.string "action", null: false
    t.string "subject_type", null: false
    t.bigint "subject_id", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["actor_id"], name: "index_audit_events_on_actor_id"
    t.index ["subject_type", "subject_id", "created_at"], name: "idx_on_subject_type_subject_id_created_at_314bc2a748"
  end

  create_table "payable_invoices", force: :cascade do |t|
    t.bigint "supplier_id", null: false
    t.integer "dte_type", null: false
    t.bigint "folio", null: false
    t.date "issued_on", null: false
    t.date "due_on", null: false
    t.bigint "net_clp", null: false
    t.bigint "tax_clp", null: false
    t.bigint "total_clp", null: false
    t.string "status", default: "received", null: false
    t.string "duplicate_review", default: "none", null: false
    t.bigint "suspected_duplicate_of_id"
    t.bigint "payment_batch_id"
    t.integer "lock_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["payment_batch_id"], name: "index_payable_invoices_on_payment_batch_id"
    t.index ["status", "due_on"], name: "index_payable_invoices_on_status_and_due_on"
    t.index ["supplier_id", "dte_type", "folio"], name: "idx_invoices_exact_duplicate", unique: true
    t.index ["supplier_id", "total_clp"], name: "index_payable_invoices_on_supplier_id_and_total_clp"
    t.index ["supplier_id"], name: "index_payable_invoices_on_supplier_id"
    t.index ["suspected_duplicate_of_id"], name: "index_payable_invoices_on_suspected_duplicate_of_id"
    t.check_constraint "(status::text = ANY (ARRAY['scheduled'::character varying, 'paid'::character varying]::text[])) = (payment_batch_id IS NOT NULL)", name: "invoices_batch_coherent"
    t.check_constraint "dte_type = ANY (ARRAY[33, 34])", name: "invoices_dte_type_check"
    t.check_constraint "due_on >= issued_on", name: "invoices_due_after_issue"
    t.check_constraint "duplicate_review::text <> 'suspected'::text OR (status::text = ANY (ARRAY['received'::character varying, 'voided'::character varying]::text[]))", name: "invoices_suspected_blocked"
    t.check_constraint "duplicate_review::text = ANY (ARRAY['none'::character varying, 'suspected'::character varying, 'cleared'::character varying]::text[])", name: "invoices_review_check"
    t.check_constraint "folio > 0", name: "invoices_folio_positive"
    t.check_constraint "status::text = ANY (ARRAY['received'::character varying, 'scheduled'::character varying, 'paid'::character varying, 'voided'::character varying]::text[])", name: "invoices_status_check"
    t.check_constraint "total_clp = (net_clp + tax_clp)", name: "invoices_total_sum"
    t.check_constraint "total_clp > 0 AND net_clp >= 0 AND tax_clp >= 0", name: "invoices_amounts_positive"
  end

  create_table "payment_batches", force: :cascade do |t|
    t.date "scheduled_for", null: false
    t.string "status", default: "draft", null: false
    t.bigint "created_by_id", null: false
    t.bigint "approved_by_id"
    t.datetime "approved_at"
    t.datetime "paid_at"
    t.integer "lock_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["approved_by_id"], name: "index_payment_batches_on_approved_by_id"
    t.index ["created_by_id"], name: "index_payment_batches_on_created_by_id"
    t.check_constraint "(status::text = 'paid'::text) = (paid_at IS NOT NULL)", name: "batches_paid_at_coherent"
    t.check_constraint "approved_by_id <> created_by_id", name: "batches_two_people"
    t.check_constraint "status::text = 'cancelled'::text OR (status::text = ANY (ARRAY['approved'::character varying, 'paid'::character varying]::text[])) = (approved_by_id IS NOT NULL AND approved_at IS NOT NULL)", name: "batches_approval_coherent"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying, 'approved'::character varying, 'paid'::character varying, 'cancelled'::character varying]::text[])", name: "batches_status_check"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "token", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token"], name: "index_sessions_on_token", unique: true
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "suppliers", force: :cascade do |t|
    t.string "rut", null: false
    t.string "legal_name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["rut"], name: "index_suppliers_on_rut", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.string "email", null: false
    t.string "name", null: false
    t.string "password_digest", null: false
    t.string "role", default: "clerk", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email", unique: true
    t.check_constraint "role::text = ANY (ARRAY['clerk'::character varying, 'approver'::character varying, 'admin'::character varying]::text[])", name: "users_role_check"
  end

  add_foreign_key "audit_events", "users", column: "actor_id"
  add_foreign_key "payable_invoices", "payable_invoices", column: "suspected_duplicate_of_id"
  add_foreign_key "payable_invoices", "payment_batches"
  add_foreign_key "payable_invoices", "suppliers"
  add_foreign_key "payment_batches", "users", column: "approved_by_id"
  add_foreign_key "payment_batches", "users", column: "created_by_id"
  add_foreign_key "sessions", "users"
end
