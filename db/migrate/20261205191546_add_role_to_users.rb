class AddRoleToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :role, :string, default: "member", null: false

    first_user_id = execute("SELECT id FROM users ORDER BY id ASC LIMIT 1").first&.fetch("id")
    execute("UPDATE users SET role = 'admin' WHERE id = #{first_user_id.to_i}") if first_user_id
  end

  def down
    remove_column :users, :role
  end
end
