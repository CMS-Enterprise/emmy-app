class AddRedactedAtToPayrollAccountNotes < ActiveRecord::Migration[8.1]
  def change
    add_column :payroll_account_notes, :redacted_at, :datetime
    add_index :payroll_account_notes, :redacted_at
  end
end
