module Katello
  module Applicability
    # BulkGenerate tasks draining the queue or about to. Paused tasks don't count: they aren't draining and have already
    # handed over to a successor.
    class InFlightTasks
      def self.count
        ForemanTasks::Task.running.for_action_types(::Actions::Katello::Applicability::Hosts::BulkGenerate.name).count
      end
    end
  end
end
