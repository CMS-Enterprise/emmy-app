class AddReplacedAtToActivityFlows < ActiveRecord::Migration[8.1]
  def change
    add_column :activity_flows, :replaced_at, :datetime
  end
end
