require 'katello_test_helper'

module Katello
  class ApplicabilityTest < ActiveSupport::TestCase
    def test_enqueue_queues_hosts_and_dispatches
      host = hosts(:one)
      Applicability::Dispatcher.expects(:dispatch)

      Applicability.enqueue(host.id)

      assert_equal [host.id], HostQueueElement.pluck(:host_id)
    end

    def test_enqueue_does_nothing_without_hosts
      Applicability::Dispatcher.expects(:dispatch).never

      Applicability.enqueue(nil)
      Applicability.enqueue([])

      assert_empty HostQueueElement.all
    end
  end
end
