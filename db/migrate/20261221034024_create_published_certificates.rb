class CreatePublishedCertificates < ActiveRecord::Migration[8.1]
  def change
    create_table :published_certificates do |t|
      t.references :application, null: false, foreign_key: true
      t.references :certificate, null: false, foreign_key: true

      t.timestamps
    end
    add_index :published_certificates, %i[application_id certificate_id], unique: true
  end
end
