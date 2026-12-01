# Paid subscriptions of the full version (13 C): an order waiting for a bank
# transfer, then the paid period it grants.
class CreateSubscriptions < ActiveRecord::Migration[8.1]
  def change
    create_table :subscriptions do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :period, null: false
      t.integer :months, null: false
      t.decimal :amount, precision: 12, scale: 2, null: false
      t.string :currency, null: false
      t.string :status, null: false, default: "pending_payment"
      t.string :reference, null: false
      t.string :payment_method, null: false, default: "bank_transfer"
      t.date :payment_due_on
      t.date :paid_on
      t.text :payment_note
      t.references :recorded_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.date :starts_on
      t.date :ends_on
      t.datetime :reminder_sent_at
      t.datetime :expired_at
      t.datetime :cancelled_at
      t.references :cancelled_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps

      t.index :reference, unique: true
      t.index %i[status ends_on]
      t.check_constraint "status IN ('pending_payment', 'active', 'expired', 'cancelled')",
                         name: "subscriptions_status_values"
      t.check_constraint "months > 0", name: "subscriptions_months_positive"
    end
  end
end
