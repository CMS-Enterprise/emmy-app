class AddTestPersonaToActivityFlowInvitations < ActiveRecord::Migration[8.1]
  def change
    add_column :activity_flow_invitations, :test_persona, :string
    add_column :activity_flow_invitations, :test_persona_mode, :string
  end
end
