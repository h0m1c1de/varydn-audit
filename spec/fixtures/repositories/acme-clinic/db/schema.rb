ActiveRecord::Schema[8.1].define(version: 2026_11_01_000000) do
  create_table "patients", id: :uuid do |t|
    t.string "full_name", null: false
    t.date "date_of_birth"
    t.string "ssn"
    t.text "diagnosis"
  end

  create_table "users", id: :uuid do |t|
    t.string "email", null: false
    t.string "encrypted_password", null: false
  end
end
