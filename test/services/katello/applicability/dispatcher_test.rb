require 'katello_test_helper'

module Katello
  module Applicability
    class DispatcherTest < ActiveSupport::TestCase
      let(:bulk_generate) { ::Actions::Katello::Applicability::Hosts::BulkGenerate }

      def setup
        Setting['applicability_batch_size'] = 2
        Dispatcher.unstub(:dispatch)
      end

      def queue_hosts(count)
        ApplicableHostQueue.push_hosts((1..count).to_a)
      end

      def create_task(state: 'running', start_at: Time.zone.now)
        FactoryBot.create(:dynflow_task, label: bulk_generate.name, state: state, start_at: start_at, external_id: SecureRandom.uuid)
      end

      def expect_dispatches(count)
        ForemanTasks.expects(:async_task).with(bulk_generate).times(count).returns(mock('task'))
      end

      def test_starts_up_to_max_tasks
        queue_hosts(9)
        expect_dispatches(DrainPolicy::MAX_TASKS)

        Dispatcher.dispatch
      end

      def test_leaves_the_queue_to_the_tasks
        queue_hosts(9)
        expect_dispatches(DrainPolicy::MAX_TASKS)

        Dispatcher.dispatch

        assert_equal 9, ApplicableHostQueue.queue_depth
      end

      def test_starts_one_task_per_queued_batch
        queue_hosts(3)
        expect_dispatches(2)

        Dispatcher.dispatch
      end

      def test_counts_tasks_dispatched_earlier
        create_task
        queue_hosts(9)
        expect_dispatches(DrainPolicy::MAX_TASKS - 1)

        Dispatcher.dispatch
      end

      def test_leaves_queued_batches_to_tasks_in_flight
        2.times { create_task }
        queue_hosts(3)
        ForemanTasks.expects(:async_task).never

        Dispatcher.dispatch
      end

      def test_does_nothing_with_an_empty_queue
        ForemanTasks.expects(:async_task).never

        Dispatcher.dispatch
      end

      # Neither dispatch sees the other's tasks, as when both count before either's tasks are recorded
      def test_dispatches_at_once_can_each_start_tasks
        queue_hosts(9)
        expect_dispatches(2 * DrainPolicy::MAX_TASKS)

        2.times { Dispatcher.dispatch }
      end

      def test_schedules_tasks_after_a_given_delay_even_for_a_full_batch
        freeze_time
        queue_hosts(2)
        ForemanTasks.expects(:async_task).never
        ForemanTasks.expects(:delay).with(bulk_generate, start_at: 1.minute.from_now).returns(mock('task'))

        Dispatcher.dispatch(delay: 1.minute)
      end

      def test_waits_for_more_hosts_before_starting_a_task_for_less_than_a_batch
        freeze_time
        queue_hosts(1)
        ForemanTasks.expects(:async_task).never
        ForemanTasks.expects(:delay).with(bulk_generate, start_at: DrainPolicy::COALESCE_DELAY.from_now).returns(mock('task'))

        Dispatcher.dispatch
      end

      def test_hosts_queued_while_a_task_waits_to_start_join_it
        create_task(state: 'scheduled', start_at: DrainPolicy::COALESCE_DELAY.from_now)
        queue_hosts(1)
        ForemanTasks.expects(:async_task).never
        ForemanTasks.expects(:delay).never

        Dispatcher.dispatch
      end

      def test_starts_every_task_at_once_when_there_is_a_full_batch
        queue_hosts(3)
        ForemanTasks.expects(:delay).never
        expect_dispatches(2)

        Dispatcher.dispatch
      end

      def test_logs_failures_rather_than_raising
        queue_hosts(2)
        ForemanTasks.expects(:async_task).raises(StandardError, 'planning failed')
        Rails.logger.expects(:error).with('Failed to start applicability tasks: StandardError: planning failed')

        Dispatcher.dispatch

        assert_equal 2, ApplicableHostQueue.queue_depth
      end

      def test_schedules_a_dispatch_for_when_claims_expire_even_with_tasks_in_flight
        freeze_time
        DrainPolicy::MAX_TASKS.times { create_task }
        ForemanTasks.expects(:delay)
          .with(::Actions::Katello::Applicability::Hosts::DispatchAfterClaimExpiry, start_at: DrainPolicy::CLAIM_EXPIRY.from_now)
          .returns(mock('task'))

        Dispatcher.dispatch_after_claim_expiry
      end

      def test_a_dispatch_scheduled_for_when_claims_expire_leaves_room_for_tasks
        FactoryBot.create(:dynflow_task, label: ::Actions::Katello::Applicability::Hosts::DispatchAfterClaimExpiry.name,
                                         state: 'scheduled', start_at: DrainPolicy::CLAIM_EXPIRY.from_now, external_id: SecureRandom.uuid)
        queue_hosts(2)
        expect_dispatches(1)

        Dispatcher.dispatch
      end

      def test_logs_failure_to_schedule_a_task_for_when_claims_expire
        ForemanTasks.expects(:delay).raises(StandardError, 'planning failed')
        Rails.logger.expects(:error).with { |message| message.start_with?('Failed to schedule an applicability task') }

        Dispatcher.dispatch_after_claim_expiry
      end

      def test_dispatches_as_anonymous_admin
        User.current = users(:one)
        queue_hosts(2)
        ForemanTasks.expects(:async_task).with { User.current.login == User::ANONYMOUS_ADMIN }.returns(mock('task'))

        Dispatcher.dispatch

        assert_equal users(:one), User.current
      end
    end
  end
end
