module Katello
  module Applicability
    # Starts BulkGenerate tasks for queued batches that the tasks in flight don't cover, up to MAX_TASKS: at once for a
    # full batch, otherwise after COALESCE_DELAY. Tasks run as the anonymous admin with no current organization or
    # location because a batch can mix them.
    class Dispatcher
      # Unlocked, so dispatches running at once can briefly exceed MAX_TASKS; the surplus tasks share the queue or stop.
      # Errors are logged rather than raised so callers queueing hosts don't fail.
      def self.dispatch(delay: nil)
        in_flight = InFlightTasks.count
        return if in_flight >= DrainPolicy::MAX_TASKS

        batch_size = ApplicableHostQueue.batch_size
        depth = ApplicableHostQueue.queue_depth(DrainPolicy::MAX_TASKS * batch_size)
        count = (depth / batch_size.to_f).ceil - in_flight
        return unless count > 0

        delay ||= DrainPolicy::COALESCE_DELAY if depth < batch_size
        count.times { start_task(delay) }
      rescue StandardError => e
        Rails.logger.error("Failed to start applicability tasks: #{e.class}: #{e.message}")
      end

      def self.start_task(delay)
        ::Taxonomy.no_taxonomy_scope do
          ::User.as_anonymous_admin do
            if delay
              ForemanTasks.delay(::Actions::Katello::Applicability::Hosts::BulkGenerate, start_at: delay.from_now)
            else
              ForemanTasks.async_task(::Actions::Katello::Applicability::Hosts::BulkGenerate)
            end
          end
        end
      end

      private_class_method :start_task
    end
  end
end
