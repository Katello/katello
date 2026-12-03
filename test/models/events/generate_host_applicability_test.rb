require 'katello_test_helper'

module Katello
  module Events
    class GenerateHostApplicabilityTest < ActiveSupport::TestCase
      let(:bulk_generate) { ::Actions::Katello::Applicability::Hosts::BulkGenerate }
      let(:event) { GenerateHostApplicability.new(0) }

      def setup
        Setting['applicability_batch_size'] = 2
      end

      def pending_events
        Katello::Event.where(event_type: GenerateHostApplicability::EVENT_TYPE, in_progress: false)
      end

      def test_starts_a_few_tasks_rather_than_one_per_batch
        ApplicableHostQueue.push_hosts((1..30).to_a)
        ForemanTasks.expects(:async_task).with(bulk_generate).times(GenerateHostApplicability::MAX_TASKS).returns(mock('task'))

        event.run

        assert_equal 30, ApplicableHostQueue.queue_depth
      end

      def test_runs_again_while_hosts_are_queued
        Katello::Event.create!(event_type: GenerateHostApplicability::EVENT_TYPE, object_id: 0, in_progress: true)
        ApplicableHostQueue.push_hosts([1])
        Applicability::Dispatcher.any_instance.expects(:dispatch)

        event.run

        assert_equal 1, pending_events.count
        assert_operator pending_events.first.process_after, :>, Time.zone.now
        assert_operator pending_events.first.process_after, :<=, GenerateHostApplicability::FOLLOW_UP_SECONDS.seconds.from_now
      end

      def test_doesnt_run_again_once_the_queue_is_empty
        Applicability::Dispatcher.any_instance.expects(:dispatch)

        event.run

        assert_empty pending_events
      end

      def test_doesnt_add_a_run_when_one_is_pending
        ApplicableHostQueue.push_hosts([1])
        EventQueue.push_event(GenerateHostApplicability::EVENT_TYPE, 0)
        Applicability::Dispatcher.any_instance.expects(:dispatch)

        event.run

        assert_equal 1, pending_events.count
      end

      def test_retries_later_after_a_dispatch_failure
        ApplicableHostQueue.push_hosts([1])
        Applicability::Dispatcher.any_instance.expects(:dispatch).raises(StandardError, 'planning failed')

        error = assert_raises(StandardError) { event.run }

        assert_equal 'planning failed', error.message
        assert_equal 1, pending_events.count
        assert_operator pending_events.first.process_after, :>, (GenerateHostApplicability::RETRY_SECONDS - 10).seconds.from_now
        assert_operator pending_events.first.process_after, :<=, GenerateHostApplicability::RETRY_SECONDS.seconds.from_now
      end

      def test_a_follow_up_failure_doesnt_replace_a_dispatch_failure
        Applicability::Dispatcher.any_instance.expects(:dispatch).raises(StandardError, 'planning failed')
        HostQueueElement.expects(:exists?).raises(StandardError, 'connection lost')
        Rails.logger.expects(:error).with('Failed to schedule applicability generation: StandardError: connection lost')

        error = assert_raises(StandardError) { event.run }

        assert_equal 'planning failed', error.message
      end
    end
  end
end
