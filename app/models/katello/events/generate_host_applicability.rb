module Katello
  module Events
    # Starts tasks to drain the queue, then runs again while hosts remain queued, to replace tasks that reach their time
    # limit and pick up hosts queued as the last tasks finish
    class GenerateHostApplicability
      EVENT_TYPE = 'generate_host_applicability'.freeze
      MAX_TASKS = 3
      FOLLOW_UP_SECONDS = 15
      RETRY_SECONDS = 120

      def initialize(object_id)
      end

      def run
        delay = RETRY_SECONDS
        ::Katello::Applicability::Dispatcher.new(MAX_TASKS).dispatch
        delay = FOLLOW_UP_SECONDS
      ensure
        follow_up(delay)
      end

      private

      # Errors are logged so they can't replace an error from dispatching.
      def follow_up(delay)
        return unless ::Katello::HostQueueElement.exists?
        return if ::Katello::Event.where(object_id: 0, event_type: EVENT_TYPE, in_progress: false).exists?

        ::Katello::EventQueue.push_event(EVENT_TYPE, 0) do |attrs|
          attrs[:process_after] = delay.seconds.from_now
        end
      rescue StandardError => e
        Rails.logger.error("Failed to schedule applicability generation: #{e.class}: #{e.message}")
      end
    end
  end
end
