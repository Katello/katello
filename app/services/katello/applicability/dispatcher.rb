module Katello
  module Applicability
    # Starts BulkGenerate tasks for queued batches that the tasks in flight don't cover, up to MAX_TASKS: at once for a
    # full batch, otherwise after COALESCE_DELAY. Tasks run as the anonymous admin because a batch can mix organizations.
    class Dispatcher
      # Unlocked, so dispatches running at once can briefly exceed MAX_TASKS; the surplus tasks share the queue or stop.
      # Errors are logged rather than raised so callers queueing hosts don't fail.
      def self.dispatch(delay: nil)
        in_flight = InFlightTasks.count
        batch_size = ApplicableHostQueue.batch_size
        depth = ApplicableHostQueue.queue_depth(DrainPolicy::MAX_TASKS * batch_size)
        count = [DrainPolicy::MAX_TASKS - in_flight, (depth / batch_size.to_f).ceil - in_flight].min
        return unless count > 0

        delay ||= DrainPolicy::COALESCE_DELAY if depth < batch_size
        count.times { start_task(delay) }
      rescue StandardError => e
        Rails.logger.error("Failed to start applicability tasks: #{e.class}: #{e.message}")
      end

      # For hosts whose claim couldn't be released, which aren't counted as queued until it expires
      def self.dispatch_after_claim_expiry
        ::User.as_anonymous_admin do
          ForemanTasks.delay(::Actions::Katello::Applicability::Hosts::DispatchAfterClaimExpiry,
                             start_at: DrainPolicy::CLAIM_EXPIRY.from_now)
        end
      rescue StandardError => e
        Rails.logger.error("Failed to schedule an applicability task for hosts whose claim couldn't be released: #{e.class}: #{e.message}")
      end

      def self.start_task(delay)
        ::User.as_anonymous_admin do
          if delay
            ForemanTasks.delay(::Actions::Katello::Applicability::Hosts::BulkGenerate, start_at: delay.from_now)
          else
            ForemanTasks.async_task(::Actions::Katello::Applicability::Hosts::BulkGenerate)
          end
        end
      end

      private_class_method :start_task
    end
  end
end
