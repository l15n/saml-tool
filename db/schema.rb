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

ActiveRecord::Schema[8.1].define(version: 2026_12_21_034030) do
  create_table "applications", force: :cascade do |t|
    t.string "slug", null: false
    t.string "name", null: false
    t.string "sp_entity_id", null: false
    t.string "acs_url", null: false
    t.string "default_relay_state"
    t.string "idp_entity_id", null: false
    t.string "name_id_format", default: "unspecified", null: false
    t.integer "validity_seconds", default: 300, null: false
    t.integer "skew_seconds", default: 60, null: false
    t.string "authn_context", default: "urn:oasis:names:tc:SAML:2.0:ac:classes:unspecified", null: false
    t.boolean "sign_assertion", default: true, null: false
    t.boolean "sign_response", default: true, null: false
    t.string "signature_algorithm", default: "rsa-sha256", null: false
    t.string "digest_algorithm", default: "sha256", null: false
    t.integer "signing_certificate_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["signing_certificate_id"], name: "index_applications_on_signing_certificate_id"
    t.index ["slug"], name: "index_applications_on_slug", unique: true
  end

  create_table "certificates", force: :cascade do |t|
    t.string "name", null: false
    t.text "certificate_pem", null: false
    t.text "private_key_pem"
    t.string "fingerprint", null: false
    t.datetime "not_before", null: false
    t.datetime "not_after", null: false
    t.boolean "generated", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["fingerprint"], name: "index_certificates_on_fingerprint", unique: true
  end

  create_table "published_certificates", force: :cascade do |t|
    t.integer "application_id", null: false
    t.integer "certificate_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["application_id", "certificate_id"], name: "idx_on_application_id_certificate_id_b34b35fae7", unique: true
    t.index ["application_id"], name: "index_published_certificates_on_application_id"
    t.index ["certificate_id"], name: "index_published_certificates_on_certificate_id"
  end

  create_table "users", force: :cascade do |t|
    t.integer "application_id", null: false
    t.string "label", null: false
    t.string "name_id", null: false
    t.string "name_id_format"
    t.json "attribute_list", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["application_id", "label"], name: "index_users_on_application_id_and_label", unique: true
    t.index ["application_id"], name: "index_users_on_application_id"
  end

  add_foreign_key "applications", "certificates", column: "signing_certificate_id"
  add_foreign_key "published_certificates", "applications"
  add_foreign_key "published_certificates", "certificates"
  add_foreign_key "users", "applications"
end
