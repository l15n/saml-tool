class CreateApplications < ActiveRecord::Migration[8.1]
  def change
    create_table :applications do |t|
      t.string :slug, null: false # stable key; the import key
      t.string :name, null: false
      t.string :sp_entity_id, null: false # audience
      t.string :acs_url, null: false
      t.string :default_relay_state
      t.string :idp_entity_id, null: false # stored, not derived from the host
      t.string :name_id_format, null: false, default: "unspecified"
      t.integer :validity_seconds, null: false, default: 300
      t.integer :skew_seconds, null: false, default: 60
      t.string :authn_context, null: false, default: "urn:oasis:names:tc:SAML:2.0:ac:classes:unspecified"
      t.boolean :sign_assertion, null: false, default: true
      t.boolean :sign_response, null: false, default: true
      t.string :signature_algorithm, null: false, default: "rsa-sha256"
      t.string :digest_algorithm, null: false, default: "sha256"
      t.references :signing_certificate, foreign_key: { to_table: :certificates }

      t.timestamps
    end
    add_index :applications, :slug, unique: true
  end
end
