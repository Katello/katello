module Katello
  class ApplicableHostQueue
    def self.batch_size
      Setting["applicability_batch_size"]
    end

    def self.queue_depth(limit = nil)
      HostQueueElement.limit(limit).count
    end

    # Queued hosts keep their position. Sorted so concurrent pushes wait on shared hosts in the same order rather than
    # deadlocking.
    def self.push_hosts(ids)
      HostQueueElement.import ids.compact.uniq.sort.map { |host_id| { host_id: host_id } }, validate: false,
        on_duplicate_key_ignore: true
    end

    # Hosts locked by another pop are skipped, so concurrent pops take different hosts without waiting on each other.
    def self.pop_hosts(amount = self.batch_size)
      HostQueueElement.transaction do
        elements = HostQueueElement.order(:id).limit(amount).lock("FOR UPDATE SKIP LOCKED").to_a
        HostQueueElement.where(id: elements.map(&:id)).delete_all if elements.any?
        elements.map(&:host_id)
      end
    end
  end
end
