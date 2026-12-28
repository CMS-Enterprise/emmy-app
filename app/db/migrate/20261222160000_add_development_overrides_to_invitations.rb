class AddDevelopmentOverridesToInvitations < ActiveRecord::Migration[8.0]
  def change
    add_column :cbv_flow_invitations, :development_overrides, :jsonb, default: {}, null: false
    add_column :activity_flow_invitations, :development_overrides, :jsonb, default: {}, null: false
  end
end
