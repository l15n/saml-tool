class CreateCertificates < ActiveRecord::Migration[8.1]
  def change
    create_table :certificates do |t|
      t.string :name, null: false
      t.text :certificate_pem, null: false
      t.text :private_key_pem # test keys only; nil for a public-only certificate
      t.string :fingerprint, null: false # SHA-256 of the DER, hex; the import key
      t.datetime :not_before, null: false
      t.datetime :not_after, null: false
      t.boolean :generated, null: false, default: false

      t.timestamps
    end
    add_index :certificates, :fingerprint, unique: true
  end
end
