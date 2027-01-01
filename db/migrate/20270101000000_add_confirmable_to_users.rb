class AddConfirmableToUsers < ActiveRecord::Migration[8.1]
  def change
    change_table :users, bulk: true do |t|
      t.string :confirmation_token
      t.datetime :confirmed_at
      t.datetime :confirmation_sent_at
      t.string :unconfirmed_email
      t.index :confirmation_token, unique: true
    end

    # Without this, every user who signed up before confirmation existed would be locked out.
    reversible do |direction|
      direction.up { execute "UPDATE users SET confirmed_at = CURRENT_TIMESTAMP" }
    end
  end
end
