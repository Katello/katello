class DeleteGenerateHostApplicabilityEvents < ActiveRecord::Migration[7.0]
  # The event type is gone and the event daemon fails on unregistered types. Hosts still queued are picked up by the
  # next dispatch.
  def up
    execute "DELETE FROM katello_events WHERE event_type = 'generate_host_applicability'"
  end

  def down
  end
end
