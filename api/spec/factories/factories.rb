FactoryBot.define do
  factory :user do
    sequence(:email) { |n| "usuario#{n}@ejemplo.cl" }
    name { "Usuario Ficticio" }
    password { "demo1234" }
    role { "clerk" }
    trait(:approver) { role { "approver" } }
    trait(:admin) { role { "admin" } }
  end

  factory :supplier do
    sequence(:rut) { |n| body = (76_000_000 + n).to_s; "#{body}-#{Rut.dv_for(body)}" }
    legal_name { "Insumos Del Valle Ltda. (ficticia)" }
  end

  factory :payable_invoice do
    supplier
    dte_type { 33 }
    sequence(:folio) { |n| 1000 + n }
    issued_on { Date.current - 5 }
    due_on { Date.current + 25 }
    net_clp { 100_000 }
    tax_clp { 19_000 }
    total_clp { 119_000 }
  end

  factory :payment_batch do
    association :created_by, factory: :user
    scheduled_for { Date.current + 1 }
  end
end
