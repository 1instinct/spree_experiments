class CreateSpreeFunnels < ActiveRecord::Migration[6.1]
  def change
    create_table :spree_funnel_layers do |t|
      t.string :key, null: false
      t.string :name, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :spree_funnel_layers, :key, unique: true

    create_table :spree_funnel_items do |t|
      t.references :funnel_layer, null: false, index: true
      t.string :name, null: false
      t.string :status, null: false, default: 'draft'
      t.decimal :price, precision: 10, scale: 2
      t.string :url
      t.boolean :requires_payment, null: false, default: false
      t.jsonb :data, null: false, default: {}
      t.timestamps
    end

    create_table :spree_funnels do |t|
      t.string :key, null: false
      t.string :name, null: false
      t.string :status, null: false, default: 'draft'
      t.datetime :published_at
      t.timestamps
    end
    add_index :spree_funnels, :key, unique: true

    create_table :spree_funnel_steps do |t|
      t.references :funnel, null: false, index: true
      t.string :name, null: false
      t.string :role, null: false, default: 'other'
      t.integer :position, null: false, default: 0
      t.boolean :collects_email, null: false, default: false
      t.boolean :collects_phone, null: false, default: false
      t.text :consent_text
      t.timestamps
    end

    create_table :spree_funnel_step_items do |t|
      t.references :funnel_step, null: false, index: true
      t.references :funnel_item, null: false, index: true
      t.timestamps
    end
    add_index :spree_funnel_step_items, %i[funnel_step_id funnel_item_id], unique: true,
                                                                           name: 'index_spree_funnel_step_items_unique'
  end
end
