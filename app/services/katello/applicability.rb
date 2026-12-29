module Katello
  module Applicability
    # Queues hosts for applicability calculation and makes sure tasks drain them.
    # Not to be called in a transaction: tasks could start and stop before the hosts are committed, leaving them queued.
    def self.enqueue(host_ids)
      host_ids = Array(host_ids).compact
      return if host_ids.empty?

      ApplicableHostQueue.push_hosts(host_ids)
      Dispatcher.dispatch
    end
  end
end
