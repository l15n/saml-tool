class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.references :application, null: false, foreign_key: true
      t.string :label, null: false # unique per application; the import key
      t.string :name_id, null: false
      t.string :name_id_format # overrides the application's when set
      t.json :attribute_list, null: false, default: []

      t.timestamps
    end
    add_index :users, %i[application_id label], unique: true
  end
end
