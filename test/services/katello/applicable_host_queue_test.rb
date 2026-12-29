require 'katello_test_helper'

module Katello
  class ApplicableHostQueueTest < ActiveSupport::TestCase
    let(:claimant) { SecureRandom.uuid }
    let(:other_claimant) { SecureRandom.uuid }

    def setup
      Setting['applicability_batch_size'] = 50
    end

    def expire_claims
      HostQueueElement.update_all(claimed_at: Applicability::DrainPolicy::CLAIM_EXPIRY.ago - 1.second)
    end

    def test_pop_nothing
      assert_empty ApplicableHostQueue.pop_hosts(claimant)
    end

    def test_pop_hosts_in_queue_order
      ApplicableHostQueue.push_hosts([3])
      ApplicableHostQueue.push_hosts([1, 2])

      assert_equal [3, 1], ApplicableHostQueue.pop_hosts(claimant, 2)
      assert_equal [2], ApplicableHostQueue.pop_hosts(claimant)
    end

    def test_pop_batch_size_only
      Setting['applicability_batch_size'] = 3
      ApplicableHostQueue.push_hosts((0..4).to_a)

      assert_equal 3, ApplicableHostQueue.pop_hosts(claimant).size
      assert_equal 2, ApplicableHostQueue.queue_depth
    end

    def test_pop_claims_hosts_rather_than_removing_them
      ApplicableHostQueue.push_hosts([1, 2])

      ApplicableHostQueue.pop_hosts(claimant)

      assert_equal [claimant, claimant], HostQueueElement.order(:host_id).pluck(:claimed_by)
      assert_empty ApplicableHostQueue.pop_hosts(other_claimant)
      assert_equal 0, ApplicableHostQueue.queue_depth
    end

    def test_pop_takes_hosts_whose_claim_expired
      ApplicableHostQueue.push_hosts([1])
      ApplicableHostQueue.pop_hosts(claimant)
      expire_claims

      assert_equal 1, ApplicableHostQueue.queue_depth
      assert_equal [1], ApplicableHostQueue.pop_hosts(other_claimant)
    end

    def test_push_duplicate_hosts_keeps_one_row_per_host
      ApplicableHostQueue.push_hosts([1, 2, 2])
      ApplicableHostQueue.push_hosts([2, 3])

      assert_equal [1, 2, 3], HostQueueElement.pluck(:host_id).sort
    end

    def test_push_ignores_nil_host_ids
      ApplicableHostQueue.push_hosts([nil, 2, 1, nil])
      ApplicableHostQueue.push_hosts([nil])

      assert_equal [1, 2], HostQueueElement.pluck(:host_id).sort
    end

    def test_push_already_queued_host_keeps_original_position
      ApplicableHostQueue.push_hosts([1])
      original = HostQueueElement.find_by(host_id: 1)
      ApplicableHostQueue.push_hosts([2, 1])

      assert_equal original.id, HostQueueElement.find_by(host_id: 1).id
      refute HostQueueElement.find_by(host_id: 1).requeued
      assert_equal [1], ApplicableHostQueue.pop_hosts(claimant, 1)
    end

    def test_finish_removes_hosts
      ApplicableHostQueue.push_hosts([1, 2])
      ApplicableHostQueue.pop_hosts(claimant)

      ApplicableHostQueue.finish_hosts(claimant, [1])

      assert_equal [2], HostQueueElement.pluck(:host_id)
    end

    def test_finish_keeps_hosts_queued_again_while_claimed_until_released
      ApplicableHostQueue.push_hosts([1])
      ApplicableHostQueue.pop_hosts(claimant)
      ApplicableHostQueue.push_hosts([1])

      ApplicableHostQueue.finish_hosts(claimant, [1])

      assert_equal [claimant], HostQueueElement.pluck(:claimed_by)
      ApplicableHostQueue.release_hosts(claimant)
      assert_equal [1], ApplicableHostQueue.pop_hosts(other_claimant)
      refute HostQueueElement.find_by(host_id: 1).requeued
    end

    def test_finish_leaves_hosts_claimed_by_another
      ApplicableHostQueue.push_hosts([1])
      ApplicableHostQueue.pop_hosts(claimant)
      expire_claims
      ApplicableHostQueue.pop_hosts(other_claimant)

      ApplicableHostQueue.finish_hosts(claimant, [1])

      assert_equal [other_claimant], HostQueueElement.pluck(:claimed_by)
    end

    def test_release_returns_claimed_hosts_to_their_place
      ApplicableHostQueue.push_hosts([1, 2])
      ApplicableHostQueue.pop_hosts(claimant, 1)
      ApplicableHostQueue.pop_hosts(other_claimant, 1)

      ApplicableHostQueue.release_hosts(claimant)

      assert_equal 1, ApplicableHostQueue.queue_depth
      assert_equal [1], ApplicableHostQueue.pop_hosts(claimant)
    end

    def test_pops_are_never_served_from_the_query_cache
      ApplicableHostQueue.push_hosts([1, 2])

      HostQueueElement.cache do
        assert_equal 2, ApplicableHostQueue.queue_depth
        assert_equal [1], ApplicableHostQueue.pop_hosts(claimant, 1)
        assert_equal [2], ApplicableHostQueue.pop_hosts(claimant, 1)
        assert_equal 0, ApplicableHostQueue.queue_depth
        ApplicableHostQueue.release_hosts(claimant)
        ApplicableHostQueue.push_hosts([3])
        assert_equal 3, ApplicableHostQueue.queue_depth
      end
    end

    def test_queue_depth
      3.times { |i| ApplicableHostQueue.push_hosts([i]) }

      assert_equal 3, ApplicableHostQueue.queue_depth
    end

    def test_queue_depth_with_limit
      ApplicableHostQueue.push_hosts([1, 2, 3])

      assert_equal 2, ApplicableHostQueue.queue_depth(2)
    end
  end
end
