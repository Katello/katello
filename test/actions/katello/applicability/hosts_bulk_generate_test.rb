require 'katello_test_helper'

module ::Actions::Katello::Applicability::Hosts
  class BulkGenerateTest < ActiveSupport::TestCase
    include Dynflow::Testing

    let(:action_class) { ::Actions::Katello::Applicability::Hosts::BulkGenerate }

    def setup
      Setting['applicability_batch_size'] = 2
    end

    def run_bulk_generate(input = {})
      action = create_action(action_class)
      action.input.update(input)
      run_action action
    end

    def stub_facets(facets)
      facets.each { |host_id, facet| ::Katello::Host::ContentFacet.stubs(:find_by_host_id).with(host_id).returns(facet) }
    end

    def facet(error = nil)
      facet = mock('facet')
      expectation = facet.expects(:calculate_and_import_applicability)
      expectation.raises(error) if error
      facet
    end

    it 'drains the queue in batches' do
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3])
      stub_facets(1 => facet, 2 => facet, 3 => facet)

      action = run_bulk_generate

      assert_equal 3, action.output[:host_count]
      assert_empty ::Katello::HostQueueElement.all
    end

    it 'stops popping batches once the time limit passes' do
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3])
      slow_facet = mock('facet')
      slow_facet.expects(:calculate_and_import_applicability).with { travel(action_class::TIME_LIMIT + 1.second) || true }
      stub_facets(1 => slow_facet, 2 => facet)

      run_bulk_generate

      assert_equal [3], ::Katello::HostQueueElement.pluck(:host_id)
    end

    it 'calculates the hosts given to tasks planned before draining, then drains the queue' do
      host = hosts(:one)
      ::Katello::ApplicableHostQueue.push_hosts([2])
      stub_facets(host.id => facet, 2 => facet)

      action = run_bulk_generate(host_ids: [host.id])

      assert_empty ::Katello::HostQueueElement.all
      ::Katello::Host::ContentFacet.unstub(:find_by_host_id)
      assert_equal "Bulk generate applicability for host #{host.name}", action.humanized_name
    end

    it 'skips hosts without a content facet' do
      ::Katello::ApplicableHostQueue.push_hosts([1])
      stub_facets(1 => nil)

      action = run_bulk_generate

      assert_equal 1, action.output[:host_count]
    end

    it 'continues past an unexpected error and fails at the end' do
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3])
      stub_facets(1 => facet(ActiveRecord::StatementInvalid), 2 => facet, 3 => facet)

      Rails.logger.expects(:error).with { |message| message.start_with?('Error calculating applicability for host 1:') }

      error = assert_raises(RuntimeError) { run_bulk_generate }

      assert_equal "Error calculating applicability for one or more hosts", error.message
      assert_empty ::Katello::HostQueueElement.all
    end

    it 'requeues hosts that hit a transient error for a later task' do
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3])
      stub_facets(1 => facet(ActiveRecord::Deadlocked), 2 => facet, 3 => facet(ActiveRecord::LockWaitTimeout))

      action = run_bulk_generate

      assert_equal 1, action.output[:host_count]
      assert_equal [1, 3], ::Katello::HostQueueElement.pluck(:host_id).sort
      assert ::Katello::Event.where(event_type: ::Katello::Events::GenerateHostApplicability::EVENT_TYPE).exists?
    end

    it 'requeues the rest of the batch when the worker stops mid-batch' do
      shutdown = Class.new(Exception) # rubocop:disable Lint/InheritException
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3, 4])
      stub_facets(1 => facet(ActiveRecord::Deadlocked), 2 => facet(shutdown))
      Rails.logger.expects(:warn).with { |message| message.start_with?('Requeueing host 1 ') }
      Rails.logger.expects(:warn).with('Requeueing hosts for applicability calculation: 1 after transient errors, 1 unfinished')

      assert_raises(shutdown) { run_bulk_generate }

      assert_equal [1, 2, 3, 4], ::Katello::HostQueueElement.pluck(:host_id).sort
      assert ::Katello::Event.where(event_type: ::Katello::Events::GenerateHostApplicability::EVENT_TYPE).exists?
    end
  end
end
