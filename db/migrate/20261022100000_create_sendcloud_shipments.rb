class CreateSendcloudShipments < ActiveRecord::Migration[8.1]
  def change
    create_table :sendcloud_shipments do |t|
      t.references :order, null: false, foreign_key: true, index: { unique: true }
      t.string :external_reference, null: false
      t.jsonb :request_payload, null: false
      t.string :status, null: false, default: "uncertain"
      t.string :shipment_id
      t.bigint :parcel_id
      t.timestamps
    end
    add_index :sendcloud_shipments, :external_reference, unique: true
    add_index :sendcloud_shipments, :shipment_id, unique: true
    add_check_constraint :sendcloud_shipments,
      "(status = 'uncertain' AND shipment_id IS NULL AND parcel_id IS NULL) OR (status = 'ready' AND shipment_id IS NOT NULL AND parcel_id IS NOT NULL AND parcel_id > 0)",
      name: "sendcloud_shipments_result"
  end
end
