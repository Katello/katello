require 'katello_test_helper'

module Katello
  class ApplicableHostQueueTest < ActiveSupport::TestCase
    def setup
      Setting['applicability_batch_size'] = 50
    end

    def test_pop_nothing
      assert_empty ApplicableHostQueue.pop_hosts
    end

    def test_pop_hosts_in_queue_order
      ApplicableHostQueue.push_hosts([3])
      ApplicableHostQueue.push_hosts([1, 2])

      assert_equal [3, 1], ApplicableHostQueue.pop_hosts(2)
      assert_equal [2], HostQueueElement.pluck(:host_id)
    end

    def test_pop_batch_size_only
      Setting['applicability_batch_size'] = 3
      ApplicableHostQueue.push_hosts((0..4).to_a)

      assert_equal 3, ApplicableHostQueue.pop_hosts.size
      assert_equal 2, ApplicableHostQueue.queue_depth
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
      assert_equal [1], ApplicableHostQueue.pop_hosts(1)
    end

    def test_push_after_pop_requeues_host
      ApplicableHostQueue.push_hosts([1])
      ApplicableHostQueue.pop_hosts
      ApplicableHostQueue.push_hosts([1])

      assert_equal [1], HostQueueElement.pluck(:host_id)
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
