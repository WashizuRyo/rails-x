class AddEditedToPosts < ActiveRecord::Migration[8.1]
  def change
    add_column :posts, :edited, :boolean, default: false, null: false
  end
end
