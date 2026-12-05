class CreateFollows < ActiveRecord::Migration[8.1]
  def change
    create_table :follows do |t|
      t.references :follower, null: false, index: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.references :followed, null: false, index: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.datetime :created_at, null: false

      t.index [ :follower_id, :followed_id ], unique: true
    end
  end
end
