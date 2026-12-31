class CreatePayrollAccountNotes < ActiveRecord::Migration[8.1]
  def change
    create_table :payroll_account_notes do |t|
      t.references :payroll_account, null: false, foreign_key: true
      t.string :employment_id
      t.text :notes

      t.timestamps
    end
  end
end
