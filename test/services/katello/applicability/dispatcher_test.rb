require 'katello_test_helper'

module Katello
  module Applicability
    class DispatcherTest < ActiveSupport::TestCase
      let(:max_tasks) { 4 }
      let(:dispatcher) { Dispatcher.new(max_tasks) }
      let(:bulk_generate) { ::Actions::Katello::Applicability::Hosts::BulkGenerate }

      def setup
        Setting['applicability_batch_size'] = 2
      end

      def queue_hosts(count)
        ApplicableHostQueue.push_hosts((1..count).to_a)
      end

      def create_task(state: 'running', start_at: Time.zone.now)
        FactoryBot.create(:dynflow_task, label: bulk_generate.name, state: state, start_at: start_at)
      end

      def expect_dispatches(count)
        ForemanTasks.expects(:async_task).with(bulk_generate).times(count).returns(mock('task'))
      end

      def test_starts_up_to_max_tasks
        queue_hosts(9)
        expect_dispatches(4)

        dispatcher.dispatch
      end

      def test_leaves_the_queue_to_the_tasks
        queue_hosts(9)
        expect_dispatches(4)

        dispatcher.dispatch

        assert_equal 9, ApplicableHostQueue.queue_depth
      end

      def test_starts_one_task_per_queued_batch
        queue_hosts(3)
        expect_dispatches(2)

        dispatcher.dispatch
      end

      def test_counts_tasks_dispatched_earlier
        create_task
        queue_hosts(9)
        expect_dispatches(3)

        dispatcher.dispatch
      end

      def test_leaves_queued_batches_to_tasks_in_flight
        2.times { create_task }
        queue_hosts(3)
        ForemanTasks.expects(:async_task).never

        dispatcher.dispatch
      end

      def test_finished_and_paused_tasks_free_their_slots
        create_task(state: 'stopped')
        create_task(state: 'paused')
        queue_hosts(8)
        expect_dispatches(4)

        dispatcher.dispatch
      end

      def test_other_tasks_take_no_slots
        FactoryBot.create(:dynflow_task, label: ::Actions::Katello::Repository::Sync.name, state: 'running', start_at: Time.zone.now)
        queue_hosts(8)
        expect_dispatches(4)

        dispatcher.dispatch
      end

      def test_stale_tasks_free_their_slots
        4.times { create_task(start_at: (Dispatcher::STALE_AFTER + 1.minute).ago) }
        queue_hosts(2)
        expect_dispatches(1)

        dispatcher.dispatch
      end

      def test_does_nothing_with_an_empty_queue
        ForemanTasks.expects(:async_task).never

        dispatcher.dispatch
      end

      def test_dispatches_as_anonymous_admin
        User.current = users(:one)
        queue_hosts(1)
        ForemanTasks.expects(:async_task).with { User.current.login == User::ANONYMOUS_ADMIN }.returns(mock('task'))

        dispatcher.dispatch

        assert_equal users(:one), User.current
      end
    end
  end
end
