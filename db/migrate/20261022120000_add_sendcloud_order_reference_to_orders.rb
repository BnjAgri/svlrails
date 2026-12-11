class AddSendcloudOrderReferenceToOrders < ActiveRecord::Migration[8.1]
  def change
    add_column :orders, :sendcloud_order_id, :bigint
    add_column :orders, :sendcloud_integration_id, :bigint
    add_index :orders, :sendcloud_order_id, unique: true
    add_check_constraint :orders,
      "(sendcloud_integration_id IS NULL OR sendcloud_integration_id > 0) AND (sendcloud_order_id IS NULL OR (sendcloud_order_id > 0 AND sendcloud_integration_id IS NOT NULL))",
      name: "orders_sendcloud_reference"
  end
end
