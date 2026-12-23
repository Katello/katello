require 'katello_test_helper'

module ::Actions::Katello::Applicability::Hosts
  class BulkGenerateTest < ActiveSupport::TestCase
    include Dynflow::Testing

    let(:action_class) { ::Actions::Katello::Applicability::Hosts::BulkGenerate }
    let(:plan_id) { SecureRandom.uuid }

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

    def stub_outcomes(outcomes)
      outcomes.each { |host_id, outcome| ::Katello::Applicability::HostCalculator.stubs(:calculate).with(host_id).returns(outcome) }
    end

    def facet(error = nil)
      facet = mock('facet')
      expectation = facet.expects(:calculate_and_import_applicability)
      expectation.raises(error) if error
      facet
    end

    def other_task_in_flight
      FactoryBot.create(:dynflow_task, label: action_class.name, state: 'running', start_at: Time.zone.now)
    end

    it 'drains the queue in batches' do
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3])
      stub_facets(1 => facet, 2 => facet, 3 => facet)

      action = run_bulk_generate

      assert_equal :success, action.state
      assert_equal 3, action.output[:host_count]
      assert_empty ::Katello::HostQueueElement.all
    end

    it 'calculates hosts from other organizations than the current one' do
      facet = katello_content_facets(:content_facet_one)
      other_facet = katello_content_facets(:content_facet_two)
      other_facet.bound_repositories = [katello_repositories(:fedora_17_x86_64)]
      other_facet.host.update_columns(organization_id: taxonomies(:organization1).id)
      ::Katello::ApplicableHostQueue.push_hosts([facet.host_id, other_facet.host_id])

      action = Organization.as_org(facet.host.organization) { run_bulk_generate }

      assert_equal 2, action.output[:host_count]
      assert_empty ::Katello::HostQueueElement.all
    end

    def run_bulk_generate_past_time_limit
      stub_constant(::Katello::Applicability::DrainPolicy, :TIME_LIMIT, 0.seconds) { run_bulk_generate }
    end

    it 'stops popping batches once the time limit passes and leaves the rest queued' do
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3])
      stub_facets(1 => facet, 2 => facet)

      run_bulk_generate_past_time_limit

      assert_equal [3], ::Katello::HostQueueElement.pluck(:host_id)
    end

    it 'dispatches once it stops or pauses, after foreman-tasks marks it so' do
      [:stopped, :paused].each do |state|
        hooks = action_class.execution_plan_hooks.on(state)
        assert_includes hooks, :dispatch_successor
        assert_operator hooks.index(:sync_execution_plan_to_task), :<, hooks.index(:dispatch_successor)
      end
      assert_not_includes action_class.execution_plan_hooks.on(:running), :dispatch_successor
    end

    def run_failing_as_a_whole
      ::Katello::ApplicableHostQueue.stubs(:pop_hosts).raises(ActiveRecord::QueryCanceled, 'canceling statement')
      action = nil
      assert_raises(ActiveRecord::QueryCanceled) { run_action(create_action(action_class)) { |run| action = run } }
      action
    end

    it 'delays its successor after failing as a whole' do
      action = run_failing_as_a_whole
      ::Katello::Applicability::Dispatcher.expects(:dispatch)
        .with(delay: ::Katello::Applicability::DrainPolicy::RETRY_DELAY)

      action.dispatch_successor(stub(id: plan_id))
    end

    it 'delays its successor after never running, such as when cancelled before its start or failing planning' do
      ::Katello::Applicability::Dispatcher.expects(:dispatch)
        .with(delay: ::Katello::Applicability::DrainPolicy::RETRY_DELAY)

      create_action_presentation(action_class).dispatch_successor(stub(id: plan_id))
    end

    it 'starts a task for a host queued while it stops, when that dispatch counted it in flight' do
      ::Katello::Applicability::Dispatcher.unstub(:dispatch)
      other_task_in_flight
      action = run_bulk_generate
      task = other_task_in_flight
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3])
      ForemanTasks.expects(:async_task).never
      ::Katello::Applicability::Dispatcher.dispatch

      task.update!(state: 'stopped')
      ForemanTasks.unstub(:async_task)
      ForemanTasks.expects(:async_task).with(action_class).returns(mock('task'))

      action.dispatch_successor(stub(id: task.external_id))
    end

    it 'leaves dispatching to its hook' do
      ::Katello::ApplicableHostQueue.push_hosts([1])
      stub_facets(1 => facet)
      ::Katello::Applicability::Dispatcher.expects(:dispatch).never

      run_bulk_generate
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

    it 'does not queue the hosts given to tasks planned before upgrading again when resumed' do
      ::Katello::Host::ContentFacet.expects(:find_by_host_id).never
      action = create_action(action_class)
      action.input.update(host_ids: [1])

      action = run_action(action) do |run|
        run.output.update(started_at: Time.zone.now.to_i, host_count: 0, failed_host_count: 0, failed_host_ids: [],
                          planned_hosts_queued: true)
      end

      assert_equal :success, action.state
      assert_equal 0, action.output[:host_count]
    end

    it 'queues the hosts given to tasks planned before upgrading when resumed after queueing them failed' do
      action = create_action(action_class)
      action.input.update(host_ids: [1])
      ::Katello::ApplicableHostQueue.expects(:push_hosts).raises(ActiveRecord::Deadlocked)
      assert_raises(ActiveRecord::Deadlocked) { run_action(action) { |run| action = run } }
      ::Katello::ApplicableHostQueue.unstub(:push_hosts)
      failed_output = action.output.to_hash
      stub_facets(1 => facet)

      resumed = create_action(action_class)
      resumed.input.update(host_ids: [1])
      resumed = run_action(resumed) { |run| run.output.update(failed_output) }

      assert_equal :success, resumed.state
      assert_equal 1, resumed.output[:host_count]
      assert resumed.output[:planned_hosts_queued]
      assert_empty ::Katello::HostQueueElement.all
    end

    it 'starts afresh when resumed after a failure' do
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3])
      stub_facets(1 => facet, 2 => facet, 3 => facet)

      action = run_action(create_action(action_class)) do |run|
        run.output.update(started_at: 1.day.ago.to_i, host_count: 5, failed_host_count: 1, transient_host_count: 0,
                          failed_host_ids: [9], drain_failed: true)
      end

      assert_equal :success, action.state
      assert_equal 3, action.output[:host_count]
      assert_empty action.output[:failed_host_ids]
      assert_nil action.output[:drain_failed]
      assert_empty ::Katello::HostQueueElement.all
    end

    it 'reports failures once it finishes' do
      ::Katello::ApplicableHostQueue.push_hosts([1])
      stub_facets(1 => facet(ActiveRecord::StatementInvalid))
      Rails.logger.stubs(:error)

      action = nil
      assert_raises(RuntimeError) { run_action(create_action(action_class)) { |run| action = run } }

      assert_equal [1], action.output[:failed_host_ids]
      assert_nil action.output[:drain_failed]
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

    def claimed_host_ids(claimant)
      ::Katello::HostQueueElement.where(claimed_by: claimant).order(:host_id).pluck(:host_id)
    end

    it 'holds hosts that hit a transient error without retrying them, and releases them once it stops' do
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3])
      ::Katello::Applicability::HostCalculator.expects(:calculate).with(1).once.returns(:transient)
      ::Katello::Applicability::HostCalculator.expects(:calculate).with(2).once.returns(:calculated)
      ::Katello::Applicability::HostCalculator.expects(:calculate).with(3).once.returns(:transient)

      action = run_bulk_generate

      assert_equal 1, action.output[:host_count]
      assert_equal [1, 3], claimed_host_ids(action.execution_plan_id)

      action.dispatch_successor(stub(id: action.execution_plan_id))

      assert_empty claimed_host_ids(action.execution_plan_id)
      assert_equal 2, ::Katello::ApplicableHostQueue.queue_depth
    end

    it 'leaves a host queued again while being calculated for a later task' do
      ::Katello::ApplicableHostQueue.push_hosts([1])
      queue_again = lambda do |_host_id|
        ::Katello::ApplicableHostQueue.push_hosts([1])
        true
      end
      ::Katello::Applicability::HostCalculator.expects(:calculate).with(1).once.with(&queue_again).returns(:calculated)

      action = run_bulk_generate

      assert_equal [1], claimed_host_ids(action.execution_plan_id)
      action.dispatch_successor(stub(id: action.execution_plan_id))
      assert_equal 1, ::Katello::ApplicableHostQueue.queue_depth
    end

    it 'leaves the whole batch claimed when the worker stops mid-batch' do
      shutdown = Class.new(Exception) # rubocop:disable Lint/InheritException
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3, 4])
      stub_outcomes(1 => :calculated)
      ::Katello::Applicability::HostCalculator.stubs(:calculate).with(2).raises(shutdown)

      action = nil
      assert_raises(shutdown) { run_action(create_action(action_class)) { |run| action = run } }

      assert_equal [1, 2], claimed_host_ids(action.execution_plan_id)
      assert_equal 2, ::Katello::ApplicableHostQueue.queue_depth
    end

    it 'releases its hosts when its worker died mid-run, leaving no output' do
      action = create_action_presentation(action_class)
      ::Katello::ApplicableHostQueue.push_hosts([1, 2, 3])
      ::Katello::ApplicableHostQueue.pop_hosts(action.execution_plan_id)
      ::Katello::Applicability::Dispatcher.expects(:dispatch)
        .with(delay: ::Katello::Applicability::DrainPolicy::RETRY_DELAY)

      action.dispatch_successor(stub(id: action.execution_plan_id))

      assert_empty claimed_host_ids(action.execution_plan_id)
      assert_equal 3, ::Katello::ApplicableHostQueue.queue_depth
    end

    it 'dispatches once it stops' do
      action = run_bulk_generate
      ::Katello::Applicability::Dispatcher.expects(:dispatch).with(delay: nil)

      action.dispatch_successor(stub(id: plan_id))
    end

    it 'dispatches even when releasing its hosts fails, leaving the error to Dynflow' do
      action = run_bulk_generate
      ::Katello::ApplicableHostQueue.stubs(:release_hosts).raises(ActiveRecord::QueryCanceled, 'canceling statement')
      ::Katello::Applicability::Dispatcher.expects(:dispatch).with(delay: nil)

      assert_raises(ActiveRecord::QueryCanceled) { action.dispatch_successor(stub(id: plan_id)) }
    end

    it 'delays its successor when every host it took hit a transient error' do
      ::Katello::ApplicableHostQueue.push_hosts([1, 2])
      stub_outcomes(1 => :transient, 2 => :transient)
      action = run_bulk_generate
      ::Katello::Applicability::Dispatcher.expects(:dispatch)
        .with(delay: ::Katello::Applicability::DrainPolicy::RETRY_DELAY)

      action.dispatch_successor(stub(id: action.execution_plan_id))
      assert_equal 2, action.output[:transient_host_count]
    end

    it "doesn't delay its successor when some hosts were calculated despite transient errors" do
      ::Katello::ApplicableHostQueue.push_hosts([1, 2])
      stub_outcomes(1 => :transient, 2 => :calculated)
      action = run_bulk_generate
      ::Katello::Applicability::Dispatcher.expects(:dispatch).with(delay: nil)

      action.dispatch_successor(stub(id: action.execution_plan_id))
    end
  end
end
