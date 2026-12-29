class CreateReposts < ActiveRecord::Migration[8.1]
  def change
    create_table :reposts do |t|
      t.references :post, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :created_at, null: false

      t.index [ :post_id, :user_id ], unique: true
    end
  end
end
