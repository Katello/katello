module Katello
  module Applicability
    # Keeps up to max_tasks BulkGenerate tasks draining the queue, starting one only for each queued batch that the
    # tasks in flight aren't already enough for. Tasks run as the anonymous admin because a batch can mix organizations.
    class Dispatcher
      # Well past a task's time limit, allowing for time waiting for a worker, so a hung task doesn't hold a slot for long
      STALE_AFTER = 3 * ::Actions::Katello::Applicability::Hosts::BulkGenerate::TIME_LIMIT

      def initialize(max_tasks)
        @max_tasks = max_tasks
      end

      def dispatch
        in_flight = in_flight_count
        [@max_tasks - in_flight, queued_batches - in_flight].min.times { dispatch_task }
      end

      private

      # Counted from the tasks themselves, since tasks dispatched by earlier runs are still in flight.
      # Paused tasks count as finished: one paused by a shutdown never resumes on its own.
      def in_flight_count
        ForemanTasks::Task.where(label: ::Actions::Katello::Applicability::Hosts::BulkGenerate.name)
          .where(start_at: STALE_AFTER.ago..)
          .where.not(state: %w(stopped paused)).count
      end

      def queued_batches
        size = ::Katello::ApplicableHostQueue.batch_size
        (::Katello::ApplicableHostQueue.queue_depth(@max_tasks * size) / size.to_f).ceil
      end

      def dispatch_task
        ::User.as_anonymous_admin do
          ForemanTasks.async_task(::Actions::Katello::Applicability::Hosts::BulkGenerate)
        end
      end
    end
  end
end
