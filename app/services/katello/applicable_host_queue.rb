module Katello
  class ApplicableHostQueue
    def self.batch_size
      Setting["applicability_batch_size"]
    end

    def self.queue_depth(limit = nil)
      claimable.limit(limit).count
    end

    # Queued hosts keep their position. Sorted so concurrent pushes wait on shared hosts in the same order rather than
    # deadlocking.
    def self.push_hosts(ids)
      host_ids = ids.compact.uniq.sort
      return if host_ids.empty?

      HostQueueElement.upsert_all(host_ids.map { |host_id| { host_id: host_id } }, unique_by: :host_id,
                                  on_duplicate: Arel.sql("requeued = katello_host_queue_elements.claimed_by IS NOT NULL"))
    end

    # Hosts locked by another pop are skipped, so concurrent pops take different hosts without waiting on each other.
    def self.pop_hosts(claimant, amount = self.batch_size)
      HostQueueElement.transaction do
        claimed = claimable.order(:id).limit(amount).lock("FOR UPDATE SKIP LOCKED").pluck(:id, :host_id)
        next [] if claimed.empty?

        HostQueueElement.where(id: claimed.map(&:first)).update_all(claimed_by: claimant, claimed_at: Time.zone.now, requeued: false)
        claimed.map(&:last)
      end
    end

    # Removes the given claimed hosts, except those queued again since they were claimed, which stay claimed until
    # they're released
    def self.finish_hosts(claimant, host_ids)
      return if host_ids.empty?

      in_push_lock_order(HostQueueElement.where(claimed_by: claimant, host_id: host_ids, requeued: false)).delete_all
    end

    def self.release_hosts(claimant)
      in_push_lock_order(HostQueueElement.where(claimed_by: claimant)).update_all(claimed_by: nil, claimed_at: nil, requeued: false)
    end

    # Locks the rows in host_id order, as push_hosts does, so a concurrent push waits instead of deadlocking
    def self.in_push_lock_order(elements)
      HostQueueElement.where(id: elements.order(:host_id).lock.select(:id))
    end

    def self.claimable
      HostQueueElement.where(claimed_by: nil)
        .or(HostQueueElement.where(claimed_at: ...Applicability::DrainPolicy::CLAIM_EXPIRY.ago))
    end

    private_class_method :claimable, :in_push_lock_order
  end
end
